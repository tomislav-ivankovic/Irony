const std = @import("std");
const sdk = @import("../../sdk/root.zig");
const core = @import("../core/root.zig");
const game = @import("../game/root.zig");
const mcp = @import("root.zig");

pub const get_save_states = sdk.mcp.Tool(mcp.Context).from(NoArguments, SaveStates, .{
    .metadata = .{
        .name = "get_save_states",
        .title = "Get Save States",
        .description =
        \\Returns the save states: whether they are allowed, the request waiting for the next game frame
        \\and what each of the slots slot_1 to slot_10 contains. A slot is empty or contains a snapshot of the game.
        \\Save states are allowed in practice, replay playback and offline matches.
        ,
        .annotations = .query,
    },
    .function = mcp.onMainThread(getSaveStates),
});

pub const take_snapshot = sdk.mcp.Tool(mcp.Context).from(SlotArguments, SaveStates, .{
    .metadata = .{
        .name = "take_snapshot",
        .title = "Take Snapshot",
        .description =
        \\Takes a snapshot of the game into the slot, replacing what the slot contained.
        \\Waits until the snapshot is taken on the next game frame.
        \\Fails when save states are not allowed. Returns the save states after taking the snapshot.
        ,
        .annotations = .{
            .read_only = false,
            .destructive = true,
            .idempotent = false,
            .open_world = false,
        },
    },
    .function = takeSnapshot,
});

pub const restore_save_state = sdk.mcp.Tool(mcp.Context).from(SlotArguments, SaveStates, .{
    .metadata = .{
        .name = "restore_save_state",
        .title = "Restore Save State",
        .description =
        \\Restores the game to the snapshot inside the slot. Waits until it is restored on the next game frame.
        \\Fails when the slot is empty or save states are not allowed.
        \\Returns the save states after restoring.
        ,
        .annotations = .{
            .read_only = false,
            .destructive = true,
            .idempotent = true,
            .open_world = false,
        },
    },
    .function = restoreSaveState,
});

pub const clear_save_state = sdk.mcp.Tool(mcp.Context).from(SlotArguments, SaveStates, .{
    .metadata = .{
        .name = "clear_save_state",
        .title = "Clear Save State",
        .description =
        \\Empties the slot and cancels the request waiting for the next game frame when it is for the same slot.
        \\Returns the save states after the change.
        ,
        .annotations = .{
            .read_only = false,
            .destructive = true,
            .idempotent = true,
            .open_world = false,
        },
    },
    .function = mcp.onMainThread(clearSaveState),
});

const NoArguments = struct {};

const SlotArguments = struct {
    slot: core.SaveStateSlot,
};

const OperationArguments = struct {
    operation_id: core.OperationId,
};

const SaveStates = struct {
    is_allowed: bool,
    pending_request: ?PendingRequest,
    slots: std.EnumArray(core.SaveStateSlot, Slot),

    const Self = @This();
    const PendingRequest = struct {
        slot: core.SaveStateSlot,
        action: Action,
    };
    const Action = enum {
        take_snapshot,
        restore,
    };
    const Slot = enum {
        empty,
        snapshot,
    };

    fn fromSaveStates(save_states: *const core.SaveStates(.{})) Self {
        var slots = std.EnumArray(core.SaveStateSlot, Slot).initUndefined();
        for (std.enums.values(core.SaveStateSlot)) |slot| {
            const state = save_states.states.get(slot) orelse {
                slots.set(slot, .empty);
                continue;
            };
            slots.set(slot, switch (state) {
                .snapshot => .snapshot,
            });
        }
        return .{
            .is_allowed = save_states.is_allowed,
            .pending_request = if (save_states.getPendingRequest()) |request| .{
                .slot = request.slot,
                .action = switch (request.action) {
                    .take_snapshot => .take_snapshot,
                    .restore => .restore,
                },
            } else null,
            .slots = slots,
        };
    }
};

fn getSaveStates(context: *mcp.GameContext, _: *const NoArguments) anyerror!SaveStates {
    return .fromSaveStates(&context.core.save_states);
}

fn takeSnapshot(context: *mcp.Context, arguments: *const SlotArguments) anyerror!SaveStates {
    const operation_id = mcp.onMainThread(startTakingSnapshot)(context, arguments) catch |err| {
        sdk.misc.error_context.append("Failed to take a snapshot.", .{});
        return err;
    };
    return waitForOperation(context, operation_id) catch |err| {
        sdk.misc.error_context.append("Failed to take a snapshot.", .{});
        return err;
    };
}

fn startTakingSnapshot(context: *mcp.GameContext, arguments: *const SlotArguments) anyerror!core.OperationId {
    const save_states = &context.core.save_states;
    expectAllowed(save_states) catch |err| {
        sdk.misc.error_context.append("Failed to request taking a snapshot into {t}.", .{arguments.slot});
        return err;
    };
    return save_states.request(.{ .slot = arguments.slot, .action = .take_snapshot });
}

