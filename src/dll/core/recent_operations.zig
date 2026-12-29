const std = @import("std");
const sdk = @import("../../sdk/root.zig");

pub const OperationId = u64;

pub const OperationStatus = union(enum) {
    in_progress,
    succeeded,
    failed: *const OperationFailure,
    expired,
};

pub const OperationFailure = struct {
    err: anyerror,
    error_context: @TypeOf(sdk.misc.error_context),
};

pub const OperationOutcome = union(enum) {
    succeeded,
    failed: OperationFailure,
};

pub fn RecentOperations(comptime capacity: usize) type {
    return struct {
        operations: sdk.misc.CircularBuffer(capacity, Operation) = .{},
        next_id: OperationId = 0,

        const Self = @This();
        const Operation = struct {
            id: OperationId,
            outcome: ?OperationOutcome,
        };

        pub fn start(self: *Self) OperationId {
            const id = self.next_id;
            self.next_id += 1;
            _ = self.operations.addToBack(.{ .id = id, .outcome = null });
            return id;
        }

        pub fn finish(self: *Self, id: OperationId, outcome: OperationOutcome) void {
            for (0..self.operations.len) |index| {
                const operation = self.operations.get(index) catch unreachable;
                if (operation.id == id) {
                    operation.outcome = outcome;
                    return;
                }
            }
        }

        pub fn getStatus(self: *const Self, id: OperationId) OperationStatus {
            for (0..self.operations.len) |index| {
                const operation = self.operations.get(index) catch unreachable;
                if (operation.id != id) {
                    continue;
                }
                const outcome = if (operation.outcome) |*outcome| outcome else return .in_progress;
                return switch (outcome.*) {
                    .succeeded => .succeeded,
                    .failed => |*failure| .{ .failed = failure },
                };
            }
            return .expired;
        }
    };
}

const testing = std.testing;

test "getStatus should return in progress until the operation finishes and then its outcome" {
    var operations = RecentOperations(4){};
    const id = operations.start();
    try testing.expectEqual(.in_progress, operations.getStatus(id));
    operations.finish(id, .succeeded);
    try testing.expectEqual(.succeeded, operations.getStatus(id));
}

test "getStatus should return the error and error context of a failed operation" {
    var operations = RecentOperations(4){};
    const id = operations.start();
    var error_context = @TypeOf(sdk.misc.error_context){};
    error_context.new("Failed on purpose.", .{});
    operations.finish(id, .{ .failed = .{ .err = error.Failed, .error_context = error_context } });
    const failure = switch (operations.getStatus(id)) {
        .failed => |failure| failure,
        else => return error.TestUnexpectedResult,
    };
    try testing.expectEqual(error.Failed, failure.err);
    const message = try testing.allocator.print("{f}", .{failure.error_context});
    defer testing.allocator.free(message);
    try testing.expectEqualStrings("1) Failed on purpose.\n", message);
}

test "start should return a different id for every operation" {
    var operations = RecentOperations(4){};
    const first_id = operations.start();
    const second_id = operations.start();
    try testing.expect(first_id != second_id);
    operations.finish(first_id, .succeeded);
    try testing.expectEqual(.succeeded, operations.getStatus(first_id));
    try testing.expectEqual(.in_progress, operations.getStatus(second_id));
}

test "getStatus should return expired for operations older than the capacity" {
    var operations = RecentOperations(2){};
    const ids = [_]OperationId{ operations.start(), operations.start(), operations.start() };
    try testing.expectEqual(.expired, operations.getStatus(ids[0]));
    try testing.expectEqual(.in_progress, operations.getStatus(ids[1]));
    try testing.expectEqual(.in_progress, operations.getStatus(ids[2]));
}

test "finish should ignore operations that expired" {
    var operations = RecentOperations(1){};
    const old_id = operations.start();
    const new_id = operations.start();
    operations.finish(old_id, .succeeded);
    try testing.expectEqual(.expired, operations.getStatus(old_id));
    try testing.expectEqual(.in_progress, operations.getStatus(new_id));
}
