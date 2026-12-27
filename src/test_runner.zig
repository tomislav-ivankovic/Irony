const std = @import("std");
const builtin = @import("builtin");
const hooks = @import("irony_tests").test_runner_hooks;

pub const TestingIo = @import("win_io");

comptime {
    if (@TypeOf(std.testing.io_instance) != TestingIo) {
        @compileError("std.testing.io is not backed by TestingIo. Is the build using the patched Zig lib directory?");
    }
}

const runner_io = TestingIo.global_single_threaded.ioWithFeatures(.{ .fs = true, .fs_modify = true });
const passed_marker_name = "tests_passed.txt";
pub const std_options_debug_io = runner_io;
pub const std_options: std.Options = .{
    .logFn = log,
    .http_disable_tls = true,
};

var log_err_count: usize = 0;
var is_line_open = false;

pub fn main(init: std.process.Init.Minimal) void {
    var arena_instance: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena_instance.deinit();
    const arena = arena_instance.allocator();

    var always_run = false;
    const args = init.args.toSlice(arena) catch @panic("Out of memory.");
    for (args[1..]) |arg| {
        if (std.mem.eql(u8, arg, "--always-run")) {
            always_run = true;
        } else {
            std.debug.print("Unknown argument: {s}\n", .{arg});
            std.process.exit(1);
        }
    }

    var exe_dir_buffer: [std.Io.Dir.max_path_bytes]u8 = undefined;
    const exe_dir_maybe = openExeDir(&exe_dir_buffer);
    defer if (exe_dir_maybe) |dir| dir.close(runner_io);
    if (!always_run) if (exe_dir_maybe) |exe_dir| {
        var marker_buffer: [256]u8 = undefined;
        if (exe_dir.readFile(runner_io, passed_marker_name, &marker_buffer)) |summary| {
            std.debug.print("{s} (Cached. Use -Dalways_run_tests to run anyway.)\n", .{std.mem.trimEnd(u8, summary, "\n")});
            return;
        } else |err| switch (err) {
            error.FileNotFound => {},
            else => std.debug.print("Failed to read the tests passed marker: {t}\n", .{err}),
        }
    };

    const tests = builtin.test_functions;
    var passed: usize = 0;
    var skipped: usize = 0;
    var failures: std.ArrayList(Failure) = .empty;

    for (tests, 1..) |test_fn, number| {
        std.debug.print("[{}/{}] {s} ... ", .{ number, tests.len, test_fn.name });
        is_line_open = true;

        std.testing.environ = init.environ;
        std.testing.log_level = .warn;
        std.testing.allocator_instance = .init(std.heap.page_allocator, .{
            .canary = 0xc3a701ba,
            .check_write_after_free = true,
        });
        std.testing.io_instance = .init(std.testing.allocator, .{
            .argv0 = .init(init.args),
            .environ = init.environ,
        });
        log_err_count = 0;
        hooks.beforeTest();

        const start = std.Io.Timestamp.now(runner_io, .awake);
        const result = test_fn.func();
        const duration = start.durationTo(.now(runner_io, .awake));

        std.testing.io_instance.deinit();
        const leaks = std.testing.allocator_instance.deinit();

        if (!is_line_open) {
            std.debug.print("[{}/{}] {s} ", .{ number, tests.len, test_fn.name });
        }
        is_line_open = false;

        var failure: Failure = .{ .name = test_fn.name, .reason = undefined };
        if (result) |_| {
            if (leaks > 0) {
                failure.reason = .{ .leaked = .{ .leaks = leaks } };
            } else if (log_err_count > 0) {
                failure.reason = .{ .logged_errors = .{ .count = log_err_count } };
            } else {
                passed += 1;
                std.debug.print("OK ({} ms)\n", .{duration.toMilliseconds()});
                continue;
            }
        } else |err| switch (err) {
            error.SkipZigTest => {
                skipped += 1;
                std.debug.print("SKIP\n", .{});
                continue;
            },
            else => {
                failure.reason = .{ .failed = .{ .err = err, .leaks = leaks } };
                if (@errorReturnTrace()) |trace| {
                    failure.trace = .fromStackTrace(trace);
                }
                failure.error_context = hooks.formatErrorContext(arena);
            },
        }
        std.debug.print("{f}\n", .{failure.reason});
        failure.printDetails();
        failures.append(arena, failure) catch @panic("Out of memory.");
    }

    const ui_leaks_name = "UI testing context memory leaks";
    std.debug.print(ui_leaks_name ++ " ... ", .{});
    is_line_open = true;
    const ui_leaks = hooks.afterAllTests();
    if (!is_line_open) {
        std.debug.print(ui_leaks_name ++ " ", .{});
    }
    is_line_open = false;
    if (ui_leaks > 0) {
        const failure: Failure = .{ .name = ui_leaks_name, .reason = .{ .leaked = .{ .leaks = ui_leaks } } };
        failures.append(arena, failure) catch @panic("Out of memory.");
        std.debug.print("{f}\n", .{failure.reason});
    } else {
        std.debug.print("OK\n", .{});
    }

    var summary_buffer: [256]u8 = undefined;
    const summary = std.fmt.bufPrint(
        &summary_buffer,
        "{} passed, {} skipped, {} failed.\n",
        .{ passed, skipped, failures.items.len },
    ) catch unreachable;
    std.debug.print("{s}", .{summary});
    if (exe_dir_maybe) |exe_dir| {
        if (failures.items.len == 0) {
            writePassedMarker(exe_dir, summary) catch |err| {
                std.debug.print("Failed to write the tests passed marker: {t}\n", .{err});
            };
        } else {
            exe_dir.deleteFile(runner_io, passed_marker_name) catch |err| switch (err) {
                error.FileNotFound => {},
                else => std.debug.print("Failed to delete the tests passed marker: {t}\n", .{err}),
            };
        }
    }
    if (failures.items.len > 0) {
        std.debug.print("Failed tests:\n", .{});
        for (failures.items) |*failure| {
            std.debug.print("\n{s} {f}\n", .{ failure.name, failure.reason });
            failure.printDetails();
        }
        std.process.exit(1);
    }
}

