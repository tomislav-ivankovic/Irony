const std = @import("std");
const build_info = @import("build_info");
const sdk = @import("../../sdk/root.zig");
const model = @import("../model/root.zig");
const game = @import("../game/root.zig");
const core = @import("root.zig");

pub const ToolAssistedInput = struct {
    allocator: std.mem.Allocator,
    sequence: Sequence,
    mode: Mode,
    play_config: PlayConfig,
    recent_operations: core.RecentOperations(max_recent_operations),

    const Self = @This();
    pub const Sequence = std.ArrayList(SequenceItem);
    pub const SequenceItem = struct {
        player_1: model.Input = .{},
        player_2: model.Input = .{},
    };
    pub const Mode = union(enum) {
        idle: void,
        play: Play,

        pub const Play = struct {
            operation_id: core.OperationId,
            current_index: usize,
            restore: Restore,
            is_fast_simulation_requested: bool,

            pub const Restore = union(enum) {
                none,
                pending: core.SaveStateSlot,
                requested: Requested,

                pub const Requested = struct {
                    slot: core.SaveStateSlot,
                    operation_id: core.OperationId,
                };
            };
        };
    };
    pub const PlayConfig = struct {
        enable_player_1: bool = true,
        enable_player_2: bool = true,
        range: Range = .sequence,
        repeat: bool = false,
        fast_simulation: bool = false,
        restore_slot: ?core.SaveStateSlot = null,

        pub const Range = enum {
            sequence,
            selection,
        };
    };

    pub fn init(allocator: std.mem.Allocator) Self {
        return .{
            .allocator = allocator,
            .sequence = .empty,
            .mode = .idle,
            .play_config = .{},
            .recent_operations = .{},
        };
    }

    pub const max_recent_operations = 8;

    pub fn deinit(self: *Self) void {
        self.sequence.deinit(self.allocator);
    }

    pub fn processFrame(
        self: *Self,
        input_override: *game.InputOverride,
        source_maybe: ?model.Source,
        is_online: ?bool,
        save_states: *core.SaveStates(.{}),
        selection: *const core.TaiEditor.Selection,
    ) void {
        if (!isAllowed(source_maybe, is_online)) {
            if (self.mode == .play) {
                std.log.info("Stopped playing tool assisted inputs because they are not allowed here.", .{});
                self.endPlaying(
                    error.NotAllowed,
                    "Tool assisted input is only allowed in practice mode, offline matches and replay playback.",
                    .{},
                );
            }
            input_override.player_1 = null;
            input_override.player_2 = null;
            return;
        }
        switch (self.mode) {
            .idle => {
                input_override.player_1 = null;
                input_override.player_2 = null;
            },
            .play => |*mode| {
                if (!self.checkRestore(mode, save_states)) {
                    input_override.player_1 = null;
                    input_override.player_2 = null;
                    return;
                }
                const config = &self.play_config;
                const end_index = self.getEndIndex(selection);
                if (mode.current_index >= end_index) {
                    if (config.repeat) {
                        mode.current_index = self.getStartIndex(selection);
                    } else {
                        std.log.info("Finished playing tool assisted inputs.", .{});
                        self.recent_operations.finish(mode.operation_id, .succeeded);
                        self.mode = .idle;
                        input_override.player_1 = null;
                        input_override.player_2 = null;
                        return;
                    }
                }
                const previous_input = switch (mode.current_index) {
                    0 => SequenceItem{},
                    else => self.sequence.items[mode.current_index - 1],
                };
                const current_input = self.sequence.items[mode.current_index];
                input_override.player_1 = switch (self.isPlayerEnabled(.player_1, selection)) {
                    true => .{
                        .previous_input = previous_input.player_1,
                        .current_input = current_input.player_1,
                    },
                    false => null,
                };
                input_override.player_2 = switch (self.isPlayerEnabled(.player_2, selection)) {
                    true => .{
                        .previous_input = previous_input.player_2,
                        .current_input = current_input.player_2,
                    },
                    false => null,
                };
                switch (mode.restore) {
                    .none, .requested => {},
                    .pending => |slot| {
                        std.log.info("Requesting the restore of {s} before the first input.", .{slot.getName()});
                        const operation_id = save_states.request(.{ .slot = slot, .action = .restore });
                        mode.restore = .{ .requested = .{ .slot = slot, .operation_id = operation_id } };
                    },
                }
                mode.current_index += 1;
            },
        }
    }

    pub fn play(self: *Self, selection: *const core.TaiEditor.Selection) !core.OperationId {
        if (self.sequence.items.len == 0) {
            sdk.misc.error_context.new("There are no inputs to play.", .{});
            return error.EmptySequence;
        }
        if (self.mode == .play) {
            self.endPlaying(error.Replaced, "Playing was replaced by a new play.", .{});
        }
        const config = &self.play_config;
        std.log.info(
            "Playing tool assisted inputs. (start: {}, end: {}, player 1: {}, player 2: {}, repeat: {}, fast simulation: {}, restore: {s})",
            .{
                self.getStartIndex(selection),
                self.getEndIndex(selection),
                self.isPlayerEnabled(.player_1, selection),
                self.isPlayerEnabled(.player_2, selection),
                config.repeat,
                config.fast_simulation,
                if (config.restore_slot) |slot| slot.getName() else "none",
            },
        );
        const operation_id = self.recent_operations.start();
        self.mode = .{ .play = .{
            .operation_id = operation_id,
            .current_index = self.getStartIndex(selection),
            .restore = if (config.restore_slot) |slot| .{ .pending = slot } else .none,
            .is_fast_simulation_requested = config.fast_simulation,
        } };
        return operation_id;
    }

    pub fn stop(self: *Self) void {
        if (self.mode == .play) {
            std.log.info("Stopped playing tool assisted inputs.", .{});
            self.endPlaying(error.Canceled, "Playing was stopped.", .{});
        }
    }

    pub fn getOperationStatus(self: *const Self, id: core.OperationId) core.OperationStatus {
        return self.recent_operations.getStatus(id);
    }

    pub fn takeFastSimulationRequest(self: *Self, selection: *const core.TaiEditor.Selection) ?usize {
        const mode = switch (self.mode) {
            .idle => return null,
            .play => |*mode| mode,
        };
        if (!mode.is_fast_simulation_requested) {
            return null;
        }
        mode.is_fast_simulation_requested = false;
        return self.getEndIndex(selection) -| mode.current_index + 1;
    }

    pub fn clearRestoreSlotWhenEmpty(self: *Self, save_states: *const core.SaveStates(.{})) void {
        const slot = self.play_config.restore_slot orelse return;
        if (save_states.states.get(slot) == null) {
            self.play_config.restore_slot = null;
        }
    }

    // Returns false and ends playing when the restore before the first input failed.
    fn checkRestore(self: *Self, mode: *const Mode.Play, save_states: *const core.SaveStates(.{})) bool {
        const requested = switch (mode.restore) {
            .none, .pending => return true,
            .requested => |requested| requested,
        };
        var failure: core.OperationFailure = switch (save_states.getOperationStatus(requested.operation_id)) {
            .in_progress, .succeeded => return true,
            .failed => |failure| failure.*,
            .expired => block: {
                var error_context = @TypeOf(sdk.misc.error_context){};
                error_context.new("The outcome of the restore is no longer available.", .{});
                break :block .{ .err = error.OperationExpired, .error_context = error_context };
            },
        };
        std.log.info("Stopped playing tool assisted inputs because restoring {s} failed.", .{requested.slot.getName()});
        failure.error_context.append("Failed to restore {t} before playing.", .{requested.slot});
        self.recent_operations.finish(mode.operation_id, .{ .failed = failure });
        self.mode = .idle;
        return false;
    }

    // Uses its own error context, because ending is not caused by an error on this thread.
    fn endPlaying(self: *Self, err: anyerror, comptime format: []const u8, args: anytype) void {
        const mode = switch (self.mode) {
            .idle => return,
            .play => |*mode| mode,
        };
        var error_context = @TypeOf(sdk.misc.error_context){};
        error_context.new(format, args);
        self.recent_operations.finish(mode.operation_id, .{ .failed = .{ .err = err, .error_context = error_context } });
        self.mode = .idle;
    }

    fn getStartIndex(self: *const Self, selection: *const core.TaiEditor.Selection) usize {
        return switch (self.play_config.range) {
            .sequence => 0,
            .selection => selection.getMinIndex(),
        };
    }

    fn getEndIndex(self: *const Self, selection: *const core.TaiEditor.Selection) usize {
        return switch (self.play_config.range) {
            .sequence => self.sequence.items.len,
            .selection => @min(selection.getMaxIndex() + 1, self.sequence.items.len),
        };
    }

    fn isPlayerEnabled(self: *const Self, player_id: model.PlayerId, selection: *const core.TaiEditor.Selection) bool {
        return switch (self.play_config.range) {
            .sequence => switch (player_id) {
                .player_1 => self.play_config.enable_player_1,
                .player_2 => self.play_config.enable_player_2,
            },
            .selection => selection.isPlayerIdInside(player_id),
        };
    }

    fn isAllowed(source_maybe: ?model.Source, is_online: ?bool) bool {
        const source = source_maybe orelse return false;
        return switch (source) {
            .practice, .replay_playback => true,
            .live_game => is_online == false,
            .replay_loading => false,
        };
    }
};

