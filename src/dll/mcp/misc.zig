const std = @import("std");
const builtin = @import("builtin");
const sdk = @import("../../sdk/root.zig");
const core = @import("../core/root.zig");
const game = @import("../game/root.zig");

pub const GameContext = struct {
    io: std.Io,
    allocator: std.mem.Allocator,
    core: *core.Core,
    catalog: *const game.Catalog,
    is_in_online_match: bool,
};

pub const GameQueue = sdk.misc.CallQueue(GameContext, 16);

pub const Context = struct {
    io: std.Io,
    allocator: std.mem.Allocator,
    queue: *GameQueue,
    used_bytes: *const std.atomic.Value(usize),
};

pub const TestingContext = struct {
    core: core.Core,
    catalog: game.Catalog,
    queue: GameQueue,
    used_bytes: std.atomic.Value(usize),
    is_in_online_match: bool,

    const Self = @This();

    pub fn init(catalog: game.Catalog) Self {
        if (!builtin.is_test) {
            @compileError("TestingContext is only allowed to be used in tests.");
        }
        return .{
            .core = .init(std.testing.allocator),
            .catalog = catalog,
            .queue = .empty,
            .used_bytes = .init(0),
            .is_in_online_match = false,
        };
    }

    pub fn deinit(self: *Self) void {
        self.core.deinit(null);
    }

    pub fn getGameContext(self: *Self) GameContext {
        return .{
            .io = std.testing.io,
            .allocator = std.testing.allocator,
            .core = &self.core,
            .catalog = &self.catalog,
            .is_in_online_match = self.is_in_online_match,
        };
    }

    pub fn getContext(self: *Self) Context {
        return .{
            .io = std.testing.io,
            .allocator = std.testing.allocator,
            .queue = &self.queue,
            .used_bytes = &self.used_bytes,
        };
    }

    pub fn runOnServerThread(
        self: *Self,
        comptime function: anytype,
        arguments: *const FunctionArguments(Context, function),
        tick_context: anytype,
        tick: ?*const fn (context: @TypeOf(tick_context), testing_context: *Self) anyerror!void,
    ) !ServerThreadResult(FunctionOutput(function)) {
        const Arguments = FunctionArguments(Context, function);
        const Result = ServerThreadResult(FunctionOutput(function));
        const Run = struct {
            fn call(context: *Context, run_arguments: *const Arguments, is_done: *std.atomic.Value(bool)) Result {
                defer is_done.store(true, .release);
                defer sdk.misc.error_context.clear();
                sdk.misc.error_context.clear();
                const result = function(context, run_arguments);
                return .{ .result = result, .error_context = sdk.misc.error_context.save() };
            }
        };
        var context = self.getContext();
        var game_context = self.getGameContext();
        var is_done = std.atomic.Value(bool).init(false);
        var future = try std.testing.io.concurrent(Run.call, .{ &context, arguments, &is_done });
        while (!is_done.load(.acquire)) {
            self.queue.process(std.testing.io, &game_context);
            if (tick) |tickFunction| {
                tickFunction(tick_context, self) catch |err| {
                    _ = future.cancel(std.testing.io);
                    return err;
                };
            }
            std.Thread.yield() catch {};
        }
        return future.await(std.testing.io);
    }
};

pub fn ServerThreadResult(comptime Output: type) type {
    return struct {
        result: anyerror!Output,
        error_context: @TypeOf(sdk.misc.error_context),
    };
}