fn openExeDir(buffer: []u8) ?std.Io.Dir {
    const len = std.process.executableDirPath(runner_io, buffer) catch |err| {
        std.debug.print("Failed to get the test executable directory: {t}\n", .{err});
        return null;
    };
    return std.Io.Dir.cwd().openDir(runner_io, buffer[0..len], .{}) catch |err| {
        std.debug.print("Failed to open the test executable directory: {t}\n", .{err});
        return null;
    };
}

fn writePassedMarker(exe_dir: std.Io.Dir, summary: []const u8) !void {
    var file = try exe_dir.createFileAtomic(runner_io, passed_marker_name, .{ .replace = true });
    defer file.deinit(runner_io);
    try file.file.writeStreamingAll(runner_io, summary);
    try file.replace(runner_io);
}

const Failure = struct {
    name: []const u8,
    reason: Reason,
    trace: ?Trace = null,
    error_context: ?[]const u8 = null,

    const Self = @This();
    const Reason = union(enum) {
        failed: struct { err: anyerror, leaks: usize },
        leaked: struct { leaks: usize },
        logged_errors: struct { count: usize },

        pub fn format(self: Reason, writer: *std.Io.Writer) std.Io.Writer.Error!void {
            switch (self) {
                .failed => |f| if (f.leaks > 0) {
                    try writer.print("FAIL: {t} (also leaked {} allocations)", .{ f.err, f.leaks });
                } else {
                    try writer.print("FAIL: {t}", .{f.err});
                },
                .leaked => |l| try writer.print("LEAK: {} allocations", .{l.leaks}),
                .logged_errors => |l| try writer.print("FAIL: logged {} errors", .{l.count}),
            }
        }
    };

    fn printDetails(self: *const Self) void {
        if (self.trace) |*trace| {
            trace.dump();
        }
        if (self.error_context) |error_context| {
            std.debug.print("Error context:\n{s}", .{error_context});
        }
    }
};

const Trace = struct {
    index: usize,
    addresses: [32]usize,
    len: usize,

    const Self = @This();

    fn fromStackTrace(trace: *const std.builtin.StackTrace) Self {
        var self: Self = .{ .index = trace.index, .addresses = undefined, .len = 0 };
        self.len = @min(trace.index, trace.instruction_addresses.len, self.addresses.len);
        @memcpy(self.addresses[0..self.len], trace.instruction_addresses[0..self.len]);
        return self;
    }

    fn dump(self: *const Self) void {
        var addresses = self.addresses;
        const trace: std.builtin.StackTrace = .{ .index = self.index, .instruction_addresses = addresses[0..self.len] };
        std.debug.dumpErrorReturnTrace(&trace);
    }
};

pub fn log(
    comptime level: std.log.Level,
    comptime scope: @EnumLiteral(),
    comptime format: []const u8,
    args: anytype,
) void {
    if (@backingInt(level) <= @backingInt(std.log.Level.err)) {
        log_err_count +|= 1;
    }
    if (@backingInt(level) <= @backingInt(std.testing.log_level)) {
        if (is_line_open) {
            std.debug.print("\n", .{});
            is_line_open = false;
        }
        std.debug.print("[" ++ @tagName(scope) ++ "] (" ++ @tagName(level) ++ "): " ++ format ++ "\n", args);
    }
}
