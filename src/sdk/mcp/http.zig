const std = @import("std");
const builtin = @import("builtin");
const misc = @import("../misc/root.zig");
const mcp = @import("root.zig");

const read_buffer_size = 16 * 1024;
const write_buffer_size = 16 * 1024;
const body_reader_buffer_size = 1024;
const max_header_value_len = 128;

pub const HttpServerOptions = struct {
    path: []const u8 = "/mcp",
    max_body_size: usize = 64 * 1024 * 1024,
    allowed_origins: []const []const u8 = &.{},
};

pub fn HttpServer(comptime Context: type) type {
    return struct {
        server: mcp.Server(Context),
        options: HttpServerOptions,

        const Self = @This();

        pub fn serve(
            self: Self,
            io: std.Io,
            allocator: std.mem.Allocator,
            listener: *std.Io.net.Server,
            context: *Context,
        ) !void {
            var group: std.Io.Group = .init;
            defer group.cancel(io);
            while (true) {
                const stream = listener.accept(io) catch |err| switch (err) {
                    error.ConnectionAborted => continue,
                    else => {
                        misc.error_context.new("Failed to accept connection.", .{});
                        return err;
                    },
                };
                group.concurrent(
                    io,
                    runConnection,
                    .{ self, io, allocator, stream, context },
                ) catch |err| {
                    stream.close(io);
                    misc.error_context.new("Failed to start connection task.", .{});
                    return err;
                };
            }
        }

        pub fn handleHttpRequest(
            self: *const Self,
            context: *Context,
            allocator: std.mem.Allocator,
            request: *std.http.Server.Request,
        ) !void {
            if (!std.mem.eql(u8, getPath(request.head.target), self.options.path)) {
                return respondWithoutBody(request, .not_found, true);
            }
            if (request.head.method != .POST) {
                return request.respond("", .{
                    .status = .method_not_allowed,
                    .extra_headers = &.{.{ .name = "allow", .value = "POST" }},
                }) catch |err| {
                    misc.error_context.new("Failed to respond with method not allowed.", .{});
                    return err;
                };
            }

            var protocol_version: ?HeaderValue = null;
            var method: ?HeaderValue = null;
            var name: ?HeaderValue = null;
            var is_origin_allowed = true;
            var headers = request.iterateHeaders();
            while (headers.next()) |header| {
                if (std.ascii.eqlIgnoreCase(header.name, "origin")) {
                    is_origin_allowed = isAllowedOrigin(header.value, self.options.allowed_origins);
                } else if (std.ascii.eqlIgnoreCase(header.name, "mcp-protocol-version")) {
                    protocol_version = decodeHeaderValue(header.value);
                } else if (std.ascii.eqlIgnoreCase(header.name, "mcp-method")) {
                    method = decodeHeaderValue(header.value);
                } else if (std.ascii.eqlIgnoreCase(header.name, "mcp-name")) {
                    name = decodeHeaderValue(header.value);
                }
            }
            if (!is_origin_allowed) {
                return respondWithoutBody(request, .forbidden, true);
            }
            const content_length = request.head.content_length orelse {
                return respondWithoutBody(request, .length_required, false);
            };
            if (content_length > self.options.max_body_size) {
                return respondWithoutBody(request, .payload_too_large, false);
            }

            const body = allocator.alloc(u8, @intCast(content_length)) catch |err| {
                misc.error_context.new("Failed to allocate request body of size: {}", .{content_length});
                return err;
            };
            defer allocator.free(body);
            var body_reader_buffer: [body_reader_buffer_size]u8 = undefined;
            const body_reader = request.readerExpectContinue(&body_reader_buffer) catch |err| {
                misc.error_context.new("Failed to start reading request body.", .{});
                return err;
            };
            body_reader.readSliceAll(body) catch |err| {
                misc.error_context.new("Failed to read request body.", .{});
                return err;
            };

            const request_headers = mcp.RequestHeaders{
                .protocol_version = if (protocol_version) |*value| value.asSlice() else null,
                .method = if (method) |*value| value.asSlice() else null,
                .name = if (name) |*value| value.asSlice() else null,
            };
            var response = std.Io.Writer.Allocating.init(allocator);
            defer response.deinit();
            const status = self.server.handle(context, &request_headers, body, &response.writer) catch |err| {
                misc.error_context.append("Failed to handle MCP request.", .{});
                if (!builtin.is_test) {
                    misc.error_context.logError(err);
                }
                return respondWithoutBody(request, .internal_server_error, true);
            };
            switch (status) {
                .accepted => return respondWithoutBody(request, .accepted, true),
                else => request.respond(response.written(), .{
                    .status = status,
                    .extra_headers = &.{.{ .name = "content-type", .value = "application/json" }},
                }) catch |err| {
                    misc.error_context.new("Failed to respond with MCP response.", .{});
                    return err;
                },
            }
        }

        fn runConnection(
            self: Self,
            io: std.Io,
            allocator: std.mem.Allocator,
            stream: std.Io.net.Stream,
            context: *Context,
        ) std.Io.Cancelable!void {
            defer stream.close(io);
            var read_buffer: [read_buffer_size]u8 = undefined;
            var write_buffer: [write_buffer_size]u8 = undefined;
            var stream_reader = stream.reader(io, &read_buffer);
            var stream_writer = stream.writer(io, &write_buffer);
            var http_server = std.http.Server.init(&stream_reader.interface, &stream_writer.interface);
            while (true) {
                var request = http_server.receiveHead() catch return;
                self.handleHttpRequest(context, allocator, &request) catch |err| {
                    misc.error_context.append("Failed to handle HTTP request.", .{});
                    if (!builtin.is_test) {
                        misc.error_context.logWarning(err);
                    }
                    return;
                };
            }
        }
    };
}

