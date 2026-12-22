const std = @import("std");
const builtin = @import("builtin");
const build_info = @import("build_info");
const sdk = @import("../../sdk/root.zig");
const core = @import("../core/root.zig");
const game = @import("../game/root.zig");
const model = @import("../model/root.zig");

pub const SaveStateSlot = enum {
    slot_1,
    slot_2,
    slot_3,
    slot_4,
    slot_5,
    slot_6,
    slot_7,
    slot_8,
    slot_9,
    slot_10,

    pub fn getName(self: @This()) [:0]const u8 {
        return switch (self) {
            .slot_1 => "Slot 1",
            .slot_2 => "Slot 2",
            .slot_3 => "Slot 3",
            .slot_4 => "Slot 4",
            .slot_5 => "Slot 5",
            .slot_6 => "Slot 6",
            .slot_7 => "Slot 7",
            .slot_8 => "Slot 8",
            .slot_9 => "Slot 9",
            .slot_10 => "Slot 10",
        };
    }

    pub fn getShortName(self: @This()) [:0]const u8 {
        return switch (self) {
            .slot_1 => "1",
            .slot_2 => "2",
            .slot_3 => "3",
            .slot_4 => "4",
            .slot_5 => "5",
            .slot_6 => "6",
            .slot_7 => "7",
            .slot_8 => "8",
            .slot_9 => "9",
            .slot_10 => "10",
        };
    }
};

pub const SaveState = union(enum) {
    snapshot: Snapshot,

    pub const Snapshot = struct {
        id: game.SnapshotId,
        frame_pipeline: core.FramePipeline,
        previous_frame_pipeline: core.FramePipeline,
    };
};

pub const SaveStateRequest = struct {
    slot: SaveStateSlot,
    action: Action,

    pub const Action = union(enum) {
        take_snapshot,
        restore,
    };
};

pub const SaveStatesConfig = struct {
    Snapshots: type = game.Snapshots(build_info.game, std.EnumArray(SaveStateSlot, void).len),
};

