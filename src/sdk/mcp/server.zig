const std = @import("std");
const io = @import("../io/root.zig");
const misc = @import("../misc/root.zig");
const mcp = @import("root.zig");

pub const protocol_version = "2026-07-28";

const scratch_size = 1024;
const max_message_size = 1024;
const text_buffer_size = 256;

pub const RequestHeaders = struct {
    protocol_version: ?[]const u8 = null,
    method: ?[]const u8 = null,
    name: ?[]const u8 = null,
};

pub const ServerInfo = struct {
    name: [:0]const u8,
    version: [:0]const u8,
    instructions: ?[:0]const u8 = null,
};

pub const ToolMetadata = struct {
    name: [:0]const u8,
    title: ?[:0]const u8 = null,
    description: [:0]const u8,
    annotations: ToolAnnotations = .{},
};

pub const ToolAnnotations = struct {
    read_only: ?bool = null,
    destructive: ?bool = null,
    idempotent: ?bool = null,
    open_world: ?bool = null,

    pub const query = ToolAnnotations{
        .read_only = true,
        .destructive = false,
        .idempotent = true,
        .open_world = false,
    };

    pub const idempotent_change = ToolAnnotations{
        .read_only = false,
        .destructive = false,
        .idempotent = true,
        .open_world = false,
    };
};

pub fn Tool(comptime Context: type) type {
    return struct {
        metadata: ToolMetadata,
        writeInputSchema: *const fn (writer: *std.Io.Writer) anyerror!void,
        writeOutputSchema: *const fn (writer: *std.Io.Writer) anyerror!void,
        call: *const fn (context: *Context, body: []const u8, id: *const mcp.json_rpc.Id, writer: *std.Io.Writer) anyerror!void,

        const Self = @This();

        pub fn from(
            comptime metadata: ToolMetadata,
            comptime Arguments: type,
            comptime Output: type,
            comptime function: fn (context: *Context, arguments: *const Arguments) anyerror!Output,
        ) Self {
            const Impl = struct {
                fn call(context: *Context, body: []const u8, id: *const mcp.json_rpc.Id, writer: *std.Io.Writer) anyerror!void {
                    const arguments = readArguments(Arguments, body) catch |err| {
                        misc.error_context.append("Invalid arguments of tool {s}. ({s})", .{ metadata.name, @errorName(err) });
                        return error.InvalidArguments;
                    };
                    const result = function(context, &arguments);
                    return writeToolCallResponse(Output, writer, id, &result);
                }
            };
            const Schemas = ToolSchemas(Arguments, Output);
            return .{
                .metadata = metadata,
                .writeInputSchema = Schemas.writeInput,
                .writeOutputSchema = Schemas.writeOutput,
                .call = Impl.call,
            };
        }

        pub fn fromRaw(
            comptime metadata: ToolMetadata,
            comptime Arguments: type,
            comptime Output: type,
            comptime function: fn (context: *Context, body: []const u8) anyerror!Output,
        ) Self {
            const Impl = struct {
                fn call(context: *Context, body: []const u8, id: *const mcp.json_rpc.Id, writer: *std.Io.Writer) anyerror!void {
                    const result = function(context, body);
                    if (result == error.InvalidArguments) {
                        misc.error_context.append("Invalid arguments of tool: {s}", .{metadata.name});
                        return error.InvalidArguments;
                    }
                    return writeToolCallResponse(Output, writer, id, &result);
                }
            };
            const Schemas = ToolSchemas(Arguments, Output);
            return .{
                .metadata = metadata,
                .writeInputSchema = Schemas.writeInput,
                .writeOutputSchema = Schemas.writeOutput,
                .call = Impl.call,
            };
        }
    };
}

