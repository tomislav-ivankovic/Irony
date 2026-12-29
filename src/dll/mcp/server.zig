const std = @import("std");
const build_info = @import("build_info");
const sdk = @import("../../sdk/root.zig");
const core = @import("../core/root.zig");
const game = @import("../game/root.zig");
const model = @import("../model/root.zig");
const mcp = @import("root.zig");

const tools = [_]sdk.mcp.Tool(mcp.Context){
    mcp.list_characters,
    mcp.list_stages,
    mcp.get_frame,
    mcp.get_frames,
    mcp.get_recording_state,
    mcp.start_recording,
    mcp.play_recording,
    mcp.pause_recording,
    mcp.go_live,
    mcp.go_to_frame,
    mcp.set_playback_speed,
    mcp.clear_recording,
    mcp.list_recordings,
    mcp.save_recording,
    mcp.load_recording,
    mcp.delete_recording,
    mcp.get_simulation_state,
    mcp.set_simulation_mode,
    mcp.advance_simulation,
    mcp.get_save_states,
    mcp.take_snapshot,
    mcp.restore_save_state,
    mcp.clear_save_state,
    mcp.get_tai_state,
    mcp.set_tai_settings,
    mcp.get_tai_sequence,
    mcp.edit_tai_sequence,
    mcp.undo_tai_edit,
    mcp.redo_tai_edit,
    mcp.select_tai_rows,
    mcp.clear_tai_sequence,
    mcp.import_tai_from_recording,
    mcp.play_tai,
    mcp.stop_tai,
    mcp.setup_practice,
    mcp.get_camera_state,
    mcp.set_camera_mode,
    mcp.place_free_look_camera,
    mcp.get_logs,
    mcp.get_memory_usage,
};

const HttpServer = sdk.mcp.HttpServer(mcp.Context);
const ServeFuture = std.Io.Future(@typeInfo(@TypeOf(HttpServer.serve)).@"fn".return_type.?);
const max_allowed_origins = model.McpServerSettings.AllowedOrigins.max_len;
const path = "/mcp";

