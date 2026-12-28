const std = @import("std");
const misc = @import("root.zig");

pub fn CallCompletion(comptime Result: type) type {
    return struct {
        id: u64,

        pub const CompletionResult = Result;
    };
}

pub fn CallQueue(comptime Context: type, comptime capacity: usize) type {
    return struct {
        mutex: std.Io.Mutex,
        condition: std.Io.Condition,
        calls: misc.BoundedArray(capacity, *Call, undefined, false),
        next_id: u64,
        is_closed: bool,

        const Self = @This();

        pub const empty = Self{
            .mutex = .init,
            .condition = .init,
            .calls = .empty,
            .next_id = 0,
            .is_closed = false,
        };

        const Call = struct {
            id: u64,
            state: State,
            run: *const fn (call: *Call, context: *Context) Progress,
            result: *anyopaque,
        };

        const State = enum { pending, running, in_progress, completed, closed };

        const Progress = enum { completed, in_progress };

        pub fn call(
            self: *Self,
            io: std.Io,
            comptime function: anytype,
            arguments: *const FunctionArguments(function, 2),
        ) CallResult(FunctionReturn(function)) {
            const Typed = struct {
                call: Call,
                arguments: *const FunctionArguments(function, 2),
                result: FunctionReturn(function),

                fn run(type_erased_call: *Call, context: *Context) Progress {
                    const typed: *@This() = @fieldParentPtr("call", type_erased_call);
                    typed.result = function(context, typed.arguments);
                    return .completed;
                }
            };
            var typed: Typed = .{ .call = undefined, .arguments = arguments, .result = undefined };
            typed.call = .{ .id = undefined, .state = .pending, .run = Typed.run, .result = &typed.result };
            self.wait(io, &typed.call) catch |err| {
                misc.error_context.append("Failed to wait for the call to complete.", .{});
                return err;
            };
            return typed.result;
        }

        pub fn callLongRunning(
            self: *Self,
            io: std.Io,
            comptime function: anytype,
            arguments: *const FunctionArguments(function, 3),
        ) CallResult(LongRunningResult(function)) {
            const Result = LongRunningResult(function);
            const Typed = struct {
                call: Call,
                arguments: *const FunctionArguments(function, 3),
                result: Result,

                fn run(type_erased_call: *Call, context: *Context) Progress {
                    const typed: *@This() = @fieldParentPtr("call", type_erased_call);
                    const completion = CallCompletion(Result){ .id = type_erased_call.id };
                    if (function(context, typed.arguments, completion)) |result| {
                        typed.result = result;
                        return .completed;
                    }
                    return .in_progress;
                }
            };
            var typed: Typed = .{ .call = undefined, .arguments = arguments, .result = undefined };
            typed.call = .{ .id = undefined, .state = .pending, .run = Typed.run, .result = &typed.result };
            self.wait(io, &typed.call) catch |err| {
                misc.error_context.append("Failed to wait for the call to complete.", .{});
                return err;
            };
            return typed.result;
        }

        pub fn process(self: *Self, io: std.Io, context: *Context) void {
            var started: misc.BoundedArray(capacity, *Call, undefined, false) = .empty;
            {
                self.mutex.lockUncancelable(io);
                defer self.mutex.unlock(io);
                for (self.calls.asSlice()) |pending_call| {
                    if (pending_call.state != .pending) {
                        continue;
                    }
                    pending_call.state = .running;
                    started.append(pending_call) catch unreachable;
                }
            }
            for (started.asSlice()) |started_call| {
                const progress = started_call.run(started_call, context);
                self.mutex.lockUncancelable(io);
                defer self.mutex.unlock(io);
                if (started_call.state == .running) {
                    started_call.state = switch (progress) {
                        .completed => .completed,
                        .in_progress => .in_progress,
                    };
                }
                if (started_call.state == .completed) {
                    self.removeCall(started_call);
                }
                self.condition.broadcast(io);
            }
        }

        pub fn complete(
            self: *Self,
            io: std.Io,
            completion: anytype,
            result: @TypeOf(completion).CompletionResult,
        ) void {
            self.mutex.lockUncancelable(io);
            defer self.mutex.unlock(io);
            const completed_call = self.findCall(completion.id) orelse return;
            const typed_result: *@TypeOf(completion).CompletionResult = @ptrCast(@alignCast(completed_call.result));
            typed_result.* = result;
            switch (completed_call.state) {
                .running => completed_call.state = .completed,
                .in_progress => {
                    completed_call.state = .completed;
                    self.removeCall(completed_call);
                    self.condition.broadcast(io);
                },
                .pending, .completed, .closed => unreachable,
            }
        }

        pub fn isWaiting(self: *Self, io: std.Io, completion: anytype) bool {
            self.mutex.lockUncancelable(io);
            defer self.mutex.unlock(io);
            return self.findCall(completion.id) != null;
        }

        pub fn close(self: *Self, io: std.Io) void {
            self.mutex.lockUncancelable(io);
            defer self.mutex.unlock(io);
            self.is_closed = true;
            for (self.calls.asSlice()) |closed_call| {
                closed_call.state = .closed;
            }
            self.calls = .empty;
            self.condition.broadcast(io);
        }

        fn wait(self: *Self, io: std.Io, waiting_call: *Call) (error{ QueueClosed, QueueFull } || std.Io.Cancelable)!void {
            self.mutex.lock(io) catch |err| {
                misc.error_context.new("Failed to lock the call queue.", .{});
                return err;
            };
            defer self.mutex.unlock(io);
            if (self.is_closed) {
                misc.error_context.new("The call queue is closed.", .{});
                return error.QueueClosed;
            }
            waiting_call.id = self.next_id;
            self.calls.append(waiting_call) catch {
                misc.error_context.new("The call queue is full.", .{});
                return error.QueueFull;
            };
            self.next_id += 1;
            while (true) {
                switch (waiting_call.state) {
                    .pending, .running, .in_progress => {},
                    .completed => return,
                    .closed => {
                        misc.error_context.new("The call queue was closed before the call was completed.", .{});
                        return error.QueueClosed;
                    },
                }
                self.condition.wait(io, &self.mutex) catch |err| switch (err) {
                    error.Canceled => {
                        while (waiting_call.state == .running) {
                            self.condition.waitUncancelable(io, &self.mutex);
                        }
                        switch (waiting_call.state) {
                            // The result can own memory, so it goes to the caller. The cancelation stays pending.
                            .completed => {
                                io.recancel();
                                return;
                            },
                            .pending, .in_progress => self.removeCall(waiting_call),
                            .running => unreachable,
                            .closed => {},
                        }
                        misc.error_context.new("The call was canceled before it was completed.", .{});
                        return error.Canceled;
                    },
                };
            }
        }

        fn findCall(self: *Self, id: u64) ?*Call {
            for (self.calls.asSlice()) |candidate| {
                if (candidate.id == id) {
                    return candidate;
                }
            }
            return null;
        }

        fn removeCall(self: *Self, removed_call: *Call) void {
            const calls = self.calls.asSlice();
            const index = for (calls, 0..) |candidate, index| {
                if (candidate == removed_call) {
                    break index;
                }
            } else unreachable;
            for (index..(calls.len - 1)) |shifted_index| {
                calls[shifted_index] = calls[shifted_index + 1];
            }
            self.calls.len -= 1;
        }

        fn FunctionArguments(comptime function: anytype, comptime param_count: usize) type {
            const param_types = @typeInfo(@TypeOf(function)).@"fn".param_types;
            if (param_types.len != param_count or param_types[0] != *Context) {
                @compileError(switch (param_count) {
                    2 => "Expected a function with parameters (*" ++ @typeName(Context) ++ ", *const Arguments).",
                    else => "Expected a function with parameters (*" ++ @typeName(Context) ++
                        ", *const Arguments, CallCompletion(Result)).",
                });
            }
            return @typeInfo(param_types[1].?).pointer.child;
        }

        fn FunctionReturn(comptime function: anytype) type {
            return @typeInfo(@TypeOf(function)).@"fn".return_type.?;
        }

        fn LongRunningResult(comptime function: anytype) type {
            const Return = FunctionReturn(function);
            const Result = @typeInfo(Return).optional.child;
            if (@typeInfo(@TypeOf(function)).@"fn".param_types[2] != CallCompletion(Result)) {
                @compileError("Expected a long running function that returns ?Result and takes CallCompletion(Result).");
            }
            return Result;
        }

        fn CallResult(comptime Result: type) type {
            const Error = error{ QueueClosed, QueueFull } || std.Io.Cancelable;
            return switch (@typeInfo(Result)) {
                .error_union => |error_union| (Error || error_union.error_set)!error_union.payload,
                else => Error!Result,
            };
        }
    };
}