pub fn Server(comptime Context: type) type {
    return struct {
        info: ServerInfo,
        tools: []const Tool(Context),

        const Self = @This();

        pub fn handle(
            self: *const Self,
            context: *Context,
            request_headers: *const RequestHeaders,
            body: []const u8,
            writer: *std.Io.Writer,
        ) !std.http.Status {
            const request = mcp.json_rpc.readRequest(body) catch |err| {
                misc.error_context.append("Failed to read request.", .{});
                return writeErrorResponse(writer, null, .fromReadError(err, .request), err);
            };
            const id = request.id orelse return .accepted;
            const method = request.method.asSlice();
            if (!headerMatches(request_headers.method, method)) {
                misc.error_context.new("Mcp-Method header does not match the request method: {s}", .{method});
                return writeErrorResponse(writer, &id, .header_mismatch, null);
            }
            const meta_params = mcp.json_rpc.readParams(MetaParams, body) catch |err| {
                misc.error_context.append("Failed to read request metadata.", .{});
                return writeErrorResponse(writer, &id, .fromReadError(err, .params), err);
            };
            const requested_version = &meta_params._meta.@"io.modelcontextprotocol/protocolVersion";
            if (!headerMatches(request_headers.protocol_version, requested_version.asSlice())) {
                misc.error_context.new(
                    "MCP-Protocol-Version header does not match the request protocol version: {s}",
                    .{requested_version.asSlice()},
                );
                return writeErrorResponse(writer, &id, .header_mismatch, null);
            }
            if (!std.mem.eql(u8, requested_version.asSlice(), protocol_version)) {
                misc.error_context.new("Unsupported protocol version: {s}", .{requested_version.asSlice()});
                const data = UnsupportedVersionData{
                    .supported = .{.fromArray(protocol_version.*)},
                    .requested = requested_version.*,
                };
                return writeErrorResponseWithData(
                    UnsupportedVersionData,
                    writer,
                    &id,
                    .unsupported_protocol_version,
                    null,
                    &data,
                );
            }
            if (std.mem.eql(u8, method, "server/discover")) {
                self.writeDiscoverResult(writer, &id) catch |err| {
                    misc.error_context.append("Failed to respond to server discovery.", .{});
                    return err;
                };
                return .ok;
            }
            if (std.mem.eql(u8, method, "tools/list")) {
                self.writeToolsListResult(writer, &id) catch |err| {
                    misc.error_context.append("Failed to respond to tools listing.", .{});
                    return err;
                };
                return .ok;
            }
            if (std.mem.eql(u8, method, "tools/call")) {
                return self.callTool(context, request_headers, body, writer, &id);
            }
            misc.error_context.new("Unknown method: {s}", .{method});
            return writeErrorResponse(writer, &id, .method_not_found, null);
        }

        fn callTool(
            self: *const Self,
            context: *Context,
            request_headers: *const RequestHeaders,
            body: []const u8,
            writer: *std.Io.Writer,
            id: *const mcp.json_rpc.Id,
        ) !std.http.Status {
            const params = mcp.json_rpc.readParams(CallParams, body) catch |err| {
                misc.error_context.append("Failed to read tool call params.", .{});
                return writeErrorResponse(writer, id, .fromReadError(err, .params), err);
            };
            const name = params.name.asSlice();
            if (!headerMatches(request_headers.name, name)) {
                misc.error_context.new("Mcp-Name header does not match the tool name: {s}", .{name});
                return writeErrorResponse(writer, id, .header_mismatch, null);
            }
            const called_tool = for (self.tools) |*candidate| {
                if (std.mem.eql(u8, candidate.metadata.name, name)) {
                    break candidate;
                }
            } else {
                misc.error_context.new("Unknown tool: {s}", .{name});
                return writeErrorResponse(writer, id, .invalid_params, null);
            };
            called_tool.call(context, body, id, writer) catch |err| {
                if (err == error.InvalidArguments) {
                    return writeErrorResponse(writer, id, .invalid_params, null);
                }
                misc.error_context.append("Failed to call tool: {s}", .{name});
                return err;
            };
            return .ok;
        }

        fn writeDiscoverResult(self: *const Self, writer: *std.Io.Writer, id: *const mcp.json_rpc.Id) !void {
            errdefer misc.error_context.append("Failed to write discover result.", .{});
            try mcp.json_rpc.beginResult(writer, id);
            try writeAll(writer, "{\"resultType\":\"complete\",\"supportedVersions\":[\"" ++ protocol_version ++ "\"]," ++
                "\"capabilities\":{\"tools\":{}},\"ttlMs\":0,\"cacheScope\":\"public\"");
            if (self.info.instructions) |instructions| {
                try writeAll(writer, ",\"instructions\":");
                try writeString(writer, instructions);
            }
            try writeAll(writer, ",\"_meta\":{\"io.modelcontextprotocol/serverInfo\":{\"name\":");
            try writeString(writer, self.info.name);
            try writeAll(writer, ",\"version\":");
            try writeString(writer, self.info.version);
            try writeAll(writer, "}}}");
            try mcp.json_rpc.endResult(writer);
        }

        fn writeToolsListResult(self: *const Self, writer: *std.Io.Writer, id: *const mcp.json_rpc.Id) !void {
            errdefer misc.error_context.append("Failed to write tools list result.", .{});
            try mcp.json_rpc.beginResult(writer, id);
            try writeAll(writer, "{\"resultType\":\"complete\",\"tools\":[");
            for (self.tools, 0..) |*listed_tool, index| {
                errdefer misc.error_context.append("Failed to write tool: {s}", .{listed_tool.metadata.name});
                if (index > 0) {
                    try writeAll(writer, ",");
                }
                try writeTool(Context, writer, listed_tool);
            }
            try writeAll(writer, "],\"ttlMs\":0,\"cacheScope\":\"public\"}");
            try mcp.json_rpc.endResult(writer);
        }
    };
}

const MetaParams = struct {
    _meta: struct {
        @"io.modelcontextprotocol/protocolVersion": misc.BoundedString(32),
        @"io.modelcontextprotocol/clientCapabilities": void,
    },
};

const CallParams = struct {
    name: misc.BoundedString(128),
};

const UnsupportedVersionData = struct {
    supported: [1]misc.BoundedString(protocol_version.len),
    requested: misc.BoundedString(32),
};

const Message = misc.BoundedString(max_message_size);

fn ToolSchemas(comptime Arguments: type, comptime Output: type) type {
    return struct {
        fn writeInput(writer: *std.Io.Writer) anyerror!void {
            io.writeJsonSchemaInner(Arguments, writer, &.none, &.input) catch |err| {
                misc.error_context.append("Failed to write input schema.", .{});
                return err;
            };
        }

        fn writeOutput(writer: *std.Io.Writer) anyerror!void {
            io.writeJsonSchemaInner(Output, writer, &.none, &.output) catch |err| {
                misc.error_context.append("Failed to write output schema.", .{});
                return err;
            };
        }
    };
}