fn restoreSaveState(context: *mcp.Context, arguments: *const SlotArguments) anyerror!SaveStates {
    const operation_id = mcp.onMainThread(startRestoring)(context, arguments) catch |err| {
        sdk.misc.error_context.append("Failed to restore the save state.", .{});
        return err;
    };
    return waitForOperation(context, operation_id) catch |err| {
        sdk.misc.error_context.append("Failed to restore the save state.", .{});
        return err;
    };
}

fn startRestoring(context: *mcp.GameContext, arguments: *const SlotArguments) anyerror!core.OperationId {
    const save_states = &context.core.save_states;
    expectAllowed(save_states) catch |err| {
        sdk.misc.error_context.append("Failed to request restoring {t}.", .{arguments.slot});
        return err;
    };
    return save_states.request(.{ .slot = arguments.slot, .action = .restore });
}

fn clearSaveState(context: *mcp.GameContext, arguments: *const SlotArguments) anyerror!SaveStates {
    const save_states = &context.core.save_states;
    save_states.clearSlot(arguments.slot);
    return .fromSaveStates(save_states);
}

fn waitForOperation(context: *mcp.Context, operation_id: core.OperationId) !SaveStates {
    while (true) {
        const save_states = mcp.onMainThread(checkOperation)(context, &.{ .operation_id = operation_id }) catch |err| {
            sdk.misc.error_context.append("Failed to complete the operation.", .{});
            return err;
        };
        if (save_states) |completed_save_states| {
            return completed_save_states;
        }
    }
}

fn checkOperation(context: *mcp.GameContext, arguments: *const OperationArguments) anyerror!?SaveStates {
    const save_states = &context.core.save_states;
    switch (save_states.getOperationStatus(arguments.operation_id)) {
        .in_progress => return null,
        .succeeded => return .fromSaveStates(save_states),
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

fn expectAllowed(save_states: *const core.SaveStates(.{})) !void {
    if (!save_states.is_allowed) {
        sdk.misc.error_context.new(
            "Save states are only allowed in practice mode, offline matches and replay playback.",
            .{},
        );
        return error.SaveStatesNotAllowed;
    }
}

const testing = std.testing;

test "getSaveStates should return whether save states are allowed, the pending request and the slots" {
    var testing_context = mcp.TestingContext.init(.{});
    defer testing_context.deinit();
    const save_states = &testing_context.core.save_states;
    save_states.update(null, .practice, false);
    save_states.states.set(.slot_2, .{ .snapshot = .{ .id = 0, .frame_pipeline = .{}, .previous_frame_pipeline = .{} } });
    _ = save_states.request(.{ .slot = .slot_5, .action = .restore });
    var context = testing_context.getGameContext();

    const output = try getSaveStates(&context, &.{});

    try testing.expectEqual(true, output.is_allowed);
    try testing.expectEqual(
        SaveStates.PendingRequest{ .slot = .slot_5, .action = .restore },
        output.pending_request,
    );
    try testing.expectEqual(.empty, output.slots.get(.slot_1));
    try testing.expectEqual(.snapshot, output.slots.get(.slot_2));
    try testing.expectEqual(.empty, output.slots.get(.slot_10));
}

test "startTakingSnapshot should request taking a snapshot into the slot" {
    var testing_context = mcp.TestingContext.init(.{});
    defer testing_context.deinit();
    testing_context.core.save_states.update(null, .practice, false);
    var context = testing_context.getGameContext();

    try testing.expectEqual(0, try startTakingSnapshot(&context, &.{ .slot = .slot_3 }));
    try testing.expectEqual(
        core.SaveStateRequest{ .slot = .slot_3, .action = .take_snapshot },
        testing_context.core.save_states.getPendingRequest(),
    );
}

test "startRestoring should request restoring the slot" {
    var testing_context = mcp.TestingContext.init(.{});
    defer testing_context.deinit();
    testing_context.core.save_states.update(null, .practice, false);
    var context = testing_context.getGameContext();

    try testing.expectEqual(0, try startRestoring(&context, &.{ .slot = .slot_7 }));
    try testing.expectEqual(
        core.SaveStateRequest{ .slot = .slot_7, .action = .restore },
        testing_context.core.save_states.getPendingRequest(),
    );
}

test "startTakingSnapshot and startRestoring should fail without a request when save states are not allowed" {
    var testing_context = mcp.TestingContext.init(.{});
    defer testing_context.deinit();
    testing_context.core.save_states.update(null, .live_game, true);
    var context = testing_context.getGameContext();
    defer sdk.misc.error_context.clear();

    try testing.expectError(error.SaveStatesNotAllowed, startTakingSnapshot(&context, &.{ .slot = .slot_1 }));
    const take_message = try testing.allocator.print("{f}", .{sdk.misc.error_context});
    defer testing.allocator.free(take_message);
    try testing.expectEqualStrings(
        \\1) Failed to request taking a snapshot into slot_1.
        \\2) Save states are only allowed in practice mode, offline matches and replay playback.
        \\
    , take_message);
    try testing.expectError(error.SaveStatesNotAllowed, startRestoring(&context, &.{ .slot = .slot_2 }));
    const restore_message = try testing.allocator.print("{f}", .{sdk.misc.error_context});
    defer testing.allocator.free(restore_message);
    try testing.expectEqualStrings(
        \\1) Failed to request restoring slot_2.
        \\2) Save states are only allowed in practice mode, offline matches and replay playback.
        \\
    , restore_message);
    try testing.expectEqual(null, testing_context.core.save_states.getPendingRequest());
}