pub fn SaveStates(comptime config: SaveStatesConfig) type {
    return struct {
        allocator: std.mem.Allocator,
        snapshots: union(enum) {
            not_initialized,
            failed_to_initialize,
            available: config.Snapshots,
        } = .not_initialized,
        states: std.EnumArray(SaveStateSlot, ?SaveState) = .initFill(null),
        pending_request: ?SaveStateRequest = null,
        is_allowed: bool = false,

        const Self = @This();

        pub fn init(allocator: std.mem.Allocator) Self {
            return .{ .allocator = allocator };
        }

        pub fn deinit(self: *Self) void {
            switch (self.snapshots) {
                .available => |*snapshots| snapshots.deinit(),
                .not_initialized, .failed_to_initialize => {},
            }
            self.snapshots = .not_initialized;
            self.states = .initFill(null);
            self.pending_request = null;
        }

        pub fn request(self: *Self, new_request: SaveStateRequest) void {
            self.pending_request = new_request;
        }

        pub fn cancelRequest(self: *Self) void {
            self.pending_request = null;
        }

        pub fn clearSlot(self: *Self, slot: SaveStateSlot) void {
            if (self.pending_request) |pending_request| {
                if (pending_request.slot == slot) {
                    self.pending_request = null;
                }
            }
            self.removeState(slot);
        }

        pub fn update(
            self: *Self,
            game_memory_maybe: ?*const game.Memory(build_info.game),
            source: ?model.Source,
            is_online: ?bool,
        ) void {
            self.is_allowed = isAllowed(source, is_online);
            if (!self.is_allowed) {
                if (self.pending_request) |pending_request| {
                    std.log.info(
                        "Cancelled the pending request for {s} because save states are not allowed.",
                        .{pending_request.slot.getName()},
                    );
                    self.pending_request = null;
                }
            }
            const game_memory = game_memory_maybe orelse return;
            self.removeInvalidStates(game_memory);
        }

        pub fn beforeTick(
            self: *Self,
            game_memory: *const game.Memory(build_info.game),
            source: ?model.Source,
            is_online: ?bool,
            frame_pipeline: *const core.FramePipeline,
            previous_frame_pipeline: *const core.FramePipeline,
        ) ?SaveState.Snapshot {
            self.is_allowed = isAllowed(source, is_online);
            self.removeInvalidStates(game_memory);
            const pending_request = self.pending_request orelse return null;
            self.pending_request = null;
            if (!self.is_allowed) {
                if (!builtin.is_test) {
                    sdk.misc.error_context.new(
                        "Save states are only allowed in practice mode, offline matches and replay playback.",
                        .{},
                    );
                    sdk.misc.error_context.logWarning(error.NotAllowed);
                }
                return null;
            }
            switch (pending_request.action) {
                .take_snapshot => {
                    self.takeSnapshot(
                        game_memory,
                        pending_request.slot,
                        frame_pipeline,
                        previous_frame_pipeline,
                    ) catch |err| {
                        if (!builtin.is_test) {
                            sdk.misc.error_context.append("Failed to take a snapshot into {t}.", .{pending_request.slot});
                            sdk.misc.error_context.logError(err);
                        }
                    };
                    return null;
                },
                .restore => return self.restore(game_memory, pending_request.slot) catch |err| {
                    if (!builtin.is_test) {
                        sdk.misc.error_context.append("Failed to restore the state from {t}.", .{pending_request.slot});
                        sdk.misc.error_context.logError(err);
                    }
                    return null;
                },
            }
        }

        fn isAllowed(source_maybe: ?model.Source, is_online: ?bool) bool {
            const source = source_maybe orelse return false;
            return switch (source) {
                .practice, .replay_playback => true,
                .live_game => is_online == false,
                .replay_loading => false,
            };
        }

        fn takeSnapshot(
            self: *Self,
            game_memory: *const game.Memory(build_info.game),
            slot: SaveStateSlot,
            frame_pipeline: *const core.FramePipeline,
            previous_frame_pipeline: *const core.FramePipeline,
        ) !void {
            const snapshots = self.getOrInitSnapshots(game_memory) orelse {
                sdk.misc.error_context.new("Snapshots are not available.", .{});
                return error.Unavailable;
            };
            const battle_generation = readBattleGeneration(game_memory) catch |err| {
                sdk.misc.error_context.append("Failed to read the battle generation.", .{});
                return err;
            };
            self.removeState(slot);
            const id = snapshots.save(battle_generation) catch |err| {
                sdk.misc.error_context.append("Failed to save the snapshot.", .{});
                return err;
            };
            self.states.set(slot, .{ .snapshot = .{
                .id = id,
                .frame_pipeline = frame_pipeline.*,
                .previous_frame_pipeline = previous_frame_pipeline.*,
            } });
            std.log.info("Snapshot {} taken into {s}.", .{ id, slot.getName() });
            sdk.ui.toasts.send(.success, null, "Snapshot taken and stored inside {s}.", .{slot.getName()});
        }

        fn restore(
            self: *Self,
            game_memory: *const game.Memory(build_info.game),
            slot: SaveStateSlot,
        ) !SaveState.Snapshot {
            const state = self.states.get(slot) orelse {
                sdk.misc.error_context.new("Save state {t} is empty.", .{slot});
                return error.EmptySlot;
            };
            switch (state) {
                .snapshot => |*snapshot| {
                    self.restoreSnapshot(game_memory, snapshot.id) catch |err| {
                        sdk.misc.error_context.append("Failed to restore the snapshot.", .{});
                        return err;
                    };
                    std.log.info("Snapshot {} restored from {s}.", .{ snapshot.id, slot.getName() });
                    return snapshot.*;
                },
            }
        }

        fn restoreSnapshot(self: *Self, game_memory: *const game.Memory(build_info.game), id: game.SnapshotId) !void {
            const snapshots = self.getOrInitSnapshots(game_memory) orelse {
                sdk.misc.error_context.new("Snapshots are not available.", .{});
                return error.Unavailable;
            };
            const battle_generation = readBattleGeneration(game_memory) catch |err| {
                sdk.misc.error_context.append("Failed to read the battle generation.", .{});
                return err;
            };
            snapshots.load(battle_generation, id) catch |err| {
                sdk.misc.error_context.append("Failed to load the snapshot.", .{});
                return err;
            };
        }

        fn removeState(self: *Self, slot: SaveStateSlot) void {
            const state = self.states.get(slot) orelse return;
            switch (state) {
                .snapshot => |*snapshot| switch (self.snapshots) {
                    .available => |*snapshots| snapshots.discard(snapshot.id),
                    .not_initialized, .failed_to_initialize => {},
                },
            }
            self.states.set(slot, null);
        }

        fn removeInvalidStates(self: *Self, game_memory: *const game.Memory(build_info.game)) void {
            const battle_generation = game_memory.battle_generation.toConstPointer();
            var iterator = self.states.iterator();
            while (iterator.next()) |entry| {
                const state = entry.value.* orelse continue;
                const is_valid = switch (state) {
                    .snapshot => |*snapshot| self.isSnapshotValid(battle_generation, snapshot.id),
                };
                if (!is_valid) {
                    std.log.info("Removed the state from {s} because it is no longer valid.", .{entry.key.getName()});
                    self.removeState(entry.key);
                }
            }
        }

        fn isSnapshotValid(self: *Self, battle_generation: ?*const u64, id: game.SnapshotId) bool {
            const snapshots = switch (self.snapshots) {
                .available => |*snapshots| snapshots,
                .not_initialized, .failed_to_initialize => return false,
            };
            const generation = battle_generation orelse return false;
            return snapshots.isValid(generation.*, id);
        }

        fn getOrInitSnapshots(self: *Self, game_memory: *const game.Memory(build_info.game)) ?*config.Snapshots {
            switch (self.snapshots) {
                .available => |*snapshots| return snapshots,
                .failed_to_initialize => return null,
                .not_initialized => {},
            }
            if (config.Snapshots.init(self.allocator, game_memory)) |snapshots| {
                std.log.info("Snapshots initialized.", .{});
                self.snapshots = .{ .available = snapshots };
                return &self.snapshots.available;
            } else |err| {
                if (!builtin.is_test) {
                    sdk.misc.error_context.append("Failed to initialize snapshots. Save states are unavailable.", .{});
                    sdk.misc.error_context.logError(err);
                }
                self.snapshots = .failed_to_initialize;
                return null;
            }
        }

        fn readBattleGeneration(game_memory: *const game.Memory(build_info.game)) !u64 {
            const pointer = game_memory.battle_generation.toConstPointer() orelse {
                sdk.misc.error_context.new("The battle generation is not readable.", .{});
                return error.NotReadable;
            };
            return pointer.*;
        }
    };
}

