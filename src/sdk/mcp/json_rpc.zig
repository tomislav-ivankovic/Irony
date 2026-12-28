const std = @import("std");
const io = @import("../io/root.zig");
const misc = @import("../misc/root.zig");

const scratch_size = 1024;

pub const Id = union(enum) {
    int: i64,
    string: String,

    const Self = @This();
    pub const String = misc.BoundedString(64);

    pub fn writeJson(self: *const Self, writer: *std.Io.Writer, whitespace: *const io.JsonWhitespace) !void {
        switch (self.*) {
            .int => |*int| io.writeJsonValueInner(i64, int, writer, whitespace, null) catch |err| {
                misc.error_context.append("Failed to write integer ID.", .{});
                return err;
            },
            .string => |*string| io.writeJsonValueInner(String, string, writer, whitespace, null) catch |err| {
                misc.error_context.append("Failed to write string ID.", .{});
                return err;
            },
        }
    }

    pub fn readJson(
        self: *Self,
        reader: *std.json.Reader,
        allocator: std.mem.Allocator,
        default: ?*const Self,
        options: *const io.JsonReadOptions,
    ) !void {
        _ = default;
        const token_type = reader.peekNextTokenType() catch |err| {
            misc.error_context.new("Failed to peek ID token type.", .{});
            return err;
        };
        switch (token_type) {
            .number => {
                var int: i64 = undefined;
                io.readJsonValueInner(i64, reader, allocator, &int, null, options) catch |err| {
                    misc.error_context.append("Failed to read integer ID.", .{});
                    return err;
                };
                self.* = .{ .int = int };
            },
            .string => {
                var string: String = undefined;
                io.readJsonValueInner(String, reader, allocator, &string, null, options) catch |err| {
                    misc.error_context.append("Failed to read string ID.", .{});
                    return err;
                };
                self.* = .{ .string = string };
            },
            else => {
                misc.error_context.new("Expected number or string ID but got: {s}", .{@tagName(token_type)});
                return error.UnexpectedToken;
            },
        }
    }

    pub fn writeJsonSchema(
        writer: *std.Io.Writer,
        whitespace: *const io.JsonWhitespace,
        options: *const io.JsonSchemaOptions,
    ) !void {
        const indented_whitespace = whitespace.indented();
        const variant_whitespace = indented_whitespace.indented();
        writer.writeAll("{") catch |err| {
            misc.error_context.new("Failed to write schema begin token.", .{});
            return err;
        };
        indented_whitespace.write(writer) catch |err| {
            misc.error_context.append("Failed to write any of keyword whitespace.", .{});
            return err;
        };
        writer.writeAll("\"anyOf\":") catch |err| {
            misc.error_context.new("Failed to write any of keyword.", .{});
            return err;
        };
        indented_whitespace.writeSpace(writer) catch |err| {
            misc.error_context.append("Failed to write any of value whitespace.", .{});
            return err;
        };
        writer.writeByte('[') catch |err| {
            misc.error_context.new("Failed to write any of begin token.", .{});
            return err;
        };
        variant_whitespace.write(writer) catch |err| {
            misc.error_context.append("Failed to write integer schema whitespace.", .{});
            return err;
        };
        io.writeJsonSchemaInner(i64, writer, &variant_whitespace, options) catch |err| {
            misc.error_context.append("Failed to write integer schema.", .{});
            return err;
        };
        writer.writeByte(',') catch |err| {
            misc.error_context.new("Failed to write variant separator.", .{});
            return err;
        };
        variant_whitespace.write(writer) catch |err| {
            misc.error_context.append("Failed to write string schema whitespace.", .{});
            return err;
        };
        io.writeJsonSchemaInner(String, writer, &variant_whitespace, options) catch |err| {
            misc.error_context.append("Failed to write string schema.", .{});
            return err;
        };
        indented_whitespace.write(writer) catch |err| {
            misc.error_context.append("Failed to write any of end token whitespace.", .{});
            return err;
        };
        writer.writeByte(']') catch |err| {
            misc.error_context.new("Failed to write any of end token.", .{});
            return err;
        };
        whitespace.write(writer) catch |err| {
            misc.error_context.append("Failed to write schema end token whitespace.", .{});
            return err;
        };
        writer.writeByte('}') catch |err| {
            misc.error_context.new("Failed to write schema end token.", .{});
            return err;
        };
    }
};

pub const Method = misc.BoundedString(128);

pub const Request = struct {
    id: ?Id,
    method: Method,
};

