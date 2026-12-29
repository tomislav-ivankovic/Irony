const std = @import("std");
const sdk = @import("../../sdk/root.zig");
const dll = @import("../../dll.zig");
const mcp = @import("root.zig");

pub const get_logs = sdk.mcp.Tool(mcp.Context).from(GetLogsArguments, LogsOutput, .{
    .metadata = .{
        .name = "get_logs",
        .title = "Get Logs",
        .description =
        \\Returns the latest entries of Irony's log, oldest first, at most limit entries at the level or more severe.
        \\Levels from most to least severe are err, warn, info and debug. The log is meant for people,
        \\so use it to find out why something happened, not as data. Irony only keeps the latest entries.
        ,
        .annotations = .query,
    },
    .function = getLogsFrom(dll.buffer_logger),
    .deinit = deinitLogsOutput,
});

pub const get_memory_usage = sdk.mcp.Tool(mcp.Context).from(sdk.mcp.NoArguments, MemoryUsage, .{
    .metadata = .{
        .name = "get_memory_usage",
        .title = "Get Memory Usage",
        .description =
        \\Returns the number of bytes that Irony has allocated, not counting the memory of the game.
        ,
        .annotations = .query,
    },
    .function = getMemoryUsage,
});

const GetLogsArguments = struct {
    level: std.log.Level = .info,
    limit: usize = 50,
};

const LogsOutput = struct {
    entries: []const LogEntry,

    const LogEntry = struct {
        time: []const u8,
        level: std.log.Level,
        scope: ?[]const u8,
        message: []const u8,
    };
};

const MemoryUsage = struct {
    used_bytes: usize,
};

fn getLogsFrom(comptime Logger: type) fn (context: *mcp.Context, arguments: *const GetLogsArguments) anyerror!LogsOutput {
    return struct {
        fn call(context: *mcp.Context, arguments: *const GetLogsArguments) anyerror!LogsOutput {
            var entries: std.ArrayList(LogsOutput.LogEntry) = .empty;
            errdefer {
                for (entries.items) |*entry| {
                    freeLogEntry(context.allocator, entry);
                }
                entries.deinit(context.allocator);
            }
            const logged_entries = Logger.lockAndGetEntries() catch |err| {
                sdk.misc.error_context.append("Failed to access the log.", .{});
                return err;
            };
            defer Logger.unlock();
            // Copies the entries while the log is locked, because the log reuses its memory for new entries.
            var index = logged_entries.len;
            while (index > 0 and entries.items.len < arguments.limit) {
                index -= 1;
                const logged = logged_entries.get(index) catch unreachable;
                if (@backingInt(logged.level) > @backingInt(arguments.level)) {
                    continue;
                }
                const entry = copyLogEntry(context.allocator, logged) catch |err| {
                    sdk.misc.error_context.new("Failed to copy a log entry.", .{});
                    return err;
                };
                entries.append(context.allocator, entry) catch |err| {
                    var unused_entry = entry;
                    freeLogEntry(context.allocator, &unused_entry);
                    sdk.misc.error_context.new("Failed to collect a log entry.", .{});
                    return err;
                };
            }
            std.mem.reverse(LogsOutput.LogEntry, entries.items);
            const owned_entries = entries.toOwnedSlice(context.allocator) catch |err| {
                sdk.misc.error_context.new("Failed to allocate the log entries.", .{});
                return err;
            };
            return .{ .entries = owned_entries };
        }
    }.call;
}

fn copyLogEntry(allocator: std.mem.Allocator, logged: *const sdk.log.LogEntry) !LogsOutput.LogEntry {
    const time = try allocator.dupe(u8, logged.timestamp_str);
    errdefer allocator.free(time);
    const scope = if (logged.scope) |scope| try allocator.dupe(u8, scope) else null;
    errdefer if (scope) |value| allocator.free(value);
    const message = try allocator.dupe(u8, logged.message);
    return .{ .time = time, .level = logged.level, .scope = scope, .message = message };
}

fn freeLogEntry(allocator: std.mem.Allocator, entry: *const LogsOutput.LogEntry) void {
    allocator.free(entry.time);
    if (entry.scope) |scope| allocator.free(scope);
    allocator.free(entry.message);
}

fn deinitLogsOutput(context: *mcp.Context, output: *LogsOutput) void {
    for (output.entries) |*entry| {
        freeLogEntry(context.allocator, entry);
    }
    context.allocator.free(output.entries);
}

fn getMemoryUsage(context: *mcp.Context, _: *const sdk.mcp.NoArguments) anyerror!MemoryUsage {
    return .{ .used_bytes = context.used_bytes.load(.monotonic) };
}

const testing = std.testing;

test "getLogs should return the latest entries at the level or more severe, oldest first" {
    var io = testing.io;
    var vtable = io.vtable.*;
    vtable.now = struct {
        fn call(_: ?*anyopaque, _: std.Io.Clock) std.Io.Timestamp {
            return .fromNanoseconds(1577934245123456789);
        }
    }.call;
    io.vtable = &vtable;
    const logger = sdk.log.BufferLogger(.{
        .level = .debug,
        .time_zone = .utc,
        .buffer_size = 4096,
        .max_entries = 64,
    });
    logger.setIo(io);
    logger.logFn(.info, std.log.default_log_scope, "Message: 1", .{});
    logger.logFn(.debug, std.log.default_log_scope, "Message: 2", .{});
    logger.logFn(.warn, std.log.default_log_scope, "Message: 3", .{});
    logger.logFn(.err, .mcp, "Message: 4", .{});
    var testing_context = mcp.TestingContext.init(.{});
    defer testing_context.deinit();
    var context = testing_context.getContext();

    var output = try getLogsFrom(logger)(&context, &.{ .level = .info, .limit = 2 });
    defer deinitLogsOutput(&context, &output);
    try testing.expectEqual(2, output.entries.len);
    try testing.expectEqualStrings("2020-01-02T03:04:05.123456789", output.entries[0].time);
    try testing.expectEqual(.warn, output.entries[0].level);
    try testing.expectEqual(null, output.entries[0].scope);
    try testing.expectEqualStrings("Message: 3", output.entries[0].message);
    try testing.expectEqual(.err, output.entries[1].level);
    try testing.expectEqualStrings("mcp", output.entries[1].scope.?);
    try testing.expectEqualStrings("Message: 4", output.entries[1].message);

    var all_output = try getLogsFrom(logger)(&context, &.{ .level = .debug, .limit = 4 });
    defer deinitLogsOutput(&context, &all_output);
    try testing.expectEqual(4, all_output.entries.len);
    try testing.expectEqualStrings("Message: 1", all_output.entries[0].message);
}

test "getMemoryUsage should return the used bytes" {
    var testing_context = mcp.TestingContext.init(.{});
    defer testing_context.deinit();
    testing_context.used_bytes.store(1234, .monotonic);
    var context = testing_context.getContext();

    try testing.expectEqual(MemoryUsage{ .used_bytes = 1234 }, try getMemoryUsage(&context, &.{}));
}