const testing = std.testing;

const MockSnapshots = struct {
    next_id: game.SnapshotId = 100,
    invalid_ids: []const game.SnapshotId = &.{},
    save_call_count: usize = 0,
    last_save_battle_generation: ?u64 = null,
    load_call_count: usize = 0,
    last_load_battle_generation: ?u64 = null,
    last_load_id: ?game.SnapshotId = null,
    is_valid_call_count: usize = 0,
    last_is_valid_battle_generation: ?u64 = null,
    last_is_valid_id: ?game.SnapshotId = null,
    discard_call_count: usize = 0,
    last_discard_id: ?game.SnapshotId = null,

    var init_error: ?anyerror = null;
    var init_call_count: usize = 0;
    var deinit_call_count: usize = 0;

    const Self = @This();

    fn resetCallCounts() void {
        init_call_count = 0;
        deinit_call_count = 0;
    }

    pub fn init(_: std.mem.Allocator, _: *const game.Memory(build_info.game)) !Self {
        init_call_count += 1;
        if (init_error) |err| {
            return err;
        }
        return .{};
    }

    pub fn deinit(_: *Self) void {
        deinit_call_count += 1;
    }

    pub fn save(self: *Self, battle_generation: u64) !game.SnapshotId {
        self.save_call_count += 1;
        self.last_save_battle_generation = battle_generation;
        defer self.next_id += 1;
        return self.next_id;
    }

    pub fn load(self: *Self, battle_generation: u64, id: game.SnapshotId) !void {
        self.load_call_count += 1;
        self.last_load_battle_generation = battle_generation;
        self.last_load_id = id;
    }

    pub fn isValid(self: *Self, battle_generation: u64, id: game.SnapshotId) bool {
        self.is_valid_call_count += 1;
        self.last_is_valid_battle_generation = battle_generation;
        self.last_is_valid_id = id;
        return std.mem.indexOfScalar(game.SnapshotId, self.invalid_ids, id) == null;
    }

    pub fn discard(self: *Self, id: game.SnapshotId) void {
        self.discard_call_count += 1;
        self.last_discard_id = id;
    }
};