pub const ErrorCode = enum(i32) {
    parse_error = -32700,
    invalid_request = -32600,
    method_not_found = -32601,
    invalid_params = -32602,
    internal_error = -32603,
    header_mismatch = -32020,
    missing_required_client_capability = -32021,
    unsupported_protocol_version = -32022,

    const Self = @This();

    pub fn fromReadError(err: anyerror, phase: ReadPhase) Self {
        return switch (err) {
            error.SyntaxError, error.UnexpectedEndOfInput => .parse_error,
            error.OutOfMemory => .internal_error,
            else => switch (phase) {
                .request => .invalid_request,
                .params => .invalid_params,
            },
        };
    }
};

pub const ReadPhase = enum { request, params };

pub fn readRequest(body: []const u8) !Request {
    var reader = std.Io.Reader.fixed(body);
    const envelope = io.readJsonValue(Envelope, &reader, null, &.strict) catch |err| {
        misc.error_context.append("Failed to read request envelope.", .{});
        return err;
    };
    if (!std.mem.eql(u8, envelope.jsonrpc.asSlice(), "2.0")) {
        misc.error_context.new("Unsupported JSON-RPC version: {s}", .{envelope.jsonrpc.asSlice()});
        return error.UnsupportedVersion;
    }
    if (envelope.id != null) {
        return .{ .id = envelope.id, .method = envelope.method };
    }
    var id_reader = std.Io.Reader.fixed(body);
    var scratch_buffer: [scratch_size]u8 = undefined;
    var scratch_allocator = std.heap.FixedBufferAllocator.init(&scratch_buffer);
    var json_reader = std.json.Reader.init(scratch_allocator.allocator(), &id_reader);
    defer json_reader.deinit();
    io.seekJsonField(&json_reader, scratch_allocator.allocator(), "id") catch |err| switch (err) {
        error.FieldNotFound => return .{ .id = null, .method = envelope.method },
        else => {
            misc.error_context.append("Failed to check whether the null ID is missing or explicit.", .{});
            return err;
        },
    };
    misc.error_context.new("Request ID must not be null.", .{});
    return error.NullId;
}

pub fn readParams(Params: type, body: []const u8) !Params {
    var reader = std.Io.Reader.fixed(body);
    var scratch_buffer: [scratch_size]u8 = undefined;
    var scratch_allocator = std.heap.FixedBufferAllocator.init(&scratch_buffer);
    var json_reader = std.json.Reader.init(scratch_allocator.allocator(), &reader);
    defer json_reader.deinit();
    io.seekJsonField(&json_reader, scratch_allocator.allocator(), "params") catch |err| switch (err) {
        error.FieldNotFound => {
            var empty_reader = std.Io.Reader.fixed("{}");
            return io.readJsonValue(Params, &empty_reader, null, &.strict) catch |empty_err| {
                misc.error_context.append("Failed to read missing params as an empty object.", .{});
                return empty_err;
            };
        },
        else => {
            misc.error_context.append("Failed to seek params.", .{});
            return err;
        },
    };
    var params: Params = undefined;
    io.readJsonValueInner(Params, &json_reader, scratch_allocator.allocator(), &params, null, &.strict) catch |err| {
        misc.error_context.append("Failed to read params.", .{});
        return err;
    };
    return params;
}

pub fn seekParam(
    reader: *std.json.Reader,
    scratch_allocator: std.mem.Allocator,
    path: []const []const u8,
) !void {
    io.seekJsonField(reader, scratch_allocator, "params") catch |err| {
        misc.error_context.append("Failed to seek params.", .{});
        return err;
    };
    for (path) |name| {
        io.seekJsonField(reader, scratch_allocator, name) catch |err| {
            misc.error_context.append("Failed to seek param: {s}", .{name});
            return err;
        };
    }
}

pub fn beginResult(writer: *std.Io.Writer, id: *const Id) !void {
    writer.writeAll("{\"jsonrpc\":\"2.0\",\"id\":") catch |err| {
        misc.error_context.new("Failed to write response begin.", .{});
        return err;
    };
    io.writeJsonValueInner(Id, id, writer, &.none, null) catch |err| {
        misc.error_context.append("Failed to write response ID.", .{});
        return err;
    };
    writer.writeAll(",\"result\":") catch |err| {
        misc.error_context.new("Failed to write result key.", .{});
        return err;
    };
}

pub fn endResult(writer: *std.Io.Writer) !void {
    writer.writeByte('}') catch |err| {
        misc.error_context.new("Failed to write response end.", .{});
        return err;
    };
}