fn readArguments(Arguments: type, body: []const u8) !Arguments {
    var reader = std.Io.Reader.fixed(body);
    var scratch_buffer: [scratch_size]u8 = undefined;
    var scratch_allocator = std.heap.FixedBufferAllocator.init(&scratch_buffer);
    var json_reader = std.json.Reader.init(scratch_allocator.allocator(), &reader);
    defer json_reader.deinit();
    mcp.json_rpc.seekParam(&json_reader, scratch_allocator.allocator(), &.{"arguments"}) catch |err| switch (err) {
        error.FieldNotFound => {
            var empty_reader = std.Io.Reader.fixed("{}");
            return io.readJsonValue(Arguments, &empty_reader, null, &.strict) catch |empty_err| {
                misc.error_context.append("Failed to read missing arguments as an empty object.", .{});
                return empty_err;
            };
        },
        else => {
            misc.error_context.append("Failed to seek arguments.", .{});
            return err;
        },
    };
    var arguments: Arguments = undefined;
    io.readJsonValueInner(Arguments, &json_reader, scratch_allocator.allocator(), &arguments, null, &.strict) catch |err| {
        misc.error_context.append("Failed to read arguments.", .{});
        return err;
    };
    return arguments;
}

fn writeToolCallResponse(Output: type, writer: *std.Io.Writer, id: *const mcp.json_rpc.Id, result: *const anyerror!Output) !void {
    errdefer misc.error_context.append("Failed to write tool call response.", .{});
    try mcp.json_rpc.beginResult(writer, id);
    if (result.*) |*value| {
        try writeToolResult(Output, writer, value);
    } else |err| {
        try writeToolError(writer, err);
    }
    try mcp.json_rpc.endResult(writer);
}

fn writeToolResult(Output: type, writer: *std.Io.Writer, output: *const Output) !void {
    errdefer misc.error_context.append("Failed to write tool result.", .{});
    try writeAll(writer, "{\"resultType\":\"complete\",\"content\":[{\"type\":\"text\",\"text\":\"");
    var text_buffer: [text_buffer_size]u8 = undefined;
    var string_writer = io.JsonStringWriter.fromWriter(writer, &text_buffer);
    var text_writer = string_writer.writer();
    try io.writeJsonValueInner(Output, output, &text_writer, &.none, null);
    text_writer.flush() catch |err| {
        misc.error_context.new("Failed to flush text content.", .{});
        return err;
    };
    try writeAll(writer, "\"}],\"structuredContent\":");
    try io.writeJsonValueInner(Output, output, writer, &.none, null);
    try writeAll(writer, "}");
}

fn writeToolError(writer: *std.Io.Writer, err: anyerror) !void {
    const message = formatErrorMessage(err);
    errdefer misc.error_context.append("Failed to write tool error result.", .{});
    try writeAll(writer, "{\"resultType\":\"complete\",\"content\":[{\"type\":\"text\",\"text\":");
    try writeString(writer, message.asSlice());
    try writeAll(writer, "}],\"isError\":true}");
}

fn writeTool(comptime Context: type, writer: *std.Io.Writer, listed_tool: *const Tool(Context)) !void {
    const metadata = &listed_tool.metadata;
    errdefer misc.error_context.append("Failed to write tool: {s}", .{metadata.name});
    try writeAll(writer, "{\"name\":");
    try writeString(writer, metadata.name);
    if (metadata.title) |title| {
        try writeAll(writer, ",\"title\":");
        try writeString(writer, title);
    }
    try writeAll(writer, ",\"description\":");
    try writeString(writer, metadata.description);
    try writeAll(writer, ",\"inputSchema\":");
    try listed_tool.writeInputSchema(writer);
    try writeAll(writer, ",\"outputSchema\":");
    try listed_tool.writeOutputSchema(writer);
    const annotations = &metadata.annotations;
    const hints = [_]struct { []const u8, ?bool }{
        .{ "readOnlyHint", annotations.read_only },
        .{ "destructiveHint", annotations.destructive },
        .{ "idempotentHint", annotations.idempotent },
        .{ "openWorldHint", annotations.open_world },
    };
    var is_first_hint = true;
    for (hints) |hint| {
        const name, const maybe_value = hint;
        const value = maybe_value orelse continue;
        try writeAll(writer, if (is_first_hint) ",\"annotations\":{" else ",");
        try writeString(writer, name);
        try writeAll(writer, if (value) ":true" else ":false");
        is_first_hint = false;
    }
    if (!is_first_hint) {
        try writeAll(writer, "}");
    }
    try writeAll(writer, "}");
}

fn writeErrorResponse(
    writer: *std.Io.Writer,
    id: ?*const mcp.json_rpc.Id,
    code: mcp.json_rpc.ErrorCode,
    err: ?anyerror,
) !std.http.Status {
    return writeErrorResponseWithData(void, writer, id, code, err, null);
}

fn writeErrorResponseWithData(
    Data: type,
    writer: *std.Io.Writer,
    id: ?*const mcp.json_rpc.Id,
    code: mcp.json_rpc.ErrorCode,
    err: ?anyerror,
    data: ?*const Data,
) !std.http.Status {
    const message = formatErrorMessage(err);
    mcp.json_rpc.writeError(Data, writer, id, code, message.asSlice(), data) catch |write_err| {
        misc.error_context.append("Failed to write error response.", .{});
        return write_err;
    };
    return switch (code) {
        .method_not_found => .not_found,
        .internal_error => .internal_server_error,
        else => .bad_request,
    };
}