const HeaderValue = misc.BoundedString(max_header_value_len);

fn respondWithoutBody(request: *std.http.Server.Request, status: std.http.Status, keep_alive: bool) !void {
    request.respond("", .{ .status = status, .keep_alive = keep_alive }) catch |err| {
        misc.error_context.new("Failed to respond with status: {}", .{@backingInt(status)});
        return err;
    };
}

fn getPath(target: []const u8) []const u8 {
    const end = std.mem.findScalar(u8, target, '?') orelse target.len;
    return target[0..end];
}

fn isAllowedOrigin(origin: []const u8, allowed_origins: []const []const u8) bool {
    if (isLocalOrigin(origin)) {
        return true;
    }
    for (allowed_origins) |allowed_origin| {
        if (std.mem.eql(u8, origin, allowed_origin)) {
            return true;
        }
    }
    return false;
}

fn isLocalOrigin(origin: []const u8) bool {
    const without_scheme = if (std.mem.startsWith(u8, origin, "http://")) block: {
        break :block origin["http://".len..];
    } else if (std.mem.startsWith(u8, origin, "https://")) block: {
        break :block origin["https://".len..];
    } else {
        return false;
    };
    const local_hosts = [_][]const u8{ "localhost", "127.0.0.1", "[::1]" };
    for (local_hosts) |host| {
        if (!std.mem.startsWith(u8, without_scheme, host)) {
            continue;
        }
        const rest = without_scheme[host.len..];
        if (rest.len == 0 or rest[0] == ':') {
            return true;
        }
    }
    return false;
}

fn decodeHeaderValue(value: []const u8) ?HeaderValue {
    const prefix = "=?base64?";
    const suffix = "?=";
    if (!std.mem.startsWith(u8, value, prefix) or !std.mem.endsWith(u8, value, suffix) or
        value.len < prefix.len + suffix.len)
    {
        return HeaderValue.fromSlice(value) catch null;
    }
    const encoded = value[prefix.len..(value.len - suffix.len)];
    const decoder = std.base64.standard.Decoder;
    const decoded_len = decoder.calcSizeForSlice(encoded) catch return null;
    if (decoded_len > max_header_value_len) {
        return null;
    }
    var decoded: [max_header_value_len]u8 = undefined;
    decoder.decode(decoded[0..decoded_len], encoded) catch return null;
    return HeaderValue.fromSlice(decoded[0..decoded_len]) catch null;
}