const testing = std.testing;

test "should not override inputs when idle" {
    var input_override = game.InputOverride{};
    var input = ToolAssistedInput.init(testing.allocator);
    defer input.deinit();
    var save_states = core.SaveStates(.{}).init(testing.allocator);
    defer save_states.deinit();
    const selection = core.TaiEditor.Selection.initial;

    input.processFrame(&input_override, .practice, false, &save_states, &selection);
    try testing.expectEqual(null, input_override.player_1);
    try testing.expectEqual(null, input_override.player_2);
}

test "should override inputs with input sequence when put in play mode" {
    var input_override = game.InputOverride{};
    var input = ToolAssistedInput.init(testing.allocator);
    defer input.deinit();
    var save_states = core.SaveStates(.{}).init(testing.allocator);
    defer save_states.deinit();
    const selection = core.TaiEditor.Selection.initial;

    try input.sequence.append(input.allocator, .{
        .player_1 = .{ .button_1 = true },
        .player_2 = .{ .button_2 = true },
    });
    try input.sequence.append(input.allocator, .{
        .player_1 = .{ .button_3 = true },
        .player_2 = .{ .button_4 = true },
    });

    _ = try input.play(&selection);

    input.processFrame(&input_override, .practice, false, &save_states, &selection);
    try testing.expect(input_override.player_1 != null);
    try testing.expect(input_override.player_2 != null);
    try testing.expectEqual(model.Input{}, input_override.player_1.?.previous_input);
    try testing.expectEqual(model.Input{}, input_override.player_2.?.previous_input);
    try testing.expectEqual(model.Input{ .button_1 = true }, input_override.player_1.?.current_input);
    try testing.expectEqual(model.Input{ .button_2 = true }, input_override.player_2.?.current_input);

    input.processFrame(&input_override, .practice, false, &save_states, &selection);
    try testing.expect(input_override.player_1 != null);
    try testing.expect(input_override.player_2 != null);
    try testing.expectEqual(model.Input{ .button_1 = true }, input_override.player_1.?.previous_input);
    try testing.expectEqual(model.Input{ .button_2 = true }, input_override.player_2.?.previous_input);
    try testing.expectEqual(model.Input{ .button_3 = true }, input_override.player_1.?.current_input);
    try testing.expectEqual(model.Input{ .button_4 = true }, input_override.player_2.?.current_input);

    input.processFrame(&input_override, .practice, false, &save_states, &selection);
    try testing.expectEqual(null, input_override.player_1);
    try testing.expectEqual(null, input_override.player_2);
}