pub fn onMainThread(comptime function: anytype) fn (
    context: *Context,
    arguments: *const FunctionArguments(GameContext, function),
) anyerror!FunctionOutput(function) {
    const Arguments = FunctionArguments(GameContext, function);
    const Output = FunctionOutput(function);
    return struct {
        const Result = union(enum) {
            output: Output,
            failure: Failure,
        };
        const Failure = struct {
            err: anyerror,
            error_context: @TypeOf(sdk.misc.error_context),
        };

        fn callOnMainThread(context: *GameContext, arguments: *const Arguments) Result {
            const saved = sdk.misc.error_context.save();
            defer sdk.misc.error_context.restore(&saved);
            sdk.misc.error_context.clear();
            const output = function(context, arguments) catch |err| {
                return .{ .failure = .{ .err = err, .error_context = sdk.misc.error_context.save() } };
            };
            return .{ .output = output };
        }

        fn call(context: *Context, arguments: *const Arguments) anyerror!Output {
            const result = context.queue.call(context.io, callOnMainThread, arguments) catch |err| {
                sdk.misc.error_context.append("Failed to call the function on Irony's main thread.", .{});
                return err;
            };
            switch (result) {
                .output => |output| return output,
                .failure => |*failure| {
                    sdk.misc.error_context.restore(&failure.error_context);
                    return failure.err;
                },
            }
        }
    }.call;
}

pub fn waitForOperation(
    context: *Context,
    operation_id: core.OperationId,
    comptime part: enum { controller, save_states, tool_assisted_input, practice_setup },
    comptime getOutput: anytype,
) !FunctionOutput(getOutput) {
    const Output = FunctionOutput(getOutput);
    const Check = struct {
        const Arguments = struct {
            operation_id: core.OperationId,
        };

        fn call(game_context: *GameContext, arguments: *const Arguments) anyerror!?Output {
            switch (@field(game_context.core, @tagName(part)).getOperationStatus(arguments.operation_id)) {
                .in_progress => return null,
                .succeeded => return getOutput(game_context, &.{}) catch |err| {
                    sdk.misc.error_context.append("Failed to get the output of the completed operation.", .{});
                    return err;
                },
                .failed => |failure| {
                    sdk.misc.error_context.restore(&failure.error_context);
                    return failure.err;
                },
                .expired => {
                    sdk.misc.error_context.new("The outcome of the operation is no longer available.", .{});
                    return error.OperationExpired;
                },
            }
        }
    };
    while (true) {
        const output = onMainThread(Check.call)(context, &.{ .operation_id = operation_id }) catch |err| {
            sdk.misc.error_context.append("Failed to complete the operation.", .{});
            return err;
        };
        if (output) |completed_output| {
            return completed_output;
        }
    }
}

fn FunctionArguments(comptime FunctionContext: type, comptime function: anytype) type {
    const param_types = @typeInfo(@TypeOf(function)).@"fn".param_types;
    if (param_types.len != 2 or param_types[0] != *FunctionContext) {
        @compileError("Expected a function with parameters (*" ++ @typeName(FunctionContext) ++ ", *const Arguments).");
    }
    return @typeInfo(param_types[1].?).pointer.child;
}

fn FunctionOutput(comptime function: anytype) type {
    const Return = @typeInfo(@TypeOf(function)).@"fn".return_type.?;
    return switch (@typeInfo(Return)) {
        .error_union => |error_union| error_union.payload,
        else => Return,
    };
}

const testing = std.testing;

test "onMainThread should return output of function called on the thread that processes the queue" {
    const Value = struct { value: u8 };
    const Functions = struct {
        fn increment(_: *GameContext, arguments: *const Value) anyerror!Value {
            return .{ .value = arguments.value + 1 };
        }
    };
    var testing_context = TestingContext.init(.{});
    defer testing_context.deinit();
    const run = try testing_context.runOnServerThread(onMainThread(Functions.increment), &.{ .value = 2 }, {}, null);
    try testing.expectEqual(Value{ .value = 3 }, try run.result);
}