const testing = std.testing;

inline fn httpText(comptime text: []const u8) []const u8 {
    return comptime block: {
        var result: []const u8 = "";
        for (text) |char| {
            result = result ++ switch (char) {
                '\n' => "\r\n",
                else => &[_]u8{char},
            };
        }
        break :block result;
    };
}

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

test "should respond with JSON response when MCP request is received" {
    const Context = struct {};
    const http_server = HttpServer(Context){
        .server = .{ .info = .{ .name = "test server", .version = "1.2.3" }, .tools = &.{} },
        .options = .{},
    };
    var context = Context{};
    const head = httpText(
        \\POST /mcp HTTP/1.1
        \\mcp-protocol-version: 2026-07-28
        \\mcp-method: tools/list
        \\content-length: {}
        \\
        \\
    );
    const body =
        \\{
        \\  "jsonrpc": "2.0",
        \\  "id": 1,
        \\  "method": "tools/list",
        \\  "params": {
        \\    "_meta": {
        \\      "io.modelcontextprotocol/protocolVersion": "2026-07-28",
        \\      "io.modelcontextprotocol/clientCapabilities": {}
        \\    }
        \\  }
        \\}
    ;
    var input = std.Io.Reader.fixed(std.fmt.comptimePrint(head, .{body.len}) ++ body);
    var output = std.Io.Writer.Allocating.init(testing.allocator);
    defer output.deinit();
    var connection = std.http.Server.init(&input, &output.writer);
    var request = try connection.receiveHead();
    try http_server.handleHttpRequest(&context, testing.allocator, &request);
    const head_end = std.mem.find(u8, output.written(), "\r\n\r\n").? + "\r\n\r\n".len;
    const response_head = output.written()[0..head_end];
    const response_body = output.written()[head_end..];
    var expected_head_buffer: [128]u8 = undefined;
    const expected_head = try std.fmt.bufPrint(
        &expected_head_buffer,
        httpText(
            \\HTTP/1.1 200 OK
            \\content-length: {}
            \\content-type: application/json
            \\
            \\
        ),
        .{response_body.len},
    );
    try testing.expectEqualStrings(expected_head, response_head);
    try expectEqualJson(
        \\{
        \\  "jsonrpc": "2.0",
        \\  "id": 1,
        \\  "result": {
        \\    "resultType": "complete",
        \\    "tools": [],
        \\    "ttlMs": 0,
        \\    "cacheScope": "public"
        \\  }
        \\}
    , response_body);
}

test "should respond with accepted status without body when notification is received" {
    const Context = struct {};
    const http_server = HttpServer(Context){
        .server = .{ .info = .{ .name = "test server", .version = "1.2.3" }, .tools = &.{} },
        .options = .{},
    };
    var context = Context{};
    const head = httpText(
        \\POST /mcp HTTP/1.1
        \\content-length: {}
        \\
        \\
    );
    const body =
        \\{
        \\  "jsonrpc": "2.0",
        \\  "method": "notifications/initialized"
        \\}
    ;
    var input = std.Io.Reader.fixed(std.fmt.comptimePrint(head, .{body.len}) ++ body);
    var output = std.Io.Writer.Allocating.init(testing.allocator);
    defer output.deinit();
    var connection = std.http.Server.init(&input, &output.writer);
    var request = try connection.receiveHead();
    try http_server.handleHttpRequest(&context, testing.allocator, &request);
    try testing.expectEqualStrings(httpText(
        \\HTTP/1.1 202 Accepted
        \\content-length: 0
        \\
        \\
    ), output.written());
}