test "should not override inputs when frame is captured from a disallowed source" {
    var input_override = game.InputOverride{};
    var input = ToolAssistedInput.init(testing.allocator);
    defer input.deinit();
    var save_states = core.SaveStates(.{}).init(testing.allocator);
    defer save_states.deinit();
    const selection = core.TaiEditor.Selection.initial;

    try input.sequence.append(input.allocator, .{
        .player_1 = .{ .button_1 = true },
        .player_2 = .{ .button_2 = true },
    });
    try input.sequence.append(input.allocator, .{
        .player_1 = .{ .button_3 = true },
        .player_2 = .{ .button_4 = true },
    });

    _ = try input.play(&selection);
    input.processFrame(&input_override, null, false, &save_states, &selection);
    try testing.expectEqual(null, input_override.player_1);
    try testing.expectEqual(null, input_override.player_2);

    _ = try input.play(&selection);
    input.processFrame(&input_override, .live_game, true, &save_states, &selection);
    try testing.expectEqual(null, input_override.player_1);
    try testing.expectEqual(null, input_override.player_2);

    _ = try input.play(&selection);
    input.processFrame(&input_override, .live_game, null, &save_states, &selection);
    try testing.expectEqual(null, input_override.player_1);
    try testing.expectEqual(null, input_override.player_2);

    _ = try input.play(&selection);
    input.processFrame(&input_override, .replay_loading, false, &save_states, &selection);
    try testing.expectEqual(null, input_override.player_1);
    try testing.expectEqual(null, input_override.player_2);
}

test "should override inputs in an offline live game" {
    var input_override = game.InputOverride{};
    var input = ToolAssistedInput.init(testing.allocator);
    defer input.deinit();
    var save_states = core.SaveStates(.{}).init(testing.allocator);
    defer save_states.deinit();
    const selection = core.TaiEditor.Selection.initial;

    try input.sequence.append(input.allocator, .{
        .player_1 = .{ .button_1 = true },
        .player_2 = .{ .button_2 = true },
    });

    _ = try input.play(&selection);
    input.processFrame(&input_override, .live_game, false, &save_states, &selection);
    try testing.expectEqual(model.Input{ .button_1 = true }, input_override.player_1.?.current_input);
    try testing.expectEqual(model.Input{ .button_2 = true }, input_override.player_2.?.current_input);
}