const testing = std.testing;
const WinIo = @import("win_io");

test "call should return result of function processed on the context thread" {
    const Context = struct { value: u32 };
    const Arguments = struct { addend: u32 };
    const Queue = CallQueue(Context, 4);
    const Functions = struct {
        fn add(context: *Context, arguments: *const Arguments) !u32 {
            return context.value + arguments.addend;
        }
        fn callAdd(queue: *Queue, is_done: *std.atomic.Value(bool)) !u32 {
            defer is_done.store(true, .release);
            return queue.call(testing.io, add, &.{ .addend = 2 });
        }
    };
    const context_io = WinIo.global_single_threaded.io();
    var queue = Queue.empty;
    var context = Context{ .value = 3 };
    var is_done = std.atomic.Value(bool).init(false);
    var future = try testing.io.concurrent(Functions.callAdd, .{ &queue, &is_done });
    while (!is_done.load(.acquire)) {
        queue.process(context_io, &context);
        std.Thread.yield() catch {};
    }
    try testing.expectEqual(5, try future.await(testing.io));
}

test "call should return error of function processed on the context thread" {
    const Context = struct {};
    const Arguments = struct {};
    const Queue = CallQueue(Context, 4);
    const Functions = struct {
        fn fail(_: *Context, _: *const Arguments) !u32 {
            return error.Failed;
        }
        fn callFail(queue: *Queue, is_done: *std.atomic.Value(bool)) !u32 {
            defer is_done.store(true, .release);
            return queue.call(testing.io, fail, &.{});
        }
    };
    const context_io = WinIo.global_single_threaded.io();
    var queue = Queue.empty;
    var context = Context{};
    var is_done = std.atomic.Value(bool).init(false);
    var future = try testing.io.concurrent(Functions.callFail, .{ &queue, &is_done });
    while (!is_done.load(.acquire)) {
        queue.process(context_io, &context);
        std.Thread.yield() catch {};
    }
    try testing.expectError(error.Failed, future.await(testing.io));
}