test "should respond with continue before the response when client expects continue" {
    const Context = struct {};
    const http_server = HttpServer(Context){
        .server = .{ .info = .{ .name = "test server", .version = "1.2.3" }, .tools = &.{} },
        .options = .{},
    };
    var context = Context{};
    const head = httpText(
        \\POST /mcp HTTP/1.1
        \\expect: 100-continue
        \\content-length: {}
        \\
        \\
    );
    const body =
        \\{
        \\  "jsonrpc": "2.0",
        \\  "method": "notifications/initialized"
        \\}
    ;
    var input = std.Io.Reader.fixed(std.fmt.comptimePrint(head, .{body.len}) ++ body);
    var output = std.Io.Writer.Allocating.init(testing.allocator);
    defer output.deinit();
    var connection = std.http.Server.init(&input, &output.writer);
    var request = try connection.receiveHead();
    try http_server.handleHttpRequest(&context, testing.allocator, &request);
    try testing.expectEqualStrings(
        httpText(
            \\HTTP/1.1 100 Continue
            \\
            \\HTTP/1.1 202 Accepted
            \\content-length: 0
            \\
            \\
        ),
        output.written(),
    );
}

test "should respond with method not allowed when request method is not POST" {
    const Context = struct {};
    const http_server = HttpServer(Context){
        .server = .{ .info = .{ .name = "test server", .version = "1.2.3" }, .tools = &.{} },
        .options = .{},
    };
    var context = Context{};
    var input = std.Io.Reader.fixed(httpText(
        \\GET /mcp HTTP/1.1
        \\accept: text/event-stream
        \\
        \\
    ));
    var output = std.Io.Writer.Allocating.init(testing.allocator);
    defer output.deinit();
    var connection = std.http.Server.init(&input, &output.writer);
    var request = try connection.receiveHead();
    try http_server.handleHttpRequest(&context, testing.allocator, &request);
    try testing.expectEqualStrings(
        httpText(
            \\HTTP/1.1 405 Method Not Allowed
            \\content-length: 0
            \\allow: POST
            \\
            \\
        ),
        output.written(),
    );
}

test "should respond with not found when request path is not the MCP endpoint" {
    const Context = struct {};
    const http_server = HttpServer(Context){
        .server = .{ .info = .{ .name = "test server", .version = "1.2.3" }, .tools = &.{} },
        .options = .{},
    };
    var context = Context{};
    var input = std.Io.Reader.fixed(httpText(
        \\POST /other HTTP/1.1
        \\content-length: 2
        \\
        \\{}
    ));
    var output = std.Io.Writer.Allocating.init(testing.allocator);
    defer output.deinit();
    var connection = std.http.Server.init(&input, &output.writer);
    var request = try connection.receiveHead();
    try http_server.handleHttpRequest(&context, testing.allocator, &request);
    try testing.expectEqualStrings(httpText(
        \\HTTP/1.1 404 Not Found
        \\content-length: 0
        \\
        \\
    ), output.written());
}

test "should respond with forbidden when origin is not allowed" {
    const Context = struct {};
    const http_server = HttpServer(Context){
        .server = .{ .info = .{ .name = "test server", .version = "1.2.3" }, .tools = &.{} },
        .options = .{},
    };
    var context = Context{};
    var input = std.Io.Reader.fixed(httpText(
        \\POST /mcp HTTP/1.1
        \\origin: https://example.com
        \\content-length: 2
        \\
        \\{}
    ));
    var output = std.Io.Writer.Allocating.init(testing.allocator);
    defer output.deinit();
    var connection = std.http.Server.init(&input, &output.writer);
    var request = try connection.receiveHead();
    try http_server.handleHttpRequest(&context, testing.allocator, &request);
    try testing.expectEqualStrings(httpText(
        \\HTTP/1.1 403 Forbidden
        \\content-length: 0
        \\
        \\
    ), output.written());
}

test "should respond to request from origin that is in allowed origins" {
    const Context = struct {};
    const http_server = HttpServer(Context){
        .server = .{ .info = .{ .name = "test server", .version = "1.2.3" }, .tools = &.{} },
        .options = .{ .allowed_origins = &.{"https://tools.example.com"} },
    };
    var context = Context{};
    const head = httpText(
        \\POST /mcp HTTP/1.1
        \\origin: https://tools.example.com
        \\content-length: {}
        \\
        \\
    );
    const body =
        \\{
        \\  "jsonrpc": "2.0",
        \\  "method": "notifications/initialized"
        \\}
    ;
    var input = std.Io.Reader.fixed(std.fmt.comptimePrint(head, .{body.len}) ++ body);
    var output = std.Io.Writer.Allocating.init(testing.allocator);
    defer output.deinit();
    var connection = std.http.Server.init(&input, &output.writer);
    var request = try connection.receiveHead();
    try http_server.handleHttpRequest(&context, testing.allocator, &request);
    try testing.expectEqualStrings(
        httpText(
            \\HTTP/1.1 202 Accepted
            \\content-length: 0
            \\
            \\
        ),
        output.written(),
    );
}