test "should stop overriding inputs when play mode is stopped" {
    var input_override = game.InputOverride{};
    var input = ToolAssistedInput.init(testing.allocator);
    defer input.deinit();
    var save_states = core.SaveStates(.{}).init(testing.allocator);
    defer save_states.deinit();
    const selection = core.TaiEditor.Selection.initial;

    try input.sequence.append(input.allocator, .{
        .player_1 = .{ .button_1 = true },
        .player_2 = .{ .button_2 = true },
    });
    try input.sequence.append(input.allocator, .{
        .player_1 = .{ .button_3 = true },
        .player_2 = .{ .button_4 = true },
    });

    _ = try input.play(&selection);

    input.processFrame(&input_override, .practice, false, &save_states, &selection);
    try testing.expect(input_override.player_1 != null);
    try testing.expect(input_override.player_2 != null);
    try testing.expectEqual(model.Input{}, input_override.player_1.?.previous_input);
    try testing.expectEqual(model.Input{}, input_override.player_2.?.previous_input);
    try testing.expectEqual(model.Input{ .button_1 = true }, input_override.player_1.?.current_input);
    try testing.expectEqual(model.Input{ .button_2 = true }, input_override.player_2.?.current_input);

    input.stop();

    input.processFrame(&input_override, .practice, false, &save_states, &selection);
    try testing.expectEqual(null, input_override.player_1);
    try testing.expectEqual(null, input_override.player_2);
}

test "should override inputs with the rows of the selection when the range is the selection" {
    var input_override = game.InputOverride{};
    var input = ToolAssistedInput.init(testing.allocator);
    defer input.deinit();
    var save_states = core.SaveStates(.{}).init(testing.allocator);
    defer save_states.deinit();
    const selection = core.TaiEditor.Selection{
        .start = .{ .player_id = .player_1, .index = 1 },
        .end = .{ .player_id = .player_2, .index = 2 },
    };

    try input.sequence.append(input.allocator, .{
        .player_1 = .{ .button_1 = true },
        .player_2 = .{ .button_2 = true },
    });
    try input.sequence.append(input.allocator, .{
        .player_1 = .{ .button_3 = true },
        .player_2 = .{ .button_4 = true },
    });
    try input.sequence.append(input.allocator, .{
        .player_1 = .{ .up = true },
        .player_2 = .{ .down = true },
    });
    try input.sequence.append(input.allocator, .{
        .player_1 = .{ .forward = true },
        .player_2 = .{ .back = true },
    });

    input.play_config.range = .selection;
    _ = try input.play(&selection);

    input.processFrame(&input_override, .practice, false, &save_states, &selection);
    try testing.expect(input_override.player_1 != null);
    try testing.expect(input_override.player_2 != null);
    try testing.expectEqual(model.Input{ .button_1 = true }, input_override.player_1.?.previous_input);
    try testing.expectEqual(model.Input{ .button_2 = true }, input_override.player_2.?.previous_input);
    try testing.expectEqual(model.Input{ .button_3 = true }, input_override.player_1.?.current_input);
    try testing.expectEqual(model.Input{ .button_4 = true }, input_override.player_2.?.current_input);

    input.processFrame(&input_override, .practice, false, &save_states, &selection);
    try testing.expect(input_override.player_1 != null);
    try testing.expect(input_override.player_2 != null);
    try testing.expectEqual(model.Input{ .button_3 = true }, input_override.player_1.?.previous_input);
    try testing.expectEqual(model.Input{ .button_4 = true }, input_override.player_2.?.previous_input);
    try testing.expectEqual(model.Input{ .up = true }, input_override.player_1.?.current_input);
    try testing.expectEqual(model.Input{ .down = true }, input_override.player_2.?.current_input);

    input.processFrame(&input_override, .practice, false, &save_states, &selection);
    try testing.expectEqual(null, input_override.player_1);
    try testing.expectEqual(null, input_override.player_2);
}