fn formatErrorMessage(err: ?anyerror) Message {
    var buffer: [max_message_size]u8 = undefined;
    var writer = std.Io.Writer.fixed(&buffer);
    if (err) |e| {
        writer.print("{s}: ", .{@errorName(e)}) catch {};
    }
    writer.print("{f}", .{misc.error_context}) catch {};
    return .fromUntrusted(std.mem.trimEnd(u8, writer.buffered(), "\n"));
}

fn headerMatches(header: ?[]const u8, value: []const u8) bool {
    const header_value = header orelse return false;
    return std.mem.eql(u8, header_value, value);
}

fn writeAll(writer: *std.Io.Writer, bytes: []const u8) !void {
    writer.writeAll(bytes) catch |err| {
        misc.error_context.new("Failed to write: {s}", .{bytes});
        return err;
    };
}

fn writeString(writer: *std.Io.Writer, string: []const u8) !void {
    std.json.Stringify.encodeJsonString(string, .{}, writer) catch |err| {
        misc.error_context.new("Failed to write string: {s}", .{string});
        return err;
    };
}

const testing = std.testing;

fn expectEqualJson(expected: []const u8, actual: []const u8) !void {
    var compact = std.ArrayList(u8).empty;
    defer compact.deinit(testing.allocator);
    var is_in_string = false;
    var is_escaped = false;
    for (expected) |char| {
        if (is_in_string) {
            if (is_escaped) {
                is_escaped = false;
            } else if (char == '\\') {
                is_escaped = true;
            } else if (char == '"') {
                is_in_string = false;
            }
        } else if (char == '"') {
            is_in_string = true;
        } else if (std.ascii.isWhitespace(char)) {
            continue;
        }
        try compact.append(testing.allocator, char);
    }
    try testing.expectEqualStrings(compact.items, actual);
}

test "should respond to server/discover correctly" {
    const Context = struct {};
    const server = Server(Context){
        .info = .{ .name = "test server", .version = "1.2.3", .instructions = "Use the tools." },
        .tools = &.{},
    };
    var context = Context{};
    var response = std.Io.Writer.Allocating.init(testing.allocator);
    defer response.deinit();
    const status = try server.handle(
        &context,
        &.{ .protocol_version = "2026-07-28", .method = "server/discover" },
        \\{
        \\  "jsonrpc": "2.0",
        \\  "id": 1,
        \\  "method": "server/discover",
        \\  "params": {
        \\    "_meta": {
        \\      "io.modelcontextprotocol/protocolVersion": "2026-07-28",
        \\      "io.modelcontextprotocol/clientCapabilities": {}
        \\    }
        \\  }
        \\}
    ,
        &response.writer,
    );
    try testing.expectEqual(.ok, status);
    try expectEqualJson(
        \\{
        \\  "jsonrpc": "2.0",
        \\  "id": 1,
        \\  "result": {
        \\    "resultType": "complete",
        \\    "supportedVersions": [
        \\      "2026-07-28"
        \\    ],
        \\    "capabilities": {
        \\      "tools": {}
        \\    },
        \\    "ttlMs": 0,
        \\    "cacheScope": "public",
        \\    "instructions": "Use the tools.",
        \\    "_meta": {
        \\      "io.modelcontextprotocol/serverInfo": {
        \\        "name": "test server",
        \\        "version": "1.2.3"
        \\      }
        \\    }
        \\  }
        \\}
    , response.written());
}

test "should respond to tools/list correctly" {
    const Context = struct {};
    const ArgumentsA = struct { a: bool };
    const OutputA = struct { b: bool };
    const Empty = struct {};
    const server = Server(Context){
        .info = .{ .name = "test server", .version = "1.2.3" },
        .tools = &.{
            .from(
                .{
                    .name = "a",
                    .title = "Tool A",
                    .description = "Does A.",
                    .annotations = .{ .read_only = true, .destructive = false },
                },
                ArgumentsA,
                OutputA,
                struct {
                    fn call(_: *Context, _: *const ArgumentsA) !OutputA {
                        unreachable;
                    }
                }.call,
            ),
            .from(.{ .name = "b", .description = "Does B." }, Empty, Empty, struct {
                fn call(_: *Context, _: *const Empty) !Empty {
                    unreachable;
                }
            }.call),
        },
    };
    var context = Context{};
    var response = std.Io.Writer.Allocating.init(testing.allocator);
    defer response.deinit();
    const status = try server.handle(&context, &.{ .protocol_version = "2026-07-28", .method = "tools/list" },
        \\{
        \\  "jsonrpc": "2.0",
        \\  "id": 2,
        \\  "method": "tools/list",
        \\  "params": {
        \\    "_meta": {
        \\      "io.modelcontextprotocol/protocolVersion": "2026-07-28",
        \\      "io.modelcontextprotocol/clientCapabilities": {}
        \\    }
        \\  }
        \\}
    , &response.writer);
    try testing.expectEqual(.ok, status);
    try expectEqualJson(
        \\{
        \\  "jsonrpc": "2.0",
        \\  "id": 2,
        \\  "result": {
        \\    "resultType": "complete",
        \\    "tools": [
        \\      {
        \\        "name": "a",
        \\        "title": "Tool A",
        \\        "description": "Does A.",
        \\        "inputSchema": {
        \\          "type": "object",
        \\          "properties": {
        \\            "a": {
        \\              "type": "boolean"
        \\            }
        \\          },
        \\          "required": [
        \\            "a"
        \\          ]
        \\        },
        \\        "outputSchema": {
        \\          "type": "object",
        \\          "properties": {
        \\            "b": {
        \\              "type": "boolean"
        \\            }
        \\          },
        \\          "required": [
        \\            "b"
        \\          ]
        \\        },
        \\        "annotations": {
        \\          "readOnlyHint": true,
        \\          "destructiveHint": false
        \\        }
        \\      },
        \\      {
        \\        "name": "b",
        \\        "description": "Does B.",
        \\        "inputSchema": {
        \\          "type": "object",
        \\          "properties": {}
        \\        },
        \\        "outputSchema": {
        \\          "type": "object",
        \\          "properties": {}
        \\        }
        \\      }
        \\    ],
        \\    "ttlMs": 0,
        \\    "cacheScope": "public"
        \\  }
        \\}
    , response.written());
}