test "should respond with length required and close connection when content length is missing" {
    const Context = struct {};
    const http_server = HttpServer(Context){
        .server = .{ .info = .{ .name = "test server", .version = "1.2.3" }, .tools = &.{} },
        .options = .{},
    };
    var context = Context{};
    var input = std.Io.Reader.fixed(httpText(
        \\POST /mcp HTTP/1.1
        \\
        \\
    ));
    var output = std.Io.Writer.Allocating.init(testing.allocator);
    defer output.deinit();
    var connection = std.http.Server.init(&input, &output.writer);
    var request = try connection.receiveHead();
    try http_server.handleHttpRequest(&context, testing.allocator, &request);
    try testing.expectEqualStrings(
        httpText(
            \\HTTP/1.1 411 Length Required
            \\connection: close
            \\content-length: 0
            \\
            \\
        ),
        output.written(),
    );
}

test "should respond with payload too large and close connection when body is larger than maximum" {
    const Context = struct {};
    const http_server = HttpServer(Context){
        .server = .{ .info = .{ .name = "test server", .version = "1.2.3" }, .tools = &.{} },
        .options = .{ .max_body_size = 4 },
    };
    var context = Context{};
    var input = std.Io.Reader.fixed(httpText(
        \\POST /mcp HTTP/1.1
        \\content-length: 5
        \\
        \\12345
    ));
    var output = std.Io.Writer.Allocating.init(testing.allocator);
    defer output.deinit();
    var connection = std.http.Server.init(&input, &output.writer);
    var request = try connection.receiveHead();
    try http_server.handleHttpRequest(&context, testing.allocator, &request);
    try testing.expectEqualStrings(
        httpText(
            \\HTTP/1.1 413 Payload Too Large
            \\connection: close
            \\content-length: 0
            \\
            \\
        ),
        output.written(),
    );
}

test "should respond with internal server error when MCP server fails" {
    const Context = struct {};
    const http_server = HttpServer(Context){
        .server = .{ .info = .{ .name = "test server", .version = "1.2.3" }, .tools = &.{} },
        .options = .{},
    };
    var context = Context{};
    const head = httpText(
        \\POST /mcp HTTP/1.1
        \\mcp-protocol-version: 2026-07-28
        \\mcp-method: tools/list
        \\content-length: {}
        \\
        \\
    );
    const body =
        \\{
        \\  "jsonrpc": "2.0",
        \\  "id": 1,
        \\  "method": "tools/list",
        \\  "params": {
        \\    "_meta": {
        \\      "io.modelcontextprotocol/protocolVersion": "2026-07-28",
        \\      "io.modelcontextprotocol/clientCapabilities": {}
        \\    }
        \\  }
        \\}
    ;
    var input = std.Io.Reader.fixed(std.fmt.comptimePrint(head, .{body.len}) ++ body);
    var output = std.Io.Writer.Allocating.init(testing.allocator);
    defer output.deinit();
    var connection = std.http.Server.init(&input, &output.writer);
    var request = try connection.receiveHead();
    var failing_allocator = testing.FailingAllocator.init(testing.allocator, .{ .fail_index = 1 });
    try http_server.handleHttpRequest(&context, failing_allocator.allocator(), &request);
    try testing.expectEqualStrings(httpText(
        \\HTTP/1.1 500 Internal Server Error
        \\content-length: 0
        \\
        \\
    ), output.written());
}