test "should override inputs only for enabled players when enable player values are used" {
    var input_override = game.InputOverride{};
    var input = ToolAssistedInput.init(testing.allocator);
    defer input.deinit();
    var save_states = core.SaveStates(.{}).init(testing.allocator);
    defer save_states.deinit();
    const selection = core.TaiEditor.Selection.initial;

    try input.sequence.append(input.allocator, .{
        .player_1 = .{ .button_1 = true },
        .player_2 = .{ .button_2 = true },
    });
    try input.sequence.append(input.allocator, .{
        .player_1 = .{ .button_3 = true },
        .player_2 = .{ .button_4 = true },
    });

    input.processFrame(&input_override, .practice, false, &save_states, &selection);
    try testing.expectEqual(null, input_override.player_1);
    try testing.expectEqual(null, input_override.player_2);

    input.play_config.enable_player_1 = true;
    input.play_config.enable_player_2 = false;
    _ = try input.play(&selection);

    input.processFrame(&input_override, .practice, false, &save_states, &selection);
    try testing.expect(input_override.player_1 != null);
    try testing.expectEqual(null, input_override.player_2);
    try testing.expectEqual(model.Input{}, input_override.player_1.?.previous_input);
    try testing.expectEqual(model.Input{ .button_1 = true }, input_override.player_1.?.current_input);

    input.processFrame(&input_override, .practice, false, &save_states, &selection);
    try testing.expect(input_override.player_1 != null);
    try testing.expectEqual(null, input_override.player_2);
    try testing.expectEqual(model.Input{ .button_1 = true }, input_override.player_1.?.previous_input);
    try testing.expectEqual(model.Input{ .button_3 = true }, input_override.player_1.?.current_input);

    input.processFrame(&input_override, .practice, false, &save_states, &selection);
    try testing.expectEqual(null, input_override.player_1);
    try testing.expectEqual(null, input_override.player_2);

    input.play_config.enable_player_1 = false;
    input.play_config.enable_player_2 = true;
    _ = try input.play(&selection);

    input.processFrame(&input_override, .practice, false, &save_states, &selection);
    try testing.expectEqual(null, input_override.player_1);
    try testing.expect(input_override.player_2 != null);
    try testing.expectEqual(model.Input{}, input_override.player_2.?.previous_input);
    try testing.expectEqual(model.Input{ .button_2 = true }, input_override.player_2.?.current_input);

    input.processFrame(&input_override, .practice, false, &save_states, &selection);
    try testing.expectEqual(null, input_override.player_1);
    try testing.expect(input_override.player_2 != null);
    try testing.expectEqual(model.Input{ .button_2 = true }, input_override.player_2.?.previous_input);
    try testing.expectEqual(model.Input{ .button_4 = true }, input_override.player_2.?.current_input);

    input.processFrame(&input_override, .practice, false, &save_states, &selection);
    try testing.expectEqual(null, input_override.player_1);
    try testing.expectEqual(null, input_override.player_2);
}

test "should repeat the input sequence until stopped when repeat is set to true" {
    var input_override = game.InputOverride{};
    var input = ToolAssistedInput.init(testing.allocator);
    defer input.deinit();
    var save_states = core.SaveStates(.{}).init(testing.allocator);
    defer save_states.deinit();
    const selection = core.TaiEditor.Selection.initial;

    try input.sequence.append(input.allocator, .{
        .player_1 = .{ .button_1 = true },
        .player_2 = .{ .button_2 = true },
    });
    try input.sequence.append(input.allocator, .{
        .player_1 = .{ .button_3 = true },
        .player_2 = .{ .button_4 = true },
    });

    input.play_config.repeat = true;
    _ = try input.play(&selection);

    input.processFrame(&input_override, .practice, false, &save_states, &selection);
    try testing.expect(input_override.player_1 != null);
    try testing.expect(input_override.player_2 != null);
    try testing.expectEqual(model.Input{}, input_override.player_1.?.previous_input);
    try testing.expectEqual(model.Input{}, input_override.player_2.?.previous_input);
    try testing.expectEqual(model.Input{ .button_1 = true }, input_override.player_1.?.current_input);
    try testing.expectEqual(model.Input{ .button_2 = true }, input_override.player_2.?.current_input);

    input.processFrame(&input_override, .practice, false, &save_states, &selection);
    try testing.expect(input_override.player_1 != null);
    try testing.expect(input_override.player_2 != null);
    try testing.expectEqual(model.Input{ .button_1 = true }, input_override.player_1.?.previous_input);
    try testing.expectEqual(model.Input{ .button_2 = true }, input_override.player_2.?.previous_input);
    try testing.expectEqual(model.Input{ .button_3 = true }, input_override.player_1.?.current_input);
    try testing.expectEqual(model.Input{ .button_4 = true }, input_override.player_2.?.current_input);

    input.processFrame(&input_override, .practice, false, &save_states, &selection);
    try testing.expectEqual(model.Input{}, input_override.player_1.?.previous_input);
    try testing.expectEqual(model.Input{}, input_override.player_2.?.previous_input);
    try testing.expectEqual(model.Input{ .button_1 = true }, input_override.player_1.?.current_input);
    try testing.expectEqual(model.Input{ .button_2 = true }, input_override.player_2.?.current_input);

    input.stop();

    input.processFrame(&input_override, .practice, false, &save_states, &selection);
    try testing.expectEqual(null, input_override.player_1);
    try testing.expectEqual(null, input_override.player_2);
}