test "take snapshot request should take a snapshot with the battle generation on before tick" {
    MockSnapshots.resetCallCounts();
    const battle_generation: u64 = 7;
    const game_memory = game.Memory(build_info.game).testingInit(.{ .battle_generation = &battle_generation });
    var save_states = SaveStates(.{ .Snapshots = MockSnapshots }).init(testing.allocator);
    defer save_states.deinit();

    save_states.request(.{ .slot = .slot_3, .action = .take_snapshot });
    try testing.expectEqual(0, MockSnapshots.init_call_count);
    _ = save_states.beforeTick(&game_memory, .practice, false, &.{}, &.{});
    try testing.expectEqual(null, save_states.pending_request);
    try testing.expectEqual(1, MockSnapshots.init_call_count);
    const snapshots = &save_states.snapshots.available;
    try testing.expectEqual(1, snapshots.save_call_count);
    try testing.expectEqual(7, snapshots.last_save_battle_generation);
    try testing.expectEqual(
        SaveState{ .snapshot = .{ .id = 100, .frame_pipeline = .{}, .previous_frame_pipeline = .{} } },
        save_states.states.get(.slot_3),
    );
}

test "take snapshot request should discard the old snapshot of the slot" {
    const battle_generation: u64 = 0;
    const game_memory = game.Memory(build_info.game).testingInit(.{ .battle_generation = &battle_generation });
    var save_states = SaveStates(.{ .Snapshots = MockSnapshots }).init(testing.allocator);
    defer save_states.deinit();

    save_states.request(.{ .slot = .slot_4, .action = .take_snapshot });
    _ = save_states.beforeTick(&game_memory, .practice, false, &.{}, &.{});
    save_states.request(.{ .slot = .slot_4, .action = .take_snapshot });
    _ = save_states.beforeTick(&game_memory, .practice, false, &.{}, &.{});
    const snapshots = &save_states.snapshots.available;
    try testing.expectEqual(2, snapshots.save_call_count);
    try testing.expectEqual(1, snapshots.discard_call_count);
    try testing.expectEqual(100, snapshots.last_discard_id);
    try testing.expectEqual(
        SaveState{ .snapshot = .{ .id = 101, .frame_pipeline = .{}, .previous_frame_pipeline = .{} } },
        save_states.states.get(.slot_4),
    );
}

test "restore request should restore the snapshot of the slot with the battle generation" {
    var battle_generation: u64 = 0;
    const game_memory = game.Memory(build_info.game).testingInit(.{ .battle_generation = &battle_generation });
    var save_states = SaveStates(.{ .Snapshots = MockSnapshots }).init(testing.allocator);
    defer save_states.deinit();

    save_states.request(.{ .slot = .slot_2, .action = .take_snapshot });
    _ = save_states.beforeTick(&game_memory, .practice, false, &.{}, &.{});
    save_states.request(.{ .slot = .slot_6, .action = .take_snapshot });
    _ = save_states.beforeTick(&game_memory, .practice, false, &.{}, &.{});
    battle_generation = 4;
    save_states.request(.{ .slot = .slot_2, .action = .restore });
    _ = save_states.beforeTick(&game_memory, .practice, false, &.{}, &.{});
    const snapshots = &save_states.snapshots.available;
    try testing.expectEqual(1, snapshots.load_call_count);
    try testing.expectEqual(4, snapshots.last_load_battle_generation);
    try testing.expectEqual(100, snapshots.last_load_id);
}

test "take snapshot request should store the frame pipelines and return null" {
    MockSnapshots.resetCallCounts();
    const battle_generation: u64 = 0;
    const game_memory = game.Memory(build_info.game).testingInit(.{ .battle_generation = &battle_generation });
    var save_states = SaveStates(.{ .Snapshots = MockSnapshots }).init(testing.allocator);
    defer save_states.deinit();

    const frame_pipeline = core.FramePipeline{ .hit_detector = .{ .player_1_move_already_connected = true } };
    const previous_frame_pipeline = core.FramePipeline{ .hit_detector = .{ .player_2_move_already_connected = true } };
    save_states.request(.{ .slot = .slot_5, .action = .take_snapshot });
    try testing.expectEqual(
        null,
        save_states.beforeTick(&game_memory, .practice, false, &frame_pipeline, &previous_frame_pipeline),
    );
    try testing.expectEqual(
        SaveState{ .snapshot = .{
            .id = 100,
            .frame_pipeline = .{ .hit_detector = .{ .player_1_move_already_connected = true } },
            .previous_frame_pipeline = .{ .hit_detector = .{ .player_2_move_already_connected = true } },
        } },
        save_states.states.get(.slot_5),
    );
}