test "should call tool and write its result as structured and text content when tool call is requested" {
    const Context = struct { calls: u32 };
    const Echo = struct { text: misc.BoundedString(16), times: u8 = 1 };
    const server = Server(Context){
        .info = .{ .name = "test server", .version = "1.2.3" },
        .tools = &.{
            .from(
                .{ .name = "echo", .description = "Echoes." },
                Echo,
                Echo,
                struct {
                    fn call(context: *Context, arguments: *const Echo) !Echo {
                        context.calls += 1;
                        return arguments.*;
                    }
                }.call,
            ),
        },
    };
    var context = Context{ .calls = 0 };
    var response = std.Io.Writer.Allocating.init(testing.allocator);
    defer response.deinit();
    const status = try server.handle(
        &context,
        &.{ .protocol_version = "2026-07-28", .method = "tools/call", .name = "echo" },
        \\{
        \\  "jsonrpc": "2.0",
        \\  "id": 3,
        \\  "method": "tools/call",
        \\  "params": {
        \\    "name": "echo",
        \\    "arguments": {
        \\      "text": "hi"
        \\    },
        \\    "_meta": {
        \\      "io.modelcontextprotocol/protocolVersion": "2026-07-28",
        \\      "io.modelcontextprotocol/clientCapabilities": {}
        \\    }
        \\  }
        \\}
    ,
        &response.writer,
    );
    try testing.expectEqual(.ok, status);
    try testing.expectEqual(1, context.calls);
    try expectEqualJson(
        \\{
        \\  "jsonrpc": "2.0",
        \\  "id": 3,
        \\  "result": {
        \\    "resultType": "complete",
        \\    "content": [
        \\      {
        \\        "type": "text",
        \\        "text": "{\"text\":\"hi\",\"times\":1}"
        \\      }
        \\    ],
        \\    "structuredContent": {
        \\      "text": "hi",
        \\      "times": 1
        \\    }
        \\  }
        \\}
    , response.written());
}

test "should call tool with empty arguments when tool call has no arguments" {
    const Context = struct {};
    const Value = struct { a: u8 = 5 };
    const server = Server(Context){
        .info = .{ .name = "test server", .version = "1.2.3" },
        .tools = &.{
            .from(
                .{ .name = "value", .description = "Returns value." },
                Value,
                Value,
                struct {
                    fn call(_: *Context, arguments: *const Value) !Value {
                        return arguments.*;
                    }
                }.call,
            ),
        },
    };
    var context = Context{};
    var response = std.Io.Writer.Allocating.init(testing.allocator);
    defer response.deinit();
    const status = try server.handle(&context, &.{ .protocol_version = "2026-07-28", .method = "tools/call", .name = "value" },
        \\{
        \\  "jsonrpc": "2.0",
        \\  "id": 4,
        \\  "method": "tools/call",
        \\  "params": {
        \\    "name": "value",
        \\    "_meta": {
        \\      "io.modelcontextprotocol/protocolVersion": "2026-07-28",
        \\      "io.modelcontextprotocol/clientCapabilities": {}
        \\    }
        \\  }
        \\}
    , &response.writer);
    try testing.expectEqual(.ok, status);
    try expectEqualJson(
        \\{
        \\  "jsonrpc": "2.0",
        \\  "id": 4,
        \\  "result": {
        \\    "resultType": "complete",
        \\    "content": [
        \\      {
        \\        "type": "text",
        \\        "text": "{\"a\":5}"
        \\      }
        \\    ],
        \\    "structuredContent": {
        \\      "a": 5
        \\    }
        \\  }
        \\}
    , response.written());
}

test "should respond with an error result when tool callback returns an error" {
    const Context = struct {};
    const Empty = struct {};
    const server = Server(Context){
        .info = .{ .name = "test server", .version = "1.2.3" },
        .tools = &.{.from(.{ .name = "fail", .description = "Fails." }, Empty, Empty, struct {
            fn call(_: *Context, _: *const Empty) !Empty {
                misc.error_context.new("Tool failed on purpose.", .{});
                return error.Failed;
            }
        }.call)},
    };
    var context = Context{};
    var response = std.Io.Writer.Allocating.init(testing.allocator);
    defer response.deinit();
    const status = try server.handle(&context, &.{ .protocol_version = "2026-07-28", .method = "tools/call", .name = "fail" },
        \\{
        \\  "jsonrpc": "2.0",
        \\  "id": 5,
        \\  "method": "tools/call",
        \\  "params": {
        \\    "name": "fail",
        \\    "_meta": {
        \\      "io.modelcontextprotocol/protocolVersion": "2026-07-28",
        \\      "io.modelcontextprotocol/clientCapabilities": {}
        \\    }
        \\  }
        \\}
    , &response.writer);
    try testing.expectEqual(.ok, status);
    try expectEqualJson(
        \\{
        \\  "jsonrpc": "2.0",
        \\  "id": 5,
        \\  "result": {
        \\    "resultType": "complete",
        \\    "content": [
        \\      {
        \\        "type": "text",
        \\        "text": "Failed: 1) Tool failed on purpose."
        \\      }
        \\    ],
        \\    "isError": true
        \\  }
        \\}
    , response.written());
}