test "should request restoring the restore slot together with the first input when put in play mode" {
    var input_override = game.InputOverride{};
    var input = ToolAssistedInput.init(testing.allocator);
    defer input.deinit();
    var save_states = core.SaveStates(.{}).init(testing.allocator);
    defer save_states.deinit();
    const selection = core.TaiEditor.Selection.initial;
    save_states.states.set(.slot_3, .{ .snapshot = .{ .id = 0, .frame_pipeline = .{}, .previous_frame_pipeline = .{} } });

    try input.sequence.append(input.allocator, .{ .player_1 = .{ .button_1 = true } });
    try input.sequence.append(input.allocator, .{ .player_1 = .{ .button_2 = true } });

    input.play_config.restore_slot = .slot_3;
    _ = try input.play(&selection);
    try testing.expectEqual(null, save_states.getPendingRequest());

    input.processFrame(&input_override, .practice, false, &save_states, &selection);
    try testing.expectEqual(model.Input{ .button_1 = true }, input_override.player_1.?.current_input);
    try testing.expectEqual(
        core.SaveStateRequest{ .slot = .slot_3, .action = .restore },
        save_states.getPendingRequest(),
    );

    // Simulates the game restoring the save state, because the game's snapshots are not available in tests.
    save_states.pending = null;
    save_states.recent_operations.finish(0, .succeeded);
    input.processFrame(&input_override, .practice, false, &save_states, &selection);
    try testing.expectEqual(model.Input{ .button_2 = true }, input_override.player_1.?.current_input);
    try testing.expectEqual(null, save_states.getPendingRequest());
}

test "should request restoring the restore slot only once when repeating" {
    var input_override = game.InputOverride{};
    var input = ToolAssistedInput.init(testing.allocator);
    defer input.deinit();
    var save_states = core.SaveStates(.{}).init(testing.allocator);
    defer save_states.deinit();
    const selection = core.TaiEditor.Selection.initial;
    save_states.states.set(.slot_1, .{ .snapshot = .{ .id = 0, .frame_pipeline = .{}, .previous_frame_pipeline = .{} } });

    try input.sequence.append(input.allocator, .{ .player_1 = .{ .button_1 = true } });

    input.play_config.restore_slot = .slot_1;
    input.play_config.repeat = true;
    _ = try input.play(&selection);

    input.processFrame(&input_override, .practice, false, &save_states, &selection);
    try testing.expectEqual(
        core.SaveStateRequest{ .slot = .slot_1, .action = .restore },
        save_states.getPendingRequest(),
    );

    // Simulates the game restoring the save state, because the game's snapshots are not available in tests.
    save_states.pending = null;
    save_states.recent_operations.finish(0, .succeeded);
    input.processFrame(&input_override, .practice, false, &save_states, &selection);
    try testing.expectEqual(model.Input{ .button_1 = true }, input_override.player_1.?.current_input);
    try testing.expectEqual(null, save_states.getPendingRequest());
}

test "should stop playing with the failure of the restore when restoring the restore slot fails" {
    var input_override = game.InputOverride{};
    var input = ToolAssistedInput.init(testing.allocator);
    defer input.deinit();
    var save_states = core.SaveStates(.{}).init(testing.allocator);
    defer save_states.deinit();
    const selection = core.TaiEditor.Selection.initial;
    const battle_generation: u64 = 0;
    const game_memory = game.Memory(.t8).testingInit(.{ .battle_generation = &battle_generation });

    try input.sequence.append(input.allocator, .{ .player_1 = .{ .button_1 = true } });
    try input.sequence.append(input.allocator, .{ .player_1 = .{ .button_2 = true } });

    input.play_config.restore_slot = .slot_7;
    const id = try input.play(&selection);

    input.processFrame(&input_override, .practice, false, &save_states, &selection);
    try testing.expectEqual(model.Input{ .button_1 = true }, input_override.player_1.?.current_input);
    _ = save_states.beforeTick(&game_memory, .practice, false, &.{}, &.{});
    input.processFrame(&input_override, .practice, false, &save_states, &selection);
    try testing.expectEqual(null, input_override.player_1);
    try testing.expect(input.mode == .idle);

    const failure = switch (input.getOperationStatus(id)) {
        .failed => |failure| failure,
        else => return error.TestUnexpectedResult,
    };
    try testing.expectEqual(error.EmptySlot, failure.err);
    const message = try testing.allocator.print("{f}", .{failure.error_context});
    defer testing.allocator.free(message);
    try testing.expectEqualStrings(
        \\1) Failed to restore slot_7 before playing.
        \\2) Failed to restore the state from slot_7.
        \\3) Save state slot_7 is empty.
        \\
    , message);
    sdk.misc.error_context.clear();
}