test "restore request should return the restored snapshot" {
    MockSnapshots.resetCallCounts();
    const battle_generation: u64 = 0;
    const game_memory = game.Memory(build_info.game).testingInit(.{ .battle_generation = &battle_generation });
    var save_states = SaveStates(.{ .Snapshots = MockSnapshots }).init(testing.allocator);
    defer save_states.deinit();

    const frame_pipeline = core.FramePipeline{ .hit_detector = .{ .player_1_move_already_connected = true } };
    const previous_frame_pipeline = core.FramePipeline{ .hit_detector = .{ .player_2_move_already_connected = true } };
    save_states.request(.{ .slot = .slot_8, .action = .take_snapshot });
    _ = save_states.beforeTick(&game_memory, .practice, false, &frame_pipeline, &previous_frame_pipeline);
    save_states.request(.{ .slot = .slot_8, .action = .restore });
    try testing.expectEqual(
        SaveState.Snapshot{
            .id = 100,
            .frame_pipeline = .{ .hit_detector = .{ .player_1_move_already_connected = true } },
            .previous_frame_pipeline = .{ .hit_detector = .{ .player_2_move_already_connected = true } },
        },
        save_states.beforeTick(&game_memory, .practice, false, &.{}, &.{}),
    );
}

test "restore request should return null when the slot is empty" {
    MockSnapshots.resetCallCounts();
    const battle_generation: u64 = 0;
    const game_memory = game.Memory(build_info.game).testingInit(.{ .battle_generation = &battle_generation });
    var save_states = SaveStates(.{ .Snapshots = MockSnapshots }).init(testing.allocator);
    defer save_states.deinit();

    save_states.request(.{ .slot = .slot_1, .action = .restore });
    try testing.expectEqual(null, save_states.beforeTick(&game_memory, .practice, false, &.{}, &.{}));
}

test "restore request should do nothing when the slot is empty" {
    MockSnapshots.resetCallCounts();
    const battle_generation: u64 = 0;
    const game_memory = game.Memory(build_info.game).testingInit(.{ .battle_generation = &battle_generation });
    var save_states = SaveStates(.{ .Snapshots = MockSnapshots }).init(testing.allocator);
    defer save_states.deinit();

    save_states.request(.{ .slot = .slot_1, .action = .restore });
    _ = save_states.beforeTick(&game_memory, .practice, false, &.{}, &.{});
    try testing.expectEqual(0, MockSnapshots.init_call_count);
}

test "clearSlot should discard the snapshot and empty the slot" {
    const battle_generation: u64 = 0;
    const game_memory = game.Memory(build_info.game).testingInit(.{ .battle_generation = &battle_generation });
    var save_states = SaveStates(.{ .Snapshots = MockSnapshots }).init(testing.allocator);
    defer save_states.deinit();

    save_states.request(.{ .slot = .slot_5, .action = .take_snapshot });
    _ = save_states.beforeTick(&game_memory, .practice, false, &.{}, &.{});
    save_states.clearSlot(.slot_5);
    const snapshots = &save_states.snapshots.available;
    try testing.expectEqual(1, snapshots.discard_call_count);
    try testing.expectEqual(100, snapshots.last_discard_id);
    try testing.expectEqual(null, save_states.states.get(.slot_5));
}

test "clearSlot should cancel the pending request of the same slot" {
    var save_states = SaveStates(.{ .Snapshots = MockSnapshots }).init(testing.allocator);
    defer save_states.deinit();

    save_states.request(.{ .slot = .slot_7, .action = .take_snapshot });
    save_states.clearSlot(.slot_7);
    try testing.expectEqual(null, save_states.pending_request);
}

test "clearSlot should keep the pending request of a different slot" {
    var save_states = SaveStates(.{ .Snapshots = MockSnapshots }).init(testing.allocator);
    defer save_states.deinit();

    save_states.request(.{ .slot = .slot_7, .action = .restore });
    save_states.clearSlot(.slot_8);
    try testing.expectEqual(
        SaveStateRequest{ .slot = .slot_7, .action = .restore },
        save_states.pending_request,
    );
}

test "update should keep the pending request of a slot whose state it removes" {
    const battle_generation: u64 = 0;
    const game_memory = game.Memory(build_info.game).testingInit(.{ .battle_generation = &battle_generation });
    var save_states = SaveStates(.{ .Snapshots = MockSnapshots }).init(testing.allocator);
    defer save_states.deinit();

    save_states.request(.{ .slot = .slot_10, .action = .take_snapshot });
    _ = save_states.beforeTick(&game_memory, .practice, false, &.{}, &.{});
    save_states.snapshots.available.invalid_ids = &.{100};
    save_states.request(.{ .slot = .slot_10, .action = .take_snapshot });
    save_states.update(&game_memory, .practice, false);
    try testing.expectEqual(null, save_states.states.get(.slot_10));
    try testing.expectEqual(
        SaveStateRequest{ .slot = .slot_10, .action = .take_snapshot },
        save_states.pending_request,
    );
}