test "call should error when queue is full" {
    const Context = struct { calls: u32 };
    const Arguments = struct {};
    const Queue = CallQueue(Context, 1);
    const Functions = struct {
        fn count(context: *Context, _: *const Arguments) !void {
            context.calls += 1;
        }
        fn callCount(queue: *Queue, is_done: *std.atomic.Value(bool)) !void {
            defer is_done.store(true, .release);
            return queue.call(testing.io, count, &.{});
        }
    };
    const context_io = WinIo.global_single_threaded.io();
    var queue = Queue.empty;
    var context = Context{ .calls = 0 };
    var is_done = std.atomic.Value(bool).init(false);
    var future = try testing.io.concurrent(Functions.callCount, .{ &queue, &is_done });
    while (true) {
        queue.mutex.lockUncancelable(context_io);
        const len = queue.calls.len;
        queue.mutex.unlock(context_io);
        if (len == 1) break;
        std.Thread.yield() catch {};
    }
    try testing.expectError(error.QueueFull, queue.call(testing.io, Functions.count, &.{}));
    while (!is_done.load(.acquire)) {
        queue.process(context_io, &context);
        std.Thread.yield() catch {};
    }
    try future.await(testing.io);
    try testing.expectEqual(1, context.calls);
}

test "call should return canceled without running function when canceled before it is processed" {
    const Context = struct { calls: u32 };
    const Arguments = struct {};
    const Queue = CallQueue(Context, 4);
    const Functions = struct {
        fn count(context: *Context, _: *const Arguments) !void {
            context.calls += 1;
        }
        fn callCount(queue: *Queue) !void {
            return queue.call(testing.io, count, &.{});
        }
    };
    const context_io = WinIo.global_single_threaded.io();
    var queue = Queue.empty;
    var context = Context{ .calls = 0 };
    var future = try testing.io.concurrent(Functions.callCount, .{&queue});
    while (true) {
        queue.mutex.lockUncancelable(context_io);
        const len = queue.calls.len;
        queue.mutex.unlock(context_io);
        if (len == 1) break;
        std.Thread.yield() catch {};
    }
    try testing.expectError(error.Canceled, future.cancel(testing.io));
    queue.process(context_io, &context);
    try testing.expectEqual(0, context.calls);
}

test "call should error with queue closed when queue is closed before the call is processed" {
    const Context = struct { calls: u32 };
    const Arguments = struct {};
    const Queue = CallQueue(Context, 4);
    const Functions = struct {
        fn count(context: *Context, _: *const Arguments) !void {
            context.calls += 1;
        }
        fn callCount(queue: *Queue) !void {
            return queue.call(testing.io, count, &.{});
        }
    };
    const context_io = WinIo.global_single_threaded.io();
    var queue = Queue.empty;
    var context = Context{ .calls = 0 };
    var future = try testing.io.concurrent(Functions.callCount, .{&queue});
    while (true) {
        queue.mutex.lockUncancelable(context_io);
        const len = queue.calls.len;
        queue.mutex.unlock(context_io);
        if (len == 1) break;
        std.Thread.yield() catch {};
    }
    queue.close(context_io);
    try testing.expectError(error.QueueClosed, future.await(testing.io));
    queue.process(context_io, &context);
    try testing.expectEqual(0, context.calls);
}