test "should request fast simulation until the frame after the last input only once when playing with fast simulation" {
    var input_override = game.InputOverride{};
    var input = ToolAssistedInput.init(testing.allocator);
    defer input.deinit();
    var save_states = core.SaveStates(.{}).init(testing.allocator);
    defer save_states.deinit();
    const selection = core.TaiEditor.Selection{
        .start = .{ .player_id = .player_1, .index = 1 },
        .end = .{ .player_id = .player_2, .index = 2 },
    };

    try input.sequence.append(input.allocator, .{ .player_1 = .{ .button_1 = true } });
    try input.sequence.append(input.allocator, .{ .player_1 = .{ .button_2 = true } });
    try input.sequence.append(input.allocator, .{ .player_1 = .{ .button_3 = true } });
    try input.sequence.append(input.allocator, .{ .player_1 = .{ .button_4 = true } });

    try testing.expectEqual(null, input.takeFastSimulationRequest(&selection));

    input.play_config.fast_simulation = false;
    _ = try input.play(&selection);
    try testing.expectEqual(null, input.takeFastSimulationRequest(&selection));
    input.stop();

    input.play_config.fast_simulation = true;
    input.play_config.range = .selection;
    _ = try input.play(&selection);
    try testing.expectEqual(3, input.takeFastSimulationRequest(&selection));
    try testing.expectEqual(null, input.takeFastSimulationRequest(&selection));
    input.stop();

    _ = try input.play(&selection);
    input.processFrame(&input_override, .practice, false, &save_states, &selection);
    try testing.expectEqual(2, input.takeFastSimulationRequest(&selection));
}

test "should override inputs only for the players of the selection when the range is the selection" {
    var input_override = game.InputOverride{};
    var input = ToolAssistedInput.init(testing.allocator);
    defer input.deinit();
    var save_states = core.SaveStates(.{}).init(testing.allocator);
    defer save_states.deinit();
    const selection = core.TaiEditor.Selection{
        .start = .{ .player_id = .player_2, .index = 0 },
        .end = .{ .player_id = .player_2, .index = 0 },
    };

    try input.sequence.append(input.allocator, .{
        .player_1 = .{ .button_1 = true },
        .player_2 = .{ .button_2 = true },
    });

    input.play_config.enable_player_1 = true;
    input.play_config.enable_player_2 = false;
    input.play_config.range = .selection;
    _ = try input.play(&selection);

    input.processFrame(&input_override, .practice, false, &save_states, &selection);
    try testing.expectEqual(null, input_override.player_1);
    try testing.expectEqual(model.Input{ .button_2 = true }, input_override.player_2.?.current_input);
}

test "should follow changes of the selection while playing when the range is the selection" {
    var input_override = game.InputOverride{};
    var input = ToolAssistedInput.init(testing.allocator);
    defer input.deinit();
    var save_states = core.SaveStates(.{}).init(testing.allocator);
    defer save_states.deinit();
    var selection = core.TaiEditor.Selection{
        .start = .{ .player_id = .player_1, .index = 0 },
        .end = .{ .player_id = .player_1, .index = 0 },
    };

    try input.sequence.append(input.allocator, .{ .player_1 = .{ .button_1 = true } });
    try input.sequence.append(input.allocator, .{ .player_1 = .{ .button_2 = true } });
    try input.sequence.append(input.allocator, .{ .player_1 = .{ .button_3 = true } });

    input.play_config.range = .selection;
    input.play_config.repeat = true;
    _ = try input.play(&selection);

    input.processFrame(&input_override, .practice, false, &save_states, &selection);
    try testing.expectEqual(model.Input{ .button_1 = true }, input_override.player_1.?.current_input);
    input.processFrame(&input_override, .practice, false, &save_states, &selection);
    try testing.expectEqual(model.Input{ .button_1 = true }, input_override.player_1.?.current_input);

    selection = .{
        .start = .{ .player_id = .player_1, .index = 2 },
        .end = .{ .player_id = .player_1, .index = 2 },
    };
    input.processFrame(&input_override, .practice, false, &save_states, &selection);
    try testing.expectEqual(model.Input{ .button_2 = true }, input_override.player_1.?.current_input);
    input.processFrame(&input_override, .practice, false, &save_states, &selection);
    try testing.expectEqual(model.Input{ .button_3 = true }, input_override.player_1.?.current_input);
    input.processFrame(&input_override, .practice, false, &save_states, &selection);
    try testing.expectEqual(model.Input{ .button_3 = true }, input_override.player_1.?.current_input);
}