test "update should remove the states whose snapshots are invalid" {
    const battle_generation: u64 = 0;
    const game_memory = game.Memory(build_info.game).testingInit(.{ .battle_generation = &battle_generation });
    var save_states = SaveStates(.{ .Snapshots = MockSnapshots }).init(testing.allocator);
    defer save_states.deinit();

    save_states.request(.{ .slot = .slot_3, .action = .take_snapshot });
    _ = save_states.beforeTick(&game_memory, .practice, false, &.{}, &.{});
    save_states.request(.{ .slot = .slot_8, .action = .take_snapshot });
    _ = save_states.beforeTick(&game_memory, .practice, false, &.{}, &.{});
    const snapshots = &save_states.snapshots.available;
    snapshots.invalid_ids = &.{100};
    save_states.update(&game_memory, .practice, false);
    try testing.expectEqual(1, snapshots.discard_call_count);
    try testing.expectEqual(100, snapshots.last_discard_id);
    try testing.expectEqual(null, save_states.states.get(.slot_3));
    try testing.expectEqual(
        SaveState{ .snapshot = .{ .id = 101, .frame_pipeline = .{}, .previous_frame_pipeline = .{} } },
        save_states.states.get(.slot_8),
    );
}

test "update should check the snapshot of every state with the battle generation" {
    var battle_generation: u64 = 0;
    const game_memory = game.Memory(build_info.game).testingInit(.{ .battle_generation = &battle_generation });
    var save_states = SaveStates(.{ .Snapshots = MockSnapshots }).init(testing.allocator);
    defer save_states.deinit();

    save_states.request(.{ .slot = .slot_2, .action = .take_snapshot });
    _ = save_states.beforeTick(&game_memory, .practice, false, &.{}, &.{});
    save_states.request(.{ .slot = .slot_9, .action = .take_snapshot });
    _ = save_states.beforeTick(&game_memory, .practice, false, &.{}, &.{});
    const snapshots = &save_states.snapshots.available;
    snapshots.is_valid_call_count = 0;
    battle_generation = 5;
    save_states.update(&game_memory, .practice, false);
    try testing.expectEqual(2, snapshots.is_valid_call_count);
    try testing.expectEqual(5, snapshots.last_is_valid_battle_generation);
    try testing.expectEqual(101, snapshots.last_is_valid_id);
}

test "update should do nothing without game memory" {
    const battle_generation: u64 = 0;
    const game_memory = game.Memory(build_info.game).testingInit(.{ .battle_generation = &battle_generation });
    var save_states = SaveStates(.{ .Snapshots = MockSnapshots }).init(testing.allocator);
    defer save_states.deinit();

    save_states.request(.{ .slot = .slot_4, .action = .take_snapshot });
    _ = save_states.beforeTick(&game_memory, .practice, false, &.{}, &.{});
    const snapshots = &save_states.snapshots.available;
    snapshots.invalid_ids = &.{100};
    snapshots.is_valid_call_count = 0;
    save_states.update(null, null, false);
    try testing.expectEqual(0, snapshots.is_valid_call_count);
    try testing.expectEqual(
        SaveState{ .snapshot = .{ .id = 100, .frame_pipeline = .{}, .previous_frame_pipeline = .{} } },
        save_states.states.get(.slot_4),
    );
}

test "before tick should remove the states whose snapshots are invalid before processing the request" {
    const battle_generation: u64 = 0;
    const game_memory = game.Memory(build_info.game).testingInit(.{ .battle_generation = &battle_generation });
    var save_states = SaveStates(.{ .Snapshots = MockSnapshots }).init(testing.allocator);
    defer save_states.deinit();

    save_states.request(.{ .slot = .slot_6, .action = .take_snapshot });
    _ = save_states.beforeTick(&game_memory, .practice, false, &.{}, &.{});
    const snapshots = &save_states.snapshots.available;
    snapshots.invalid_ids = &.{100};
    save_states.request(.{ .slot = .slot_6, .action = .restore });
    _ = save_states.beforeTick(&game_memory, .practice, false, &.{}, &.{});
    try testing.expectEqual(0, snapshots.load_call_count);
    try testing.expectEqual(1, snapshots.discard_call_count);
    try testing.expectEqual(100, snapshots.last_discard_id);
    try testing.expectEqual(null, save_states.states.get(.slot_6));
}