test "onMainThread should return error and error context of function called on the thread that processes the queue" {
    const Empty = struct {};
    const Functions = struct {
        fn fail(_: *GameContext, _: *const Empty) anyerror!Empty {
            var number: i32 = 123;
            _ = &number;
            sdk.misc.error_context.new("Failed on purpose with: {}", .{number});
            return error.Failed;
        }
    };
    var testing_context = TestingContext.init(.{});
    defer testing_context.deinit();
    const run = try testing_context.runOnServerThread(onMainThread(Functions.fail), &.{}, {}, null);
    try testing.expectError(error.Failed, run.result);
    const message = try testing.allocator.print("{f}", .{run.error_context});
    defer testing.allocator.free(message);
    try testing.expectEqualStrings("1) Failed on purpose with: 123\n", message);
}

test "onMainThread should keep error context of the thread that processes the queue unchanged" {
    const Empty = struct {};
    const Functions = struct {
        fn fail(_: *GameContext, _: *const Empty) anyerror!Empty {
            sdk.misc.error_context.new("Failed on purpose.", .{});
            return error.Failed;
        }
    };
    var testing_context = TestingContext.init(.{});
    defer testing_context.deinit();
    sdk.misc.error_context.new("Unrelated error.", .{});
    defer sdk.misc.error_context.clear();
    const run = try testing_context.runOnServerThread(onMainThread(Functions.fail), &.{}, {}, null);
    try testing.expectError(error.Failed, run.result);
    const message = try testing.allocator.print("{f}", .{sdk.misc.error_context});
    defer testing.allocator.free(message);
    try testing.expectEqualStrings("1) Unrelated error.\n", message);
}

test "onMainThread should return queue error when the queue is closed" {
    const Empty = struct {};
    const Functions = struct {
        fn succeed(_: *GameContext, _: *const Empty) anyerror!Empty {
            return .{};
        }
    };
    var testing_context = TestingContext.init(.{});
    defer testing_context.deinit();
    testing_context.queue.close(testing.io);
    var context = testing_context.getContext();
    defer sdk.misc.error_context.clear();
    try testing.expectError(error.QueueClosed, onMainThread(Functions.succeed)(&context, &.{}));
    const message = try testing.allocator.print("{f}", .{sdk.misc.error_context});
    defer testing.allocator.free(message);
    try testing.expectEqualStrings(
        \\1) Failed to call the function on Irony's main thread.
        \\2) Failed to wait for the call to complete.
        \\3) The call queue is closed.
        \\
    , message);
}

test "runOnServerThread should cancel the function and return the error when tick fails" {
    const Empty = struct {};
    const Functions = struct {
        fn wait(_: *GameContext, _: *const Empty) anyerror!?Empty {
            return null;
        }
        fn waitForever(context: *Context, _: *const Empty) anyerror!Empty {
            while (true) {
                if (try onMainThread(wait)(context, &.{})) |output| {
                    return output;
                }
            }
        }
        fn failTick(_: void, _: *TestingContext) !void {
            return error.TickFailed;
        }
    };
    var testing_context = TestingContext.init(.{});
    defer testing_context.deinit();
    try testing.expectError(
        error.TickFailed,
        testing_context.runOnServerThread(Functions.waitForever, &.{}, {}, Functions.failTick),
    );
}

test "waitForOperation should fail when the outcome of the operation is no longer available" {
    const Empty = struct {};
    const Functions = struct {
        fn getNothing(_: *GameContext, _: *const Empty) anyerror!Empty {
            return .{};
        }
        fn wait(context: *Context, _: *const Empty) anyerror!Empty {
            return waitForOperation(context, 100, .save_states, getNothing);
        }
    };
    var testing_context = TestingContext.init(.{});
    defer testing_context.deinit();

    const run = try testing_context.runOnServerThread(Functions.wait, &.{}, {}, null);
    try testing.expectError(error.OperationExpired, run.result);
    const message = try testing.allocator.print("{f}", .{run.error_context});
    defer testing.allocator.free(message);
    try testing.expectEqualStrings(
        \\1) Failed to complete the operation.
        \\2) The outcome of the operation is no longer available.
        \\
    , message);
}