pub const Server = struct {
    allocator: std.mem.Allocator,
    used_bytes: *const std.atomic.Value(usize),
    applied_settings: ?model.McpServerSettings = null,
    queue: mcp.GameQueue = .empty,
    running: ?Running = null,

    const Self = @This();
    const Running = struct {
        settings: model.McpServerSettings,
        allowed_origins: [max_allowed_origins][]const u8,
        listener: std.Io.net.Server,
        context: mcp.Context,
        future: ServeFuture,
    };

    pub fn init(allocator: std.mem.Allocator, used_bytes: *const std.atomic.Value(usize)) Self {
        return .{ .allocator = allocator, .used_bytes = used_bytes };
    }

    pub fn deinit(self: *Self, io: std.Io) void {
        self.queue.close(io);
        if (self.running != null) {
            std.log.debug("Stopping MCP server...", .{});
            self.stop(io);
            std.log.info("MCP server stopped.", .{});
        }
        self.applied_settings = null;
    }

    pub fn processCalls(
        self: *Self,
        io: std.Io,
        core_instance: *core.Core,
        catalog: *const game.Catalog,
        is_in_online_match: bool,
    ) void {
        var game_context = mcp.GameContext{
            .io = io,
            .allocator = self.allocator,
            .core = core_instance,
            .catalog = catalog,
            .is_in_online_match = is_in_online_match,
        };
        self.queue.process(io, &game_context);
    }

    pub fn update(self: *Self, io: std.Io, settings: *const model.McpServerSettings) void {
        if (self.applied_settings) |*applied_settings| {
            if (std.meta.eql(applied_settings.*, settings.*)) {
                return;
            }
        }
        self.applied_settings = settings.*;
        const was_running = self.running != null;
        if (!settings.enabled) {
            if (was_running) {
                std.log.debug("Stopping MCP server...", .{});
                self.stop(io);
                std.log.info("MCP server stopped.", .{});
                sdk.ui.toasts.send(.success, null, "MCP server stopped.", .{});
            }
            return;
        }
        if (was_running) {
            std.log.debug("Restarting MCP server...", .{});
            self.stop(io);
        } else {
            std.log.debug("Starting MCP server...", .{});
        }
        self.start(io, settings) catch |err| {
            if (was_running) {
                sdk.misc.error_context.append("Failed to restart MCP server.", .{});
            } else {
                sdk.misc.error_context.append("Failed to start MCP server.", .{});
            }
            sdk.misc.error_context.logError(err);
            return;
        };
        const running = &self.running.?;
        const action = if (was_running) "restarted" else "started";
        const address = running.listener.socket.address;
        std.log.info("MCP server {s} on: http://{f}{s}", .{ action, address, path });
        sdk.ui.toasts.send(.success, null, "MCP server {s} on: http://{f}{s}", .{ action, address, path });
    }

    fn start(self: *Self, io: std.Io, settings: *const model.McpServerSettings) !void {
        const address = std.Io.net.IpAddress.parse(settings.address.asSlice(), settings.port) catch |err| {
            sdk.misc.error_context.new("Failed to parse IP address: {s}", .{settings.address.asSlice()});
            return err;
        };
        const listener = address.listen(io, .{}) catch |err| {
            sdk.misc.error_context.new("Failed to listen on: {f}", .{address});
            return err;
        };
        self.running = .{
            .settings = settings.*,
            .allowed_origins = undefined,
            .listener = listener,
            .context = .{
                .io = io,
                .allocator = self.allocator,
                .queue = &self.queue,
                .used_bytes = self.used_bytes,
            },
            .future = undefined,
        };
        const running = &self.running.?;
        errdefer {
            running.listener.deinit(io);
            self.running = null;
        }
        for (running.settings.allowed_origins.asSlice(), 0..) |*origin, index| {
            running.allowed_origins[index] = origin.asSlice();
        }
        const http_server = HttpServer{
            .server = .{
                .info = .{ .name = build_info.display_name, .version = build_info.version },
                .tools = &tools,
            },
            .options = .{
                .path = path,
                .allowed_origins = running.allowed_origins[0..running.settings.allowed_origins.len],
            },
        };
        running.future = io.concurrent(
            HttpServer.serve,
            .{ http_server, io, self.allocator, &running.listener, &running.context },
        ) catch |err| {
            sdk.misc.error_context.new("Failed to start serving task.", .{});
            return err;
        };
    }

    fn stop(self: *Self, io: std.Io) void {
        const running = if (self.running) |*running| running else return;
        running.future.cancel(io) catch |err| switch (err) {
            error.Canceled => {},
            else => {
                sdk.misc.error_context.append("MCP server stopped because serving failed.", .{});
                sdk.misc.error_context.logError(err);
            },
        };
        running.listener.deinit(io);
        self.running = null;
    }
};

const testing = std.testing;

test "update should start serving on MCP path when enabled" {
    var probe = try (try std.Io.net.IpAddress.parse("127.0.0.1", 0)).listen(testing.io, .{});
    const port = probe.socket.address.getPort();
    probe.deinit(testing.io);

    const used_bytes = std.atomic.Value(usize).init(0);
    var server = Server.init(testing.allocator, &used_bytes);
    defer server.deinit(testing.io);
    server.update(testing.io, &.{ .enabled = true, .port = port });

    var client = std.http.Client{ .allocator = testing.allocator, .io = testing.io };
    defer client.deinit();
    var url_buffer: [64]u8 = undefined;
    const mcp_url = try std.fmt.bufPrint(&url_buffer, "http://127.0.0.1:{}/mcp", .{port});
    const mcp_result = try client.fetch(.{ .location = .{ .url = mcp_url }, .method = .GET });
    try testing.expectEqual(.method_not_allowed, mcp_result.status);
    const other_url = try std.fmt.bufPrint(&url_buffer, "http://127.0.0.1:{}/other", .{port});
    const other_result = try client.fetch(.{ .location = .{ .url = other_url }, .method = .GET });
    try testing.expectEqual(.not_found, other_result.status);
}

test "update should not start server when disabled" {
    var probe = try (try std.Io.net.IpAddress.parse("127.0.0.1", 0)).listen(testing.io, .{});
    const address = probe.socket.address;
    probe.deinit(testing.io);

    const used_bytes = std.atomic.Value(usize).init(0);
    var server = Server.init(testing.allocator, &used_bytes);
    defer server.deinit(testing.io);
    server.update(testing.io, &.{ .enabled = false, .port = address.getPort() });

    const timeout = std.Io.Timeout{ .duration = .{ .raw = .fromMilliseconds(100), .clock = .awake } };
    if (address.connect(testing.io, .{ .mode = .stream, .timeout = timeout })) |unexpected_stream| {
        unexpected_stream.close(testing.io);
        return error.TestUnexpectedResult;
    } else |err| switch (err) {
        // Windows retries refused connections for seconds, so it times out instead.
        error.ConnectionRefused, error.Timeout => {},
        else => return err,
    }
}