test "a later request should replace the pending one" {
    MockSnapshots.resetCallCounts();
    const battle_generation: u64 = 0;
    const game_memory = game.Memory(build_info.game).testingInit(.{ .battle_generation = &battle_generation });
    var save_states = SaveStates(.{ .Snapshots = MockSnapshots }).init(testing.allocator);
    defer save_states.deinit();

    save_states.request(.{ .slot = .slot_2, .action = .take_snapshot });
    save_states.request(.{ .slot = .slot_3, .action = .restore });
    _ = save_states.beforeTick(&game_memory, .practice, false, &.{}, &.{});
    try testing.expectEqual(0, MockSnapshots.init_call_count);
    try testing.expectEqual(null, save_states.states.get(.slot_2));
}

test "cancelRequest should stop the pending request from being processed" {
    MockSnapshots.resetCallCounts();
    const battle_generation: u64 = 0;
    const game_memory = game.Memory(build_info.game).testingInit(.{ .battle_generation = &battle_generation });
    var save_states = SaveStates(.{ .Snapshots = MockSnapshots }).init(testing.allocator);
    defer save_states.deinit();

    save_states.request(.{ .slot = .slot_5, .action = .take_snapshot });
    save_states.cancelRequest();
    try testing.expectEqual(null, save_states.pending_request);
    _ = save_states.beforeTick(&game_memory, .practice, false, &.{}, &.{});
    try testing.expectEqual(0, MockSnapshots.init_call_count);
    try testing.expectEqual(null, save_states.states.get(.slot_5));
}

test "requests should not try to initialize snapshots again after initialization failed" {
    MockSnapshots.resetCallCounts();
    MockSnapshots.init_error = error.FunctionNotFound;
    defer MockSnapshots.init_error = null;
    const battle_generation: u64 = 0;
    const game_memory = game.Memory(build_info.game).testingInit(.{ .battle_generation = &battle_generation });
    var save_states = SaveStates(.{ .Snapshots = MockSnapshots }).init(testing.allocator);
    defer save_states.deinit();

    save_states.request(.{ .slot = .slot_1, .action = .take_snapshot });
    _ = save_states.beforeTick(&game_memory, .practice, false, &.{}, &.{});
    save_states.request(.{ .slot = .slot_1, .action = .take_snapshot });
    _ = save_states.beforeTick(&game_memory, .practice, false, &.{}, &.{});
    try testing.expectEqual(1, MockSnapshots.init_call_count);
    try testing.expectEqual(null, save_states.states.get(.slot_1));
}

test "deinit should deinit snapshots when they are initialized" {
    MockSnapshots.resetCallCounts();
    const battle_generation: u64 = 0;
    const game_memory = game.Memory(build_info.game).testingInit(.{ .battle_generation = &battle_generation });
    var save_states = SaveStates(.{ .Snapshots = MockSnapshots }).init(testing.allocator);

    save_states.request(.{ .slot = .slot_1, .action = .take_snapshot });
    _ = save_states.beforeTick(&game_memory, .practice, false, &.{}, &.{});
    save_states.deinit();
    try testing.expectEqual(1, MockSnapshots.deinit_call_count);
}

test "requests should be dropped when the source does not allow save states" {
    const sources = [_]?model.Source{ null, .live_game, .replay_loading };
    for (sources) |source| {
        MockSnapshots.resetCallCounts();
        const battle_generation: u64 = 0;
        const game_memory = game.Memory(build_info.game).testingInit(.{ .battle_generation = &battle_generation });
        var save_states = SaveStates(.{ .Snapshots = MockSnapshots }).init(testing.allocator);
        defer save_states.deinit();

        save_states.request(.{ .slot = .slot_2, .action = .take_snapshot });
        _ = save_states.beforeTick(&game_memory, source, true, &.{}, &.{});
        try testing.expectEqual(null, save_states.pending_request);
        try testing.expectEqual(0, MockSnapshots.init_call_count);
        try testing.expectEqual(null, save_states.states.get(.slot_2));
    }
}