test "should respond with invalid params error when tool arguments are invalid" {
    const Context = struct {};
    const Arguments = struct { a: u8 };
    const server = Server(Context){
        .info = .{ .name = "test server", .version = "1.2.3" },
        .tools = &.{.from(.{ .name = "value", .description = "Returns value." }, Arguments, Arguments, struct {
            fn call(_: *Context, _: *const Arguments) !Arguments {
                unreachable;
            }
        }.call)},
    };
    var context = Context{};
    var response = std.Io.Writer.Allocating.init(testing.allocator);
    defer response.deinit();
    const status = try server.handle(&context, &.{ .protocol_version = "2026-07-28", .method = "tools/call", .name = "value" },
        \\{
        \\  "jsonrpc": "2.0",
        \\  "id": 6,
        \\  "method": "tools/call",
        \\  "params": {
        \\    "name": "value",
        \\    "arguments": {
        \\      "a": "x"
        \\    },
        \\    "_meta": {
        \\      "io.modelcontextprotocol/protocolVersion": "2026-07-28",
        \\      "io.modelcontextprotocol/clientCapabilities": {}
        \\    }
        \\  }
        \\}
    , &response.writer);
    try testing.expectEqual(.bad_request, status);
    const parsed = try std.json.parseFromSlice(std.json.Value, testing.allocator, response.written(), .{});
    defer parsed.deinit();
    try testing.expectEqual(6, parsed.value.object.get("id").?.integer);
    try testing.expectEqual(-32602, parsed.value.object.get("error").?.object.get("code").?.integer);
}

test "should respond with invalid params error when requested tool does not exist" {
    const Context = struct {};
    const server = Server(Context){
        .info = .{ .name = "test server", .version = "1.2.3" },
        .tools = &.{},
    };
    var context = Context{};
    var response = std.Io.Writer.Allocating.init(testing.allocator);
    defer response.deinit();
    const status = try server.handle(&context, &.{ .protocol_version = "2026-07-28", .method = "tools/call", .name = "nope" },
        \\{
        \\  "jsonrpc": "2.0",
        \\  "id": 7,
        \\  "method": "tools/call",
        \\  "params": {
        \\    "name": "nope",
        \\    "_meta": {
        \\      "io.modelcontextprotocol/protocolVersion": "2026-07-28",
        \\      "io.modelcontextprotocol/clientCapabilities": {}
        \\    }
        \\  }
        \\}
    , &response.writer);
    try testing.expectEqual(.bad_request, status);
    try expectEqualJson(
        \\{
        \\  "jsonrpc": "2.0",
        \\  "id": 7,
        \\  "error": {
        \\    "code": -32602,
        \\    "message": "1) Unknown tool: nope"
        \\  }
        \\}
    , response.written());
}

test "should respond with method not found error when requested method does not exist" {
    const Context = struct {};
    const server = Server(Context){
        .info = .{ .name = "test server", .version = "1.2.3" },
        .tools = &.{},
    };
    var context = Context{};
    var response = std.Io.Writer.Allocating.init(testing.allocator);
    defer response.deinit();
    const status = try server.handle(&context, &.{ .protocol_version = "2026-07-28", .method = "prompts/list" },
        \\{
        \\  "jsonrpc": "2.0",
        \\  "id": 8,
        \\  "method": "prompts/list",
        \\  "params": {
        \\    "_meta": {
        \\      "io.modelcontextprotocol/protocolVersion": "2026-07-28",
        \\      "io.modelcontextprotocol/clientCapabilities": {}
        \\    }
        \\  }
        \\}
    , &response.writer);
    try testing.expectEqual(.not_found, status);
    try expectEqualJson(
        \\{
        \\  "jsonrpc": "2.0",
        \\  "id": 8,
        \\  "error": {
        \\    "code": -32601,
        \\    "message": "1) Unknown method: prompts/list"
        \\  }
        \\}
    , response.written());
}