test "clearSaveState should empty the slot and cancel its pending request" {
    var testing_context = mcp.TestingContext.init(.{});
    defer testing_context.deinit();
    const save_states = &testing_context.core.save_states;
    save_states.states.set(.slot_4, .{ .snapshot = .{ .id = 0, .frame_pipeline = .{}, .previous_frame_pipeline = .{} } });
    _ = save_states.request(.{ .slot = .slot_4, .action = .restore });
    var context = testing_context.getGameContext();

    const output = try clearSaveState(&context, &.{ .slot = .slot_4 });

    try testing.expectEqual(.empty, output.slots.get(.slot_4));
    try testing.expectEqual(null, output.pending_request);
    try testing.expectEqual(null, save_states.states.get(.slot_4));
}

test "takeSnapshot should wait until the snapshot is taken and return the save states" {
    const Functions = struct {
        fn take(context: *mcp.Context, is_done: *std.atomic.Value(bool)) anyerror!SaveStates {
            defer is_done.store(true, .release);
            return takeSnapshot(context, &.{ .slot = .slot_3 });
        }
    };
    var testing_context = mcp.TestingContext.init(.{});
    defer testing_context.deinit();
    const save_states = &testing_context.core.save_states;
    save_states.update(null, .practice, false);
    var game_context = testing_context.getGameContext();
    var context = testing_context.getContext();

    var is_done = std.atomic.Value(bool).init(false);
    var taking = try testing.io.concurrent(Functions.take, .{ &context, &is_done });
    while (!is_done.load(.acquire)) {
        testing_context.queue.process(testing.io, &game_context);
        // Simulates the game taking the snapshot, because the game's snapshots are not available in tests.
        if (save_states.getPendingRequest()) |request| {
            try testing.expectEqual(core.SaveStateRequest{ .slot = .slot_3, .action = .take_snapshot }, request);
            save_states.pending = null;
            save_states.states.set(.slot_3, .{ .snapshot = .{
                .id = 0,
                .frame_pipeline = .{},
                .previous_frame_pipeline = .{},
            } });
            save_states.recent_operations.finish(0, .succeeded);
        }
        std.Thread.yield() catch {};
    }
    const output = try taking.await(testing.io);
    try testing.expectEqual(.snapshot, output.slots.get(.slot_3));
    try testing.expectEqual(null, output.pending_request);
}

test "restoreSaveState should fail with the error context of the failed restore" {
    const Functions = struct {
        fn restore(context: *mcp.Context, message: *std.Io.Writer, is_done: *std.atomic.Value(bool)) !void {
            defer is_done.store(true, .release);
            defer sdk.misc.error_context.clear();
            if (restoreSaveState(context, &.{ .slot = .slot_4 })) |_| {
                return error.TestUnexpectedResult;
            } else |err| {
                try message.print("{s}: {f}", .{ @errorName(err), sdk.misc.error_context });
            }
        }
    };
    const battle_generation: u64 = 0;
    const game_memory = game.Memory(.t8).testingInit(.{ .battle_generation = &battle_generation });
    var testing_context = mcp.TestingContext.init(.{});
    defer testing_context.deinit();
    const save_states = &testing_context.core.save_states;
    save_states.update(null, .practice, false);
    var game_context = testing_context.getGameContext();
    var context = testing_context.getContext();
    var message = std.Io.Writer.Allocating.init(testing.allocator);
    defer message.deinit();
    defer sdk.misc.error_context.clear();

    var is_done = std.atomic.Value(bool).init(false);
    var restoring = try testing.io.concurrent(Functions.restore, .{ &context, &message.writer, &is_done });
    while (!is_done.load(.acquire)) {
        testing_context.queue.process(testing.io, &game_context);
        _ = save_states.beforeTick(&game_memory, .practice, false, &.{}, &.{});
        std.Thread.yield() catch {};
    }
    try restoring.await(testing.io);
    try testing.expectEqualStrings(
        \\EmptySlot: 1) Failed to restore the save state.
        \\2) Failed to complete the operation.
        \\3) Failed to restore the state from slot_4.
        \\4) Save state slot_4 is empty.
        \\
    , message.written());
}