pub fn writeError(
    Data: type,
    writer: *std.Io.Writer,
    id: ?*const Id,
    code: ErrorCode,
    message: []const u8,
    data: ?*const Data,
) !void {
    writer.writeAll("{\"jsonrpc\":\"2.0\",") catch |err| {
        misc.error_context.new("Failed to write response begin.", .{});
        return err;
    };
    if (id) |id_pointer| {
        writer.writeAll("\"id\":") catch |err| {
            misc.error_context.new("Failed to write ID key.", .{});
            return err;
        };
        io.writeJsonValueInner(Id, id_pointer, writer, &.none, null) catch |err| {
            misc.error_context.append("Failed to write response ID.", .{});
            return err;
        };
        writer.writeByte(',') catch |err| {
            misc.error_context.new("Failed to write ID separator.", .{});
            return err;
        };
    }
    writer.print("\"error\":{{\"code\":{},\"message\":", .{@backingInt(code)}) catch |err| {
        misc.error_context.new("Failed to write error code.", .{});
        return err;
    };
    std.json.Stringify.encodeJsonString(message, .{}, writer) catch |err| {
        misc.error_context.new("Failed to write error message.", .{});
        return err;
    };
    if (data) |data_pointer| {
        writer.writeAll(",\"data\":") catch |err| {
            misc.error_context.new("Failed to write data key.", .{});
            return err;
        };
        io.writeJsonValueInner(Data, data_pointer, writer, &.none, null) catch |err| {
            misc.error_context.append("Failed to write error data.", .{});
            return err;
        };
    }
    writer.writeAll("}}") catch |err| {
        misc.error_context.new("Failed to write response end.", .{});
        return err;
    };
}

const Envelope = struct {
    jsonrpc: misc.BoundedString(8),
    id: ?Id = null,
    method: Method,
};

const testing = std.testing;

test "readRequest should read request with integer ID" {
    const request = try readRequest(
        \\{"jsonrpc":"2.0","id":1,"method":"tools/list"}
    );
    try testing.expectEqual(Request{ .id = .{ .int = 1 }, .method = .fromArray("tools/list".*) }, request);
}

test "readRequest should read request with string ID and fields in any order" {
    const request = try readRequest(
        \\{"params":{"a":1},"method":"tools/call","id":"abc","jsonrpc":"2.0"}
    );
    try testing.expectEqual(
        Request{ .id = .{ .string = .fromArray("abc".*) }, .method = .fromArray("tools/call".*) },
        request,
    );
}

test "readRequest should read notification without ID" {
    const request = try readRequest(
        \\{"jsonrpc":"2.0","method":"notifications/initialized"}
    );
    try testing.expectEqual(Request{ .id = null, .method = .fromArray("notifications/initialized".*) }, request);
}