test "should respond with header mismatch error when headers do not match the request body" {
    const Context = struct {};
    const Empty = struct {};
    const server = Server(Context){
        .info = .{ .name = "test server", .version = "1.2.3" },
        .tools = &.{.from(.{ .name = "empty", .description = "Does nothing." }, Empty, Empty, struct {
            fn call(_: *Context, _: *const Empty) !Empty {
                unreachable;
            }
        }.call)},
    };
    var context = Context{};

    var response_1 = std.Io.Writer.Allocating.init(testing.allocator);
    defer response_1.deinit();
    const status_1 = try server.handle(&context, &.{ .protocol_version = "2026-07-28" },
        \\{
        \\  "jsonrpc": "2.0",
        \\  "id": 9,
        \\  "method": "tools/list",
        \\  "params": {
        \\    "_meta": {
        \\      "io.modelcontextprotocol/protocolVersion": "2026-07-28",
        \\      "io.modelcontextprotocol/clientCapabilities": {}
        \\    }
        \\  }
        \\}
    , &response_1.writer);
    try testing.expectEqual(.bad_request, status_1);
    try expectEqualJson(
        \\{
        \\  "jsonrpc": "2.0",
        \\  "id": 9,
        \\  "error": {
        \\    "code": -32020,
        \\    "message": "1) Mcp-Method header does not match the request method: tools/list"
        \\  }
        \\}
    , response_1.written());

    var response_2 = std.Io.Writer.Allocating.init(testing.allocator);
    defer response_2.deinit();
    const status_2 = try server.handle(&context, &.{ .protocol_version = "2025-11-25", .method = "tools/list" },
        \\{
        \\  "jsonrpc": "2.0",
        \\  "id": 9,
        \\  "method": "tools/list",
        \\  "params": {
        \\    "_meta": {
        \\      "io.modelcontextprotocol/protocolVersion": "2026-07-28",
        \\      "io.modelcontextprotocol/clientCapabilities": {}
        \\    }
        \\  }
        \\}
    , &response_2.writer);
    try testing.expectEqual(.bad_request, status_2);
    try expectEqualJson(
        \\{
        \\  "jsonrpc": "2.0",
        \\  "id": 9,
        \\  "error": {
        \\    "code": -32020,
        \\    "message": "1) MCP-Protocol-Version header does not match the request protocol version: 2026-07-28"
        \\  }
        \\}
    , response_2.written());

    var response_3 = std.Io.Writer.Allocating.init(testing.allocator);
    defer response_3.deinit();
    const status_3 = try server.handle(&context, &.{ .protocol_version = "2026-07-28", .method = "tools/call", .name = "other" },
        \\{
        \\  "jsonrpc": "2.0",
        \\  "id": 9,
        \\  "method": "tools/call",
        \\  "params": {
        \\    "name": "empty",
        \\    "_meta": {
        \\      "io.modelcontextprotocol/protocolVersion": "2026-07-28",
        \\      "io.modelcontextprotocol/clientCapabilities": {}
        \\    }
        \\  }
        \\}
    , &response_3.writer);
    try testing.expectEqual(.bad_request, status_3);
    try expectEqualJson(
        \\{
        \\  "jsonrpc": "2.0",
        \\  "id": 9,
        \\  "error": {
        \\    "code": -32020,
        \\    "message": "1) Mcp-Name header does not match the tool name: empty"
        \\  }
        \\}
    , response_3.written());
}

test "should respond with unsupported protocol version error when protocol version is not supported" {
    const Context = struct {};
    const server = Server(Context){
        .info = .{ .name = "test server", .version = "1.2.3" },
        .tools = &.{},
    };
    var context = Context{};
    var response = std.Io.Writer.Allocating.init(testing.allocator);
    defer response.deinit();
    const status = try server.handle(&context, &.{ .protocol_version = "1999-01-01", .method = "tools/list" },
        \\{
        \\  "jsonrpc": "2.0",
        \\  "id": 10,
        \\  "method": "tools/list",
        \\  "params": {
        \\    "_meta": {
        \\      "io.modelcontextprotocol/protocolVersion": "1999-01-01",
        \\      "io.modelcontextprotocol/clientCapabilities": {}
        \\    }
        \\  }
        \\}
    , &response.writer);
    try testing.expectEqual(.bad_request, status);
    try expectEqualJson(
        \\{
        \\  "jsonrpc": "2.0",
        \\  "id": 10,
        \\  "error": {
        \\    "code": -32022,
        \\    "message": "1) Unsupported protocol version: 1999-01-01",
        \\    "data": {
        \\      "supported": [
        \\        "2026-07-28"
        \\      ],
        \\      "requested": "1999-01-01"
        \\    }
        \\  }
        \\}
    , response.written());
}

test "should respond with invalid params error when request metadata is missing" {
    const Context = struct {};
    const server = Server(Context){
        .info = .{ .name = "test server", .version = "1.2.3" },
        .tools = &.{},
    };
    var context = Context{};
    var response = std.Io.Writer.Allocating.init(testing.allocator);
    defer response.deinit();
    const status = try server.handle(&context, &.{ .protocol_version = "2026-07-28", .method = "tools/list" },
        \\{
        \\  "jsonrpc": "2.0",
        \\  "id": 11,
        \\  "method": "tools/list"
        \\}
    , &response.writer);
    try testing.expectEqual(.bad_request, status);
    const parsed = try std.json.parseFromSlice(std.json.Value, testing.allocator, response.written(), .{});
    defer parsed.deinit();
    try testing.expectEqual(11, parsed.value.object.get("id").?.integer);
    try testing.expectEqual(-32602, parsed.value.object.get("error").?.object.get("code").?.integer);
}

test "should respond with accepted status and empty body when notification is received" {
    const Context = struct {};
    const server = Server(Context){
        .info = .{ .name = "test server", .version = "1.2.3" },
        .tools = &.{},
    };
    var context = Context{};
    var response = std.Io.Writer.Allocating.init(testing.allocator);
    defer response.deinit();
    const status = try server.handle(&context, &.{ .protocol_version = "2026-07-28", .method = "notifications/initialized" },
        \\{
        \\  "jsonrpc": "2.0",
        \\  "method": "notifications/initialized"
        \\}
    , &response.writer);
    try testing.expectEqual(.accepted, status);
    try testing.expectEqualStrings("", response.written());
}