test "call should error with queue closed when queue is closed before the call" {
    const Context = struct {};
    const Arguments = struct {};
    const Queue = CallQueue(Context, 4);
    const Functions = struct {
        fn nothing(_: *Context, _: *const Arguments) !void {}
    };
    var queue = Queue.empty;
    queue.close(WinIo.global_single_threaded.io());
    try testing.expectError(error.QueueClosed, queue.call(testing.io, Functions.nothing, &.{}));
}

test "callLongRunning should return result that is completed in a later process" {
    const Context = struct { completion: ?CallCompletion(anyerror!u32) };
    const Arguments = struct { value: u32 };
    const Queue = CallQueue(Context, 4);
    const Functions = struct {
        fn start(context: *Context, _: *const Arguments, completion: CallCompletion(anyerror!u32)) ?(anyerror!u32) {
            context.completion = completion;
            return null;
        }
        fn callStart(queue: *Queue) !u32 {
            return queue.callLongRunning(testing.io, start, &.{ .value = 7 });
        }
    };
    const context_io = WinIo.global_single_threaded.io();
    var queue = Queue.empty;
    var context = Context{ .completion = null };
    var future = try testing.io.concurrent(Functions.callStart, .{&queue});
    while (context.completion == null) {
        queue.process(context_io, &context);
        std.Thread.yield() catch {};
    }
    queue.process(context_io, &context);
    try testing.expectEqual(true, queue.isWaiting(context_io, context.completion.?));
    queue.complete(context_io, context.completion.?, 7);
    try testing.expectEqual(7, try future.await(testing.io));
    try testing.expectEqual(false, queue.isWaiting(context_io, context.completion.?));
}

test "callLongRunning should return result that is completed by the function before it returns" {
    const Types = struct {
        const Context = struct { queue: *Queue, io: std.Io };
        const Queue = CallQueue(Context, 4);
    };
    const Context = Types.Context;
    const Arguments = struct { value: u32 };
    const Queue = Types.Queue;
    const Functions = struct {
        fn start(context: *Context, arguments: *const Arguments, completion: CallCompletion(u32)) ?u32 {
            context.queue.complete(context.io, completion, arguments.value);
            return null;
        }
        fn callStart(queue: *Queue, is_done: *std.atomic.Value(bool)) !u32 {
            defer is_done.store(true, .release);
            return queue.callLongRunning(testing.io, start, &.{ .value = 7 });
        }
    };
    const context_io = WinIo.global_single_threaded.io();
    var queue = Queue.empty;
    var context = Context{ .queue = &queue, .io = context_io };
    var is_done = std.atomic.Value(bool).init(false);
    var future = try testing.io.concurrent(Functions.callStart, .{ &queue, &is_done });
    while (!is_done.load(.acquire)) {
        queue.process(context_io, &context);
        std.Thread.yield() catch {};
    }
    try testing.expectEqual(7, try future.await(testing.io));
}

test "callLongRunning should return result that the function returns immediately" {
    const Context = struct {};
    const Arguments = struct { value: u32 };
    const Queue = CallQueue(Context, 4);
    const Functions = struct {
        fn start(_: *Context, arguments: *const Arguments, _: CallCompletion(u32)) ?u32 {
            return arguments.value;
        }
        fn callStart(queue: *Queue, is_done: *std.atomic.Value(bool)) !u32 {
            defer is_done.store(true, .release);
            return queue.callLongRunning(testing.io, start, &.{ .value = 7 });
        }
    };
    const context_io = WinIo.global_single_threaded.io();
    var queue = Queue.empty;
    var context = Context{};
    var is_done = std.atomic.Value(bool).init(false);
    var future = try testing.io.concurrent(Functions.callStart, .{ &queue, &is_done });
    while (!is_done.load(.acquire)) {
        queue.process(context_io, &context);
        std.Thread.yield() catch {};
    }
    try testing.expectEqual(7, try future.await(testing.io));
}

