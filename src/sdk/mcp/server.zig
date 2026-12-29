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
    selectable: bool = false,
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

    pub const change = ToolAnnotations{
        .read_only = false,
        .destructive = false,
        .idempotent = false,
        .open_world = false,
    };

    pub const idempotent_change = ToolAnnotations{
        .read_only = false,
        .destructive = false,
        .idempotent = true,
        .open_world = false,
    };

    pub const destructive_change = ToolAnnotations{
        .read_only = false,
        .destructive = true,
        .idempotent = false,
        .open_world = false,
    };

    pub const destructive_idempotent_change = ToolAnnotations{
        .read_only = false,
        .destructive = true,
        .idempotent = true,
        .open_world = false,
    };
};

pub const NoArguments = struct {};

pub fn Tool(comptime Context: type) type {
    return struct {
        metadata: ToolMetadata,
        writeInputSchema: *const fn (writer: *std.Io.Writer) anyerror!void,
        writeOutputSchema: *const fn (writer: *std.Io.Writer) anyerror!void,
        call: *const fn (context: *Context, body: []const u8, id: *const mcp.json_rpc.Id, writer: *std.Io.Writer) anyerror!void,

        const Self = @This();

        pub fn Definition(comptime Arguments: type, comptime Output: type) type {
            return struct {
                metadata: ToolMetadata,
                function: ?fn (context: *Context, arguments: *const Arguments) anyerror!Output = null,
                raw_function: ?fn (context: *Context, body: []const u8) anyerror!Output = null,
                deinit: ?fn (context: *Context, output: *Output) void = null,
            };
        }

        pub fn from(
            comptime Arguments: type,
            comptime Output: type,
            comptime definition: Definition(Arguments, Output),
        ) Self {
            const metadata = definition.metadata;
            if ((definition.function == null) == (definition.raw_function == null)) {
                @compileError("Tool definition needs exactly one of function and raw_function: " ++ metadata.name);
            }
            const Impl = struct {
                fn call(context: *Context, body: []const u8, id: *const mcp.json_rpc.Id, writer: *std.Io.Writer) anyerror!void {
                    const function = definition.function orelse return callRaw(context, body, id, writer);
                    const arguments = readArguments(Arguments, body) catch |err| {
                        misc.error_context.append("Invalid arguments of tool {s}. ({s})", .{ metadata.name, @errorName(err) });
                        return error.InvalidArguments;
                    };
                    const selection = readToolSelection(metadata, Output, body) catch |err| {
                        const failure: anyerror!Output = err;
                        return writeToolCallResponse(Output, writer, id, &failure, null);
                    };
                    var result = function(context, &arguments);
                    defer deinitResult(context, &result);
                    return writeToolCallResponse(Output, writer, id, &result, if (selection) |*value| value else null);
                }

                fn callRaw(context: *Context, body: []const u8, id: *const mcp.json_rpc.Id, writer: *std.Io.Writer) anyerror!void {
                    const function = definition.raw_function.?;
                    const selection = readToolSelection(metadata, Output, body) catch |err| {
                        const failure: anyerror!Output = err;
                        return writeToolCallResponse(Output, writer, id, &failure, null);
                    };
                    var result = function(context, body);
                    defer deinitResult(context, &result);
                    if (result == error.InvalidArguments) {
                        misc.error_context.append("Invalid arguments of tool: {s}", .{metadata.name});
                        return error.InvalidArguments;
                    }
                    return writeToolCallResponse(Output, writer, id, &result, if (selection) |*value| value else null);
                }

                fn deinitResult(context: *Context, result: *anyerror!Output) void {
                    const deinitOutput = definition.deinit orelse return;
                    if (result.*) |*output| {
                        deinitOutput(context, output);
                    } else |_| {}
                }
            };
            const Schemas = ToolSchemas(InputArguments(metadata, Arguments), Output);
            return .{
                .metadata = selectableMetadata(metadata),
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
                const data = UnsupportedVersionData{ .requested = requested_version.* };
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
    supported: []const []const u8 = &.{protocol_version},
    requested: misc.BoundedString(32),
};

const Message = misc.BoundedString(max_message_size);

const max_selection_json_pointers = 32;
const max_selection_json_pointer_len = 256;

const SelectionJsonPointers = misc.BoundedArray(
    max_selection_json_pointers,
    misc.BoundedString(max_selection_json_pointer_len),
    .empty,
    false,
);

const SelectionArguments = struct {
    selection: ?SelectionJsonPointers = null,
};

const selection_description =
    \\
    \\Optional selection is a list of JSON pointers (RFC 6901) to the parts of the output to return,
    \\where * matches every element of an array or every key of an object with fixed keys.
    \\Selected parts keep their nesting. Array elements and union variants that are not selected are written as {}.
    \\Without selection, the whole output is returned.
;

fn selectableMetadata(comptime metadata: ToolMetadata) ToolMetadata {
    if (!metadata.selectable) {
        return metadata;
    }
    var result = metadata;
    result.description = metadata.description ++ selection_description;
    return result;
}

fn InputArguments(comptime metadata: ToolMetadata, comptime Arguments: type) type {
    if (!metadata.selectable) {
        return Arguments;
    }
    const info = @typeInfo(Arguments).@"struct";
    for (info.field_names) |field_name| {
        if (std.mem.eql(u8, field_name, "selection")) {
            @compileError("Arguments of a selectable tool can not have a field named selection: " ++ @typeName(Arguments));
        }
    }
    const selection_info = @typeInfo(SelectionArguments).@"struct";
    return @Struct(
        .auto,
        null,
        info.field_names ++ selection_info.field_names,
        info.field_types ++ selection_info.field_types,
        info.field_attrs ++ selection_info.field_attrs,
    );
}

fn readToolSelection(comptime metadata: ToolMetadata, comptime Output: type, body: []const u8) !?io.JsonSelection {
    if (!metadata.selectable) {
        return null;
    }
    const arguments = readArguments(SelectionArguments, body) catch |err| {
        misc.error_context.append("Failed to read selection of tool: {s}", .{metadata.name});
        return err;
    };
    const json_pointers = if (arguments.selection) |*json_pointers| json_pointers else return null;
    var slices: [max_selection_json_pointers][]const u8 = undefined;
    for (json_pointers.asSlice(), 0..) |*json_pointer, index| {
        slices[index] = json_pointer.asSlice();
    }
    return io.JsonSelection.fromJsonPointers(Output, slices[0..json_pointers.len]) catch |err| {
        misc.error_context.append("Invalid selection.", .{});
        return err;
    };
}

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

fn writeToolCallResponse(
    Output: type,
    writer: *std.Io.Writer,
    id: *const mcp.json_rpc.Id,
    result: *const anyerror!Output,
    selection: ?*const io.JsonSelection,
) !void {
    errdefer misc.error_context.append("Failed to write tool call response.", .{});
    try mcp.json_rpc.beginResult(writer, id);
    if (result.*) |*value| {
        try writeToolResult(Output, writer, value, selection);
    } else |err| {
        try writeToolError(writer, err);
    }
    try mcp.json_rpc.endResult(writer);
}

fn writeToolResult(Output: type, writer: *std.Io.Writer, output: *const Output, selection: ?*const io.JsonSelection) !void {
    errdefer misc.error_context.append("Failed to write tool result.", .{});
    try writeAll(writer, "{\"resultType\":\"complete\",\"content\":[{\"type\":\"text\",\"text\":\"");
    var text_buffer: [text_buffer_size]u8 = undefined;
    var string_writer = io.JsonStringWriter.fromWriter(writer, &text_buffer);
    var text_writer = string_writer.writer();
    try io.writeJsonValueInner(Output, output, &text_writer, &.none, selection);
    text_writer.flush() catch |err| {
        misc.error_context.new("Failed to flush text content.", .{});
        return err;
    };
    try writeAll(writer, "\"}],\"structuredContent\":");
    try io.writeJsonValueInner(Output, output, writer, &.none, selection);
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
            .from(ArgumentsA, OutputA, .{
                .metadata = .{
                    .name = "a",
                    .title = "Tool A",
                    .description = "Does A.",
                    .annotations = .{ .read_only = true, .destructive = false },
                },
                .function = struct {
                    fn call(_: *Context, _: *const ArgumentsA) !OutputA {
                        unreachable;
                    }
                }.call,
            }),
            .from(Empty, Empty, .{
                .metadata = .{ .name = "b", .description = "Does B." },
                .function = struct {
                    fn call(_: *Context, _: *const Empty) !Empty {
                        unreachable;
                    }
                }.call,
            }),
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
            .from(Echo, Echo, .{
                .metadata = .{ .name = "echo", .description = "Echoes." },
                .function = struct {
                    fn call(context: *Context, arguments: *const Echo) !Echo {
                        context.calls += 1;
                        return arguments.*;
                    }
                }.call,
            }),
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
            .from(Value, Value, .{
                .metadata = .{ .name = "value", .description = "Returns value." },
                .function = struct {
                    fn call(_: *Context, arguments: *const Value) !Value {
                        return arguments.*;
                    }
                }.call,
            }),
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
        .tools = &.{.from(Empty, Empty, .{
            .metadata = .{ .name = "fail", .description = "Fails." },
            .function = struct {
                fn call(_: *Context, _: *const Empty) !Empty {
                    misc.error_context.new("Tool failed on purpose.", .{});
                    return error.Failed;
                }
            }.call,
        })},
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
        .tools = &.{.from(Arguments, Arguments, .{
            .metadata = .{ .name = "value", .description = "Returns value." },
            .function = struct {
                fn call(_: *Context, _: *const Arguments) !Arguments {
                    unreachable;
                }
            }.call,
        })},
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
        .tools = &.{.from(Empty, Empty, .{
            .metadata = .{ .name = "empty", .description = "Does nothing." },
            .function = struct {
                fn call(_: *Context, _: *const Empty) !Empty {
                    unreachable;
                }
            }.call,
        })},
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
        .tools = &.{.from(Arguments, Output, .{
            .metadata = .{ .name = "count", .description = "Counts values." },
            .raw_function = struct {
                fn call(_: *Context, body: []const u8) !Output {
                    var reader = std.Io.Reader.fixed(body);
                    var json_reader = std.json.Reader.init(testing.allocator, &reader);
                    defer json_reader.deinit();
                    try mcp.json_rpc.seekParam(&json_reader, testing.allocator, &.{ "arguments", "values" });
                    var list = try io.readLargeJsonArrayInner(u8, testing.allocator, &json_reader, testing.allocator, null, &.strict);
                    defer list.deinit(testing.allocator);
                    return .{ .count = list.items.len };
                }
            }.call,
        })},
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
        .tools = &.{.from(Empty, Empty, .{
            .metadata = .{ .name = "raw", .description = "Reads raw." },
            .raw_function = struct {
                fn call(_: *Context, _: []const u8) !Empty {
                    misc.error_context.new("Values are missing.", .{});
                    return error.InvalidArguments;
                }
            }.call,
        })},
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

test "should return only the selected parts of the output when a selectable tool is called with a selection" {
    const Context = struct {};
    const Arguments = struct { value: u8 };
    const Output = struct { a: u8, inner: struct { x: u8, y: u8 } };
    const server = Server(Context){
        .info = .{ .name = "test server", .version = "1.2.3" },
        .tools = &.{.from(Arguments, Output, .{
            .metadata = .{ .name = "value", .description = "Returns value.", .selectable = true },
            .function = struct {
                fn call(_: *Context, arguments: *const Arguments) !Output {
                    return .{ .a = arguments.value, .inner = .{ .x = 1, .y = 2 } };
                }
            }.call,
        })},
    };
    var context = Context{};
    var response = std.Io.Writer.Allocating.init(testing.allocator);
    defer response.deinit();
    const status = try server.handle(
        &context,
        &.{ .protocol_version = "2026-07-28", .method = "tools/call", .name = "value" },
        \\{
        \\  "jsonrpc": "2.0",
        \\  "id": 1,
        \\  "method": "tools/call",
        \\  "params": {
        \\    "name": "value",
        \\    "arguments": { "value": 3, "selection": ["/inner/x"] },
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
        \\    "content": [
        \\      {
        \\        "type": "text",
        \\        "text": "{\"inner\":{\"x\":1}}"
        \\      }
        \\    ],
        \\    "structuredContent": {
        \\      "inner": {
        \\        "x": 1
        \\      }
        \\    }
        \\  }
        \\}
    , response.written());
}

test "should respond with an error result without calling the tool when the selection is invalid" {
    const Context = struct { call_count: usize = 0 };
    const Empty = struct {};
    const Output = struct { a: u8, inner: struct { x: u8, y: u8 } };
    const server = Server(Context){
        .info = .{ .name = "test server", .version = "1.2.3" },
        .tools = &.{.from(Empty, Output, .{
            .metadata = .{ .name = "value", .description = "Returns value.", .selectable = true },
            .function = struct {
                fn call(context: *Context, _: *const Empty) !Output {
                    context.call_count += 1;
                    return .{ .a = 0, .inner = .{ .x = 1, .y = 2 } };
                }
            }.call,
        })},
    };
    var context = Context{};
    var response = std.Io.Writer.Allocating.init(testing.allocator);
    defer response.deinit();
    defer misc.error_context.clear();
    const status = try server.handle(
        &context,
        &.{ .protocol_version = "2026-07-28", .method = "tools/call", .name = "value" },
        \\{
        \\  "jsonrpc": "2.0",
        \\  "id": 1,
        \\  "method": "tools/call",
        \\  "params": {
        \\    "name": "value",
        \\    "arguments": { "selection": ["/b"] },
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
    try testing.expectEqual(0, context.call_count);
    try expectEqualJson(
        \\{
        \\  "jsonrpc": "2.0",
        \\  "id": 1,
        \\  "result": {
        \\    "resultType": "complete",
        \\    "content": [
        \\      {
        \\        "type": "text",
        \\        "text": "UnknownField: 1) Invalid selection.\n2) Failed to select JSON pointer: /b\n3) Failed to resolve JSON pointer token: b\n4) Unknown field \"b\". Known fields: a, inner"
        \\      }
        \\    ],
        \\    "isError": true
        \\  }
        \\}
    , response.written());
}

test "should add the selection argument and its description to selectable tools" {
    const Context = struct {};
    const Arguments = struct { value: u8 };
    const Output = struct { a: u8 };
    const tool = Tool(Context).from(Arguments, Output, .{
        .metadata = .{ .name = "value", .description = "Returns value.", .selectable = true },
        .function = struct {
            fn call(_: *Context, arguments: *const Arguments) !Output {
                return .{ .a = arguments.value };
            }
        }.call,
    });
    var schema = std.Io.Writer.Allocating.init(testing.allocator);
    defer schema.deinit();
    try tool.writeInputSchema(&schema.writer);
    try expectEqualJson(
        \\{
        \\  "type": "object",
        \\  "properties": {
        \\    "value": {
        \\      "type": "integer",
        \\      "minimum": 0,
        \\      "maximum": 255
        \\    },
        \\    "selection": {
        \\      "anyOf": [
        \\        {
        \\          "type": "array",
        \\          "items": {
        \\            "type": "string",
        \\            "maxLength": 256
        \\          },
        \\          "maxItems": 32
        \\        },
        \\        {
        \\          "type": "null"
        \\        }
        \\      ],
        \\      "default": null
        \\    }
        \\  },
        \\  "required": [
        \\    "value"
        \\  ]
        \\}
    , schema.written());
    try testing.expectStringStartsWith(tool.metadata.description, "Returns value.\nOptional selection is a list of JSON pointers");
    try testing.expectStringEndsWith(tool.metadata.description, "Without selection, the whole output is returned.");
}

test "should ignore the selection argument of tools that are not selectable" {
    const Context = struct {};
    const Empty = struct {};
    const Output = struct { a: u8, b: u8 };
    const server = Server(Context){
        .info = .{ .name = "test server", .version = "1.2.3" },
        .tools = &.{.from(Empty, Output, .{
            .metadata = .{ .name = "value", .description = "Returns value." },
            .function = struct {
                fn call(_: *Context, _: *const Empty) !Output {
                    return .{ .a = 1, .b = 2 };
                }
            }.call,
        })},
    };
    var context = Context{};
    var response = std.Io.Writer.Allocating.init(testing.allocator);
    defer response.deinit();
    const status = try server.handle(&context, &.{ .protocol_version = "2026-07-28", .method = "tools/call", .name = "value" },
        \\{
        \\  "jsonrpc": "2.0",
        \\  "id": 1,
        \\  "method": "tools/call",
        \\  "params": {
        \\    "name": "value",
        \\    "arguments": { "selection": ["/a"] },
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
        \\  "id": 1,
        \\  "result": {
        \\    "resultType": "complete",
        \\    "content": [
        \\      {
        \\        "type": "text",
        \\        "text": "{\"a\":1,\"b\":2}"
        \\      }
        \\    ],
        \\    "structuredContent": {
        \\      "a": 1,
        \\      "b": 2
        \\    }
        \\  }
        \\}
    , response.written());
}

test "should return only the selected parts of the output when a selectable raw tool is called with a selection" {
    const Context = struct {};
    const Empty = struct {};
    const Output = struct { a: u8, b: u8 };
    const server = Server(Context){
        .info = .{ .name = "test server", .version = "1.2.3" },
        .tools = &.{.from(Empty, Output, .{
            .metadata = .{ .name = "value", .description = "Returns value.", .selectable = true },
            .raw_function = struct {
                fn call(_: *Context, _: []const u8) !Output {
                    return .{ .a = 1, .b = 2 };
                }
            }.call,
        })},
    };
    var context = Context{};
    var response = std.Io.Writer.Allocating.init(testing.allocator);
    defer response.deinit();
    const status = try server.handle(&context, &.{ .protocol_version = "2026-07-28", .method = "tools/call", .name = "value" },
        \\{
        \\  "jsonrpc": "2.0",
        \\  "id": 1,
        \\  "method": "tools/call",
        \\  "params": {
        \\    "name": "value",
        \\    "arguments": { "selection": ["/b"] },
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
        \\  "id": 1,
        \\  "result": {
        \\    "resultType": "complete",
        \\    "content": [
        \\      {
        \\        "type": "text",
        \\        "text": "{\"b\":2}"
        \\      }
        \\    ],
        \\    "structuredContent": {
        \\      "b": 2
        \\    }
        \\  }
        \\}
    , response.written());
}

test "should deinit tool output with the tool context after writing the tool call response" {
    const Context = struct { deinit_count: usize = 0 };
    const Empty = struct {};
    const Output = struct { value: u8 };
    const server = Server(Context){
        .info = .{ .name = "test server", .version = "1.2.3" },
        .tools = &.{.from(Empty, Output, .{
            .metadata = .{ .name = "owned", .description = "Returns owned output." },
            .function = struct {
                fn call(_: *Context, _: *const Empty) !Output {
                    return .{ .value = 5 };
                }
            }.call,
            .deinit = struct {
                fn call(context: *Context, _: *Output) void {
                    context.deinit_count += 1;
                }
            }.call,
        })},
    };
    var context = Context{};
    var response = std.Io.Writer.Allocating.init(testing.allocator);
    defer response.deinit();
    const status = try server.handle(&context, &.{ .protocol_version = "2026-07-28", .method = "tools/call", .name = "owned" },
        \\{
        \\  "jsonrpc": "2.0",
        \\  "id": 1,
        \\  "method": "tools/call",
        \\  "params": {
        \\    "name": "owned",
        \\    "_meta": {
        \\      "io.modelcontextprotocol/protocolVersion": "2026-07-28",
        \\      "io.modelcontextprotocol/clientCapabilities": {}
        \\    }
        \\  }
        \\}
    , &response.writer);
    try testing.expectEqual(.ok, status);
    try testing.expectEqual(1, context.deinit_count);
}