test "readRequest should error on ID that is not an integer or a short enough string" {
    try testing.expectError(error.InvalidCharacter, readRequest(
        \\{"jsonrpc":"2.0","id":1.5,"method":"m"}
    ));
    try testing.expectError(error.InvalidCharacter, readRequest(
        \\{"jsonrpc":"2.0","id":1e3,"method":"m"}
    ));
    try testing.expectError(error.Overflow, readRequest(
        \\{"jsonrpc":"2.0","id":99999999999999999999,"method":"m"}
    ));
    try testing.expectError(error.TooLong, readRequest(
        \\{"jsonrpc":"2.0","id":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa","method":"m"}
    ));
    try testing.expectError(error.UnexpectedToken, readRequest(
        \\{"jsonrpc":"2.0","id":true,"method":"m"}
    ));
    try testing.expectError(error.NullId, readRequest(
        \\{"jsonrpc":"2.0","id":null,"method":"m"}
    ));
}

test "readRequest should error on invalid envelope" {
    try testing.expectError(error.UnsupportedVersion, readRequest(
        \\{"jsonrpc":"1.0","id":1,"method":"m"}
    ));
    try testing.expectError(error.FieldNotFound, readRequest(
        \\{"id":1,"method":"m"}
    ));
    try testing.expectError(error.FieldNotFound, readRequest(
        \\{"jsonrpc":"2.0","id":1}
    ));
    try testing.expectError(error.UnexpectedToken, readRequest(
        \\[{"jsonrpc":"2.0","id":1,"method":"m"}]
    ));
}

test "readRequest should error on invalid JSON" {
    try testing.expectError(error.UnexpectedEndOfInput, readRequest(
        \\{"jsonrpc":"2.0","id":1,"method":"m"
    ));
    try testing.expectError(error.SyntaxError, readRequest(
        \\{"jsonrpc":"2.0","id":1,"method":"m"} x
    ));
}

test "readParams should read params that come before method" {
    const Params = struct { a: u8, b: bool };
    const params = try readParams(Params,
        \\{"params":{"a":1,"b":true},"jsonrpc":"2.0","id":1,"method":"m"}
    );
    try testing.expectEqual(Params{ .a = 1, .b = true }, params);
}

test "readParams should read missing params as empty object" {
    const Params = struct { a: u8 = 2 };
    const params = try readParams(Params,
        \\{"jsonrpc":"2.0","id":1,"method":"m"}
    );
    try testing.expectEqual(Params{ .a = 2 }, params);
}

test "readParams should error on missing params when params have required fields" {
    const Params = struct { a: u8 };
    try testing.expectError(error.FieldNotFound, readParams(Params,
        \\{"jsonrpc":"2.0","id":1,"method":"m"}
    ));
}

test "seekParam should position reader at nested param" {
    var reader = std.Io.Reader.fixed(
        \\{"jsonrpc":"2.0","id":1,"method":"m","params":{"name":"n","arguments":{"sequence":[1,2]}}}
    );
    var json_reader = std.json.Reader.init(testing.allocator, &reader);
    defer json_reader.deinit();
    try seekParam(&json_reader, testing.allocator, &.{ "arguments", "sequence" });
    var value: [2]u8 = undefined;
    try io.readJsonValueInner([2]u8, &json_reader, testing.allocator, &value, null, &.strict);
    try testing.expectEqual([2]u8{ 1, 2 }, value);
}

test "ErrorCode.fromReadError should map read errors to error codes" {
    try testing.expectEqual(ErrorCode.parse_error, ErrorCode.fromReadError(error.SyntaxError, .request));
    try testing.expectEqual(ErrorCode.parse_error, ErrorCode.fromReadError(error.UnexpectedEndOfInput, .params));
    try testing.expectEqual(ErrorCode.internal_error, ErrorCode.fromReadError(error.OutOfMemory, .params));
    try testing.expectEqual(ErrorCode.invalid_request, ErrorCode.fromReadError(error.FieldNotFound, .request));
    try testing.expectEqual(ErrorCode.invalid_params, ErrorCode.fromReadError(error.FieldNotFound, .params));
}

test "beginResult and endResult should write result response around the result value" {
    var buffer: [128]u8 = undefined;
    var writer = std.Io.Writer.fixed(&buffer);
    try beginResult(&writer, &.{ .int = 7 });
    try writer.writeAll("{\"a\":1}");
    try endResult(&writer);
    try testing.expectEqualStrings(
        \\{"jsonrpc":"2.0","id":7,"result":{"a":1}}
    , writer.buffered());
}

test "beginResult should write string ID" {
    var buffer: [128]u8 = undefined;
    var writer = std.Io.Writer.fixed(&buffer);
    try beginResult(&writer, &.{ .string = .fromArray("a\"b".*) });
    try testing.expectEqualStrings(
        \\{"jsonrpc":"2.0","id":"a\"b","result":
    , writer.buffered());
}

test "writeError should write error response with ID and without data" {
    var buffer: [128]u8 = undefined;
    var writer = std.Io.Writer.fixed(&buffer);
    try writeError(
        void,
        &writer,
        &.{ .int = 3 },
        .method_not_found,
        "Method \"x\" not found.",
        null,
    );
    try testing.expectEqualStrings(
        \\{"jsonrpc":"2.0","id":3,"error":{"code":-32601,"message":"Method \"x\" not found."}}
    , writer.buffered());
}

test "writeError should write error response without ID and with data" {
    const Data = struct { requested: misc.BoundedString(16) };
    var buffer: [128]u8 = undefined;
    var writer = std.Io.Writer.fixed(&buffer);
    try writeError(
        Data,
        &writer,
        null,
        .unsupported_protocol_version,
        "Unsupported protocol version",
        &.{
            .requested = .fromArray("1999-01-01".*),
        },
    );
    try testing.expectEqualStrings(
        \\{"jsonrpc":"2.0","error":{"code":-32022,"message":"Unsupported protocol version","data":{"requested":"1999-01-01"}}}
    , writer.buffered());
}

test "Id.writeJsonSchema should write integer or string schema" {
    var buffer: [256]u8 = undefined;
    var writer = std.Io.Writer.fixed(&buffer);
    try io.writeJsonSchema(Id, &writer, &.{ .new_line = .{} }, &.input);
    try testing.expectEqualStrings(
        \\{
        \\  "anyOf": [
        \\    {
        \\      "type": "integer",
        \\      "minimum": -9223372036854775808,
        \\      "maximum": 9223372036854775807
        \\    },
        \\    {
        \\      "type": "string",
        \\      "maxLength": 64
        \\    }
        \\  ]
        \\}
    , writer.buffered());
}