test "callLongRunning should return canceled immediately and stop waiting when canceled while in progress" {
    const Context = struct { completion: ?CallCompletion(u32) };
    const Arguments = struct {};
    const Queue = CallQueue(Context, 4);
    const Functions = struct {
        fn start(context: *Context, _: *const Arguments, completion: CallCompletion(u32)) ?u32 {
            context.completion = completion;
            return null;
        }
        fn callStart(queue: *Queue) !u32 {
            return queue.callLongRunning(testing.io, start, &.{});
        }
    };
    const context_io = WinIo.global_single_threaded.io();
    var queue = Queue.empty;
    var context = Context{ .completion = null };
    var future = try testing.io.concurrent(Functions.callStart, .{&queue});
    while (context.completion == null) {
        queue.process(context_io, &context);
        std.Thread.yield() catch {};
    }
    try testing.expectError(error.Canceled, future.cancel(testing.io));
    try testing.expectEqual(false, queue.isWaiting(context_io, context.completion.?));
    queue.complete(context_io, context.completion.?, 7);
}

test "callLongRunning should error with queue closed when queue is closed while in progress" {
    const Context = struct { completion: ?CallCompletion(u32) };
    const Arguments = struct {};
    const Queue = CallQueue(Context, 4);
    const Functions = struct {
        fn start(context: *Context, _: *const Arguments, completion: CallCompletion(u32)) ?u32 {
            context.completion = completion;
            return null;
        }
        fn callStart(queue: *Queue) !u32 {
            return queue.callLongRunning(testing.io, start, &.{});
        }
    };
    const context_io = WinIo.global_single_threaded.io();
    var queue = Queue.empty;
    var context = Context{ .completion = null };
    var future = try testing.io.concurrent(Functions.callStart, .{&queue});
    while (context.completion == null) {
        queue.process(context_io, &context);
        std.Thread.yield() catch {};
    }
    queue.close(context_io);
    try testing.expectError(error.QueueClosed, future.await(testing.io));
    try testing.expectEqual(false, queue.isWaiting(context_io, context.completion.?));
    queue.complete(context_io, context.completion.?, 7);
}

test "call should return result and keep cancelation pending when canceled while the function runs" {
    const Context = struct {
        allocator: std.mem.Allocator,
        is_running: std.atomic.Value(bool) = .init(false),
    };
    const Arguments = struct {};
    const Queue = CallQueue(Context, 4);
    const Outcome = struct {
        call_error: ?anyerror = null,
        result: ?[]const u8 = null,
        next_cancelation_point_error: ?anyerror = null,
    };
    const Functions = struct {
        fn allocate(context: *Context, _: *const Arguments) ![]u8 {
            context.is_running.store(true, .release);
            // Gives the cancelation time to reach the waiting caller while this function still runs.
            WinIo.global_single_threaded.io().sleep(.fromMilliseconds(200), .awake) catch {};
            return context.allocator.dupe(u8, "result");
        }
        fn callAllocate(queue: *Queue, outcome: *Outcome) !void {
            const result = queue.call(testing.io, allocate, &.{}) catch |err| {
                outcome.call_error = err;
                return;
            };
            outcome.result = result;
            testing.io.sleep(.fromSeconds(10), .awake) catch |err| {
                outcome.next_cancelation_point_error = err;
            };
        }
        fn cancelWhenRunning(
            future: *std.Io.Future(@typeInfo(@TypeOf(callAllocate)).@"fn".return_type.?),
            context: *Context,
            is_done: *std.atomic.Value(bool),
        ) !void {
            defer is_done.store(true, .release);
            while (!context.is_running.load(.acquire)) {
                std.Thread.yield() catch {};
            }
            try future.cancel(testing.io);
        }
    };
    const context_io = WinIo.global_single_threaded.io();
    var queue = Queue.empty;
    var context = Context{ .allocator = testing.allocator };
    var outcome = Outcome{};
    var future = try testing.io.concurrent(Functions.callAllocate, .{ &queue, &outcome });
    var is_done = std.atomic.Value(bool).init(false);
    var canceler = try testing.io.concurrent(Functions.cancelWhenRunning, .{ &future, &context, &is_done });
    while (!is_done.load(.acquire)) {
        queue.process(context_io, &context);
        std.Thread.yield() catch {};
    }
    try canceler.await(testing.io);
    defer if (outcome.result) |result| testing.allocator.free(result);
    try testing.expectEqual(@as(?anyerror, null), outcome.call_error);
    try testing.expectEqualStrings("result", outcome.result orelse return error.TestUnexpectedResult);
    try testing.expectEqual(@as(?anyerror, error.Canceled), outcome.next_cancelation_point_error);
}