test "update should stop server when it gets disabled" {
    var probe = try (try std.Io.net.IpAddress.parse("127.0.0.1", 0)).listen(testing.io, .{});
    const address = probe.socket.address;
    probe.deinit(testing.io);

    const used_bytes = std.atomic.Value(usize).init(0);
    var server = Server.init(testing.allocator, &used_bytes);
    defer server.deinit(testing.io);
    server.update(testing.io, &.{ .enabled = true, .port = address.getPort() });
    const stream = try address.connect(testing.io, .{ .mode = .stream });
    stream.close(testing.io);
    server.update(testing.io, &.{ .enabled = false, .port = address.getPort() });

    const timeout = std.Io.Timeout{ .duration = .{ .raw = .fromMilliseconds(100), .clock = .awake } };
    if (address.connect(testing.io, .{ .mode = .stream, .timeout = timeout })) |unexpected_stream| {
        unexpected_stream.close(testing.io);
        return error.TestUnexpectedResult;
    } else |err| switch (err) {
        // Windows retries refused connections for seconds, so it times out instead.
        error.ConnectionRefused, error.Timeout => {},
        else => return err,
    }
}

test "update should keep the same server running when settings do not change" {
    var probe = try (try std.Io.net.IpAddress.parse("127.0.0.1", 0)).listen(testing.io, .{});
    const address = probe.socket.address;
    probe.deinit(testing.io);

    const used_bytes = std.atomic.Value(usize).init(0);
    var server = Server.init(testing.allocator, &used_bytes);
    defer server.deinit(testing.io);
    server.update(testing.io, &.{ .enabled = true, .port = address.getPort() });
    const stream = try address.connect(testing.io, .{ .mode = .stream });
    defer stream.close(testing.io);
    server.update(testing.io, &.{ .enabled = true, .port = address.getPort() });

    var write_buffer: [128]u8 = undefined;
    var stream_writer = stream.writer(testing.io, &write_buffer);
    try stream_writer.interface.writeAll("GET /mcp HTTP/1.1\r\nhost: 127.0.0.1\r\n\r\n");
    try stream_writer.interface.flush();
    var read_buffer: [256]u8 = undefined;
    var stream_reader = stream.reader(testing.io, &read_buffer);
    const status_line = try stream_reader.interface.takeDelimiterExclusive('\r');
    try testing.expectEqualStrings("HTTP/1.1 405 Method Not Allowed", status_line);
}

test "update should restart server with new settings when settings change" {
    var old_probe = try (try std.Io.net.IpAddress.parse("127.0.0.1", 0)).listen(testing.io, .{});
    const old_address = old_probe.socket.address;
    var new_probe = try (try std.Io.net.IpAddress.parse("127.0.0.1", 0)).listen(testing.io, .{});
    const new_address = new_probe.socket.address;
    old_probe.deinit(testing.io);
    new_probe.deinit(testing.io);

    const used_bytes = std.atomic.Value(usize).init(0);
    var server = Server.init(testing.allocator, &used_bytes);
    defer server.deinit(testing.io);
    server.update(testing.io, &.{ .enabled = true, .port = old_address.getPort() });
    server.update(testing.io, &.{ .enabled = true, .port = new_address.getPort() });

    const stream = try new_address.connect(testing.io, .{ .mode = .stream });
    stream.close(testing.io);
    const timeout = std.Io.Timeout{ .duration = .{ .raw = .fromMilliseconds(100), .clock = .awake } };
    if (old_address.connect(testing.io, .{ .mode = .stream, .timeout = timeout })) |unexpected_stream| {
        unexpected_stream.close(testing.io);
        return error.TestUnexpectedResult;
    } else |err| switch (err) {
        // Windows retries refused connections for seconds, so it times out instead.
        error.ConnectionRefused, error.Timeout => {},
        else => return err,
    }
}