test "clearRestoreSlotWhenEmpty should clear the restore slot only when its save state is empty" {
    var input = ToolAssistedInput.init(testing.allocator);
    defer input.deinit();
    var save_states = core.SaveStates(.{}).init(testing.allocator);
    defer save_states.deinit();
    save_states.states.set(.slot_9, .{ .snapshot = .{ .id = 0, .frame_pipeline = .{}, .previous_frame_pipeline = .{} } });

    input.play_config.restore_slot = .slot_9;
    input.clearRestoreSlotWhenEmpty(&save_states);
    try testing.expectEqual(.slot_9, input.play_config.restore_slot);

    save_states.clearSlot(.slot_9);
    input.clearRestoreSlotWhenEmpty(&save_states);
    try testing.expectEqual(null, input.play_config.restore_slot);
}

test "play should fail without playing when the sequence is empty" {
    var input = ToolAssistedInput.init(testing.allocator);
    defer input.deinit();
    defer sdk.misc.error_context.clear();

    try testing.expectError(error.EmptySequence, input.play(&.initial));
    try testing.expect(input.mode == .idle);
    const message = try testing.allocator.print("{f}", .{sdk.misc.error_context});
    defer testing.allocator.free(message);
    try testing.expectEqualStrings("1) There are no inputs to play.\n", message);
}

test "getOperationStatus should return in progress while playing and succeeded after the last input" {
    var input_override = game.InputOverride{};
    var input = ToolAssistedInput.init(testing.allocator);
    defer input.deinit();
    var save_states = core.SaveStates(.{}).init(testing.allocator);
    defer save_states.deinit();
    const selection = core.TaiEditor.Selection.initial;

    try input.sequence.append(input.allocator, .{ .player_1 = .{ .button_1 = true } });
    const id = try input.play(&selection);
    try testing.expectEqual(.in_progress, input.getOperationStatus(id));
    input.processFrame(&input_override, .practice, false, &save_states, &selection);
    try testing.expectEqual(.in_progress, input.getOperationStatus(id));
    input.processFrame(&input_override, .practice, false, &save_states, &selection);
    try testing.expectEqual(.succeeded, input.getOperationStatus(id));
}

test "getOperationStatus should return canceled when stopped and replaced when played again" {
    var input = ToolAssistedInput.init(testing.allocator);
    defer input.deinit();
    try input.sequence.append(input.allocator, .{ .player_1 = .{ .button_1 = true } });

    const stopped_id = try input.play(&.initial);
    input.stop();
    const stopped_failure = switch (input.getOperationStatus(stopped_id)) {
        .failed => |failure| failure,
        else => return error.TestUnexpectedResult,
    };
    try testing.expectEqual(error.Canceled, stopped_failure.err);
    const stopped_message = try testing.allocator.print("{f}", .{stopped_failure.error_context});
    defer testing.allocator.free(stopped_message);
    try testing.expectEqualStrings("1) Playing was stopped.\n", stopped_message);

    const replaced_id = try input.play(&.initial);
    const replacing_id = try input.play(&.initial);
    const replaced_failure = switch (input.getOperationStatus(replaced_id)) {
        .failed => |failure| failure,
        else => return error.TestUnexpectedResult,
    };
    try testing.expectEqual(error.Replaced, replaced_failure.err);
    const replaced_message = try testing.allocator.print("{f}", .{replaced_failure.error_context});
    defer testing.allocator.free(replaced_message);
    try testing.expectEqualStrings("1) Playing was replaced by a new play.\n", replaced_message);
    try testing.expectEqual(.in_progress, input.getOperationStatus(replacing_id));
}

test "getOperationStatus should return not allowed when playing stops because it is not allowed" {
    var input_override = game.InputOverride{};
    var input = ToolAssistedInput.init(testing.allocator);
    defer input.deinit();
    var save_states = core.SaveStates(.{}).init(testing.allocator);
    defer save_states.deinit();
    const selection = core.TaiEditor.Selection.initial;

    try input.sequence.append(input.allocator, .{ .player_1 = .{ .button_1 = true } });
    const id = try input.play(&selection);
    input.processFrame(&input_override, .live_game, true, &save_states, &selection);
    const failure = switch (input.getOperationStatus(id)) {
        .failed => |failure| failure,
        else => return error.TestUnexpectedResult,
    };
    try testing.expectEqual(error.NotAllowed, failure.err);
    const message = try testing.allocator.print("{f}", .{failure.error_context});
    defer testing.allocator.free(message);
    try testing.expectEqualStrings(
        "1) Tool assisted input is only allowed in practice mode, offline matches and replay playback.\n",
        message,
    );
}