test "isAllowedOrigin should accept local origins and origins that are in allowed origins" {
    const allowed_origins = [_][]const u8{ "https://tools.example.com", "http://192.168.1.20:8080" };
    try testing.expectEqual(true, isAllowedOrigin("http://localhost:5173", &allowed_origins));
    try testing.expectEqual(true, isAllowedOrigin("https://tools.example.com", &allowed_origins));
    try testing.expectEqual(true, isAllowedOrigin("http://192.168.1.20:8080", &allowed_origins));
    try testing.expectEqual(false, isAllowedOrigin("https://tools.example.com:8443", &allowed_origins));
    try testing.expectEqual(false, isAllowedOrigin("http://tools.example.com", &allowed_origins));
    try testing.expectEqual(false, isAllowedOrigin("https://other.example.com", &allowed_origins));
}

test "isLocalOrigin should accept only local origins" {
    try testing.expectEqual(true, isLocalOrigin("http://localhost"));
    try testing.expectEqual(true, isLocalOrigin("http://localhost:8080"));
    try testing.expectEqual(true, isLocalOrigin("https://127.0.0.1:443"));
    try testing.expectEqual(true, isLocalOrigin("http://[::1]:80"));
    try testing.expectEqual(false, isLocalOrigin("http://localhost.example.com"));
    try testing.expectEqual(false, isLocalOrigin("http://127.0.0.1.example.com"));
    try testing.expectEqual(false, isLocalOrigin("https://example.com"));
    try testing.expectEqual(false, isLocalOrigin("null"));
}

test "decodeHeaderValue should decode base64 values and keep plain values" {
    try testing.expectEqualStrings("tools/list", decodeHeaderValue("tools/list").?.asSlice());
    try testing.expectEqualStrings("tools/list", decodeHeaderValue("=?base64?dG9vbHMvbGlzdA==?=").?.asSlice());
    try testing.expectEqualStrings("ünïcödé", decodeHeaderValue("=?base64?w7xuw69jw7Zkw6k=?=").?.asSlice());
    try testing.expectEqual(null, decodeHeaderValue("=?base64?not base64!?="));
}

test "should serve requests to HTTP client until canceled" {
    const Context = struct {};
    const http_server = HttpServer(Context){
        .server = .{ .info = .{ .name = "test server", .version = "1.2.3" }, .tools = &.{} },
        .options = .{},
    };
    var context = Context{};
    const address = try std.Io.net.IpAddress.parse("127.0.0.1", 0);
    var listener = try address.listen(testing.io, .{});
    defer listener.deinit(testing.io);
    var future = try testing.io.concurrent(
        HttpServer(Context).serve,
        .{ http_server, testing.io, testing.allocator, &listener, &context },
    );
    defer _ = future.cancel(testing.io) catch {};

    var client = std.http.Client{ .allocator = testing.allocator, .io = testing.io };
    defer client.deinit();
    var url_buffer: [64]u8 = undefined;
    const url = try std.fmt.bufPrint(&url_buffer, "http://127.0.0.1:{}/mcp", .{listener.socket.address.getPort()});
    var response = std.Io.Writer.Allocating.init(testing.allocator);
    defer response.deinit();
    const result = try client.fetch(.{
        .location = .{ .url = url },
        .method = .POST,
        .payload =
        \\{
        \\  "jsonrpc": "2.0",
        \\  "id": 1,
        \\  "method": "tools/list",
        \\  "params": {
        \\    "_meta": {
        \\      "io.modelcontextprotocol/protocolVersion": "2026-07-28",
        \\      "io.modelcontextprotocol/clientCapabilities": {}
        \\    }
        \\  }
        \\}
        ,
        .extra_headers = &.{
            .{ .name = "mcp-protocol-version", .value = "2026-07-28" },
            .{ .name = "mcp-method", .value = "tools/list" },
        },
        .response_writer = &response.writer,
    });
    try testing.expectEqual(.ok, result.status);
    try expectEqualJson(
        \\{
        \\  "jsonrpc": "2.0",
        \\  "id": 1,
        \\  "result": {
        \\    "resultType": "complete",
        \\    "tools": [],
        \\    "ttlMs": 0,
        \\    "cacheScope": "public"
        \\  }
        \\}
    , response.written());

    // The client keeps the connection open, so this also cancels an idle connection.
    try testing.expectError(error.Canceled, future.cancel(testing.io));
}