test "restore request should be dropped when the source does not allow save states" {
    const battle_generation: u64 = 0;
    const game_memory = game.Memory(build_info.game).testingInit(.{ .battle_generation = &battle_generation });
    var save_states = SaveStates(.{ .Snapshots = MockSnapshots }).init(testing.allocator);
    defer save_states.deinit();

    save_states.request(.{ .slot = .slot_3, .action = .take_snapshot });
    _ = save_states.beforeTick(&game_memory, .practice, false, &.{}, &.{});
    save_states.request(.{ .slot = .slot_3, .action = .restore });
    _ = save_states.beforeTick(&game_memory, .live_game, true, &.{}, &.{});
    try testing.expectEqual(null, save_states.pending_request);
    try testing.expectEqual(0, save_states.snapshots.available.load_call_count);
}

test "requests should be processed in replay playback" {
    const battle_generation: u64 = 0;
    const game_memory = game.Memory(build_info.game).testingInit(.{ .battle_generation = &battle_generation });
    var save_states = SaveStates(.{ .Snapshots = MockSnapshots }).init(testing.allocator);
    defer save_states.deinit();

    save_states.request(.{ .slot = .slot_4, .action = .take_snapshot });
    _ = save_states.beforeTick(&game_memory, .replay_playback, false, &.{}, &.{});
    try testing.expectEqual(SaveState{ .snapshot = .{ .id = 100, .frame_pipeline = .{}, .previous_frame_pipeline = .{} } }, save_states.states.get(.slot_4));
    save_states.request(.{ .slot = .slot_4, .action = .restore });
    _ = save_states.beforeTick(&game_memory, .replay_playback, false, &.{}, &.{});
    try testing.expectEqual(1, save_states.snapshots.available.load_call_count);
}

test "update should allow save states only in practice, offline live game and replay playback" {
    var save_states = SaveStates(.{ .Snapshots = MockSnapshots }).init(testing.allocator);
    defer save_states.deinit();

    try testing.expectEqual(false, save_states.is_allowed);
    save_states.update(null, .practice, false);
    try testing.expectEqual(true, save_states.is_allowed);
    save_states.update(null, .live_game, true);
    try testing.expectEqual(false, save_states.is_allowed);
    save_states.update(null, .live_game, false);
    try testing.expectEqual(true, save_states.is_allowed);
    save_states.update(null, .live_game, null);
    try testing.expectEqual(false, save_states.is_allowed);
    save_states.update(null, .replay_playback, false);
    try testing.expectEqual(true, save_states.is_allowed);
    save_states.update(null, .replay_loading, false);
    try testing.expectEqual(false, save_states.is_allowed);
    save_states.update(null, .practice, false);
    save_states.update(null, null, false);
    try testing.expectEqual(false, save_states.is_allowed);
}

test "before tick should allow save states only in practice, offline live game and replay playback" {
    const battle_generation: u64 = 0;
    const game_memory = game.Memory(build_info.game).testingInit(.{ .battle_generation = &battle_generation });
    var save_states = SaveStates(.{ .Snapshots = MockSnapshots }).init(testing.allocator);
    defer save_states.deinit();

    _ = save_states.beforeTick(&game_memory, .replay_playback, false, &.{}, &.{});
    try testing.expectEqual(true, save_states.is_allowed);
    _ = save_states.beforeTick(&game_memory, .live_game, true, &.{}, &.{});
    try testing.expectEqual(false, save_states.is_allowed);
    _ = save_states.beforeTick(&game_memory, .live_game, false, &.{}, &.{});
    try testing.expectEqual(true, save_states.is_allowed);
    _ = save_states.beforeTick(&game_memory, .live_game, null, &.{}, &.{});
    try testing.expectEqual(false, save_states.is_allowed);
    _ = save_states.beforeTick(&game_memory, .practice, false, &.{}, &.{});
    try testing.expectEqual(true, save_states.is_allowed);
    _ = save_states.beforeTick(&game_memory, null, false, &.{}, &.{});
    try testing.expectEqual(false, save_states.is_allowed);
}

test "update should cancel the pending request when save states are not allowed" {
    var save_states = SaveStates(.{ .Snapshots = MockSnapshots }).init(testing.allocator);
    defer save_states.deinit();

    save_states.request(.{ .slot = .slot_5, .action = .take_snapshot });
    save_states.update(null, .practice, false);
    try testing.expectEqual(
        SaveStateRequest{ .slot = .slot_5, .action = .take_snapshot },
        save_states.pending_request,
    );
    save_states.update(null, null, false);
    try testing.expectEqual(null, save_states.pending_request);
}