test "should respond with parse error without ID when request is not valid JSON" {
    const Context = struct {};
    const server = Server(Context){
        .info = .{ .name = "test server", .version = "1.2.3" },
        .tools = &.{},
    };
    var context = Context{};
    var response = std.Io.Writer.Allocating.init(testing.allocator);
    defer response.deinit();
    const status = try server.handle(&context, &.{}, "{\"jsonrpc\":", &response.writer);
    try testing.expectEqual(.bad_request, status);
    const parsed = try std.json.parseFromSlice(std.json.Value, testing.allocator, response.written(), .{});
    defer parsed.deinit();
    try testing.expectEqual(null, parsed.value.object.get("id"));
    try testing.expectEqual(-32700, parsed.value.object.get("error").?.object.get("code").?.integer);
}

test "should call raw tool with request body when raw tool call is requested" {
    const Context = struct {};
    const Arguments = struct { values: misc.BoundedArray(1024, u8, 0, false) };
    const Output = struct { count: usize };
    const server = Server(Context){
        .info = .{ .name = "test server", .version = "1.2.3" },
        .tools = &.{.fromRaw(.{ .name = "count", .description = "Counts values." }, Arguments, Output, struct {
            fn call(_: *Context, body: []const u8) !Output {
                var reader = std.Io.Reader.fixed(body);
                var json_reader = std.json.Reader.init(testing.allocator, &reader);
                defer json_reader.deinit();
                try mcp.json_rpc.seekParam(&json_reader, testing.allocator, &.{ "arguments", "values" });
                var list = try io.readLargeJsonArrayInner(u8, testing.allocator, &json_reader, testing.allocator, null, &.strict);
                defer list.deinit(testing.allocator);
                return .{ .count = list.items.len };
            }
        }.call)},
    };
    var context = Context{};
    var response = std.Io.Writer.Allocating.init(testing.allocator);
    defer response.deinit();
    const status = try server.handle(&context, &.{ .protocol_version = "2026-07-28", .method = "tools/call", .name = "count" },
        \\{
        \\  "jsonrpc": "2.0",
        \\  "id": 12,
        \\  "method": "tools/call",
        \\  "params": {
        \\    "name": "count",
        \\    "arguments": {
        \\      "values": [
        \\        1,
        \\        2,
        \\        3
        \\      ]
        \\    },
        \\    "_meta": {
        \\      "io.modelcontextprotocol/protocolVersion": "2026-07-28",
        \\      "io.modelcontextprotocol/clientCapabilities": {}
        \\    }
        \\  }
        \\}
    , &response.writer);
    try testing.expectEqual(.ok, status);
    try expectEqualJson(
        \\{
        \\  "jsonrpc": "2.0",
        \\  "id": 12,
        \\  "result": {
        \\    "resultType": "complete",
        \\    "content": [
        \\      {
        \\        "type": "text",
        \\        "text": "{\"count\":3}"
        \\      }
        \\    ],
        \\    "structuredContent": {
        \\      "count": 3
        \\    }
        \\  }
        \\}
    , response.written());
}

test "should respond with invalid params error when raw tool callback returns invalid arguments error" {
    const Context = struct {};
    const Empty = struct {};
    const server = Server(Context){
        .info = .{ .name = "test server", .version = "1.2.3" },
        .tools = &.{.fromRaw(.{ .name = "raw", .description = "Reads raw." }, Empty, Empty, struct {
            fn call(_: *Context, _: []const u8) !Empty {
                misc.error_context.new("Values are missing.", .{});
                return error.InvalidArguments;
            }
        }.call)},
    };
    var context = Context{};
    var response = std.Io.Writer.Allocating.init(testing.allocator);
    defer response.deinit();
    const status = try server.handle(&context, &.{ .protocol_version = "2026-07-28", .method = "tools/call", .name = "raw" },
        \\{
        \\  "jsonrpc": "2.0",
        \\  "id": 13,
        \\  "method": "tools/call",
        \\  "params": {
        \\    "name": "raw",
        \\    "_meta": {
        \\      "io.modelcontextprotocol/protocolVersion": "2026-07-28",
        \\      "io.modelcontextprotocol/clientCapabilities": {}
        \\    }
        \\  }
        \\}
    , &response.writer);
    try testing.expectEqual(.bad_request, status);
    try expectEqualJson(
        \\{
        \\  "jsonrpc": "2.0",
        \\  "id": 13,
        \\  "error": {
        \\    "code": -32602,
        \\    "message": "1) Invalid arguments of tool: raw\n2) Values are missing."
        \\  }
        \\}
    , response.written());
}

test "should return error when response can't be written" {
    const Context = struct {};
    const server = Server(Context){
        .info = .{ .name = "test server", .version = "1.2.3" },
        .tools = &.{},
    };
    var context = Context{};
    var failing_allocator = testing.FailingAllocator.init(testing.allocator, .{ .fail_index = 0 });
    var response = std.Io.Writer.Allocating.init(failing_allocator.allocator());
    defer response.deinit();
    const result = server.handle(&context, &.{ .protocol_version = "2026-07-28", .method = "tools/list" },
        \\{
        \\  "jsonrpc": "2.0",
        \\  "id": 14,
        \\  "method": "tools/list",
        \\  "params": {
        \\    "_meta": {
        \\      "io.modelcontextprotocol/protocolVersion": "2026-07-28",
        \\      "io.modelcontextprotocol/clientCapabilities": {}
        \\    }
        \\  }
        \\}
    , &response.writer);
    try testing.expectError(error.WriteFailed, result);
}
