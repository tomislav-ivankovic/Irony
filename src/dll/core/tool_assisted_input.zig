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
            current_index: usize,
            restore_slot: ?core.SaveStateSlot,
            is_fast_simulation_requested: bool,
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
        };
    }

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
            }
            input_override.player_1 = null;
            input_override.player_2 = null;
            self.mode = .idle;
            return;
        }
        switch (self.mode) {
            .idle => {
                input_override.player_1 = null;
                input_override.player_2 = null;
            },
            .play => |*mode| {
                const config = &self.play_config;
                const end_index = self.getEndIndex(selection);
                if (mode.current_index >= end_index) {
                    if (config.repeat) {
                        mode.current_index = self.getStartIndex(selection);
                    } else {
                        std.log.info("Finished playing tool assisted inputs.", .{});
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
                if (mode.restore_slot) |slot| {
                    if (save_states.states.get(slot) != null) {
                        std.log.info("Requesting the restore of {s} before the first input.", .{slot.getName()});
                        _ = save_states.request(.{ .slot = slot, .action = .restore });
                    } else {
                        std.log.info("Not restoring {s} before the first input because it is empty.", .{slot.getName()});
                    }
                    mode.restore_slot = null;
                }
                mode.current_index += 1;
            },
        }
    }

    pub fn play(self: *Self, selection: *const core.TaiEditor.Selection) void {
        if (self.sequence.items.len == 0) {
            return;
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
        self.mode = .{ .play = .{
            .current_index = self.getStartIndex(selection),
            .restore_slot = config.restore_slot,
            .is_fast_simulation_requested = config.fast_simulation,
        } };
    }

    pub fn stop(self: *Self) void {
        if (self.mode == .play) {
            std.log.info("Stopped playing tool assisted inputs.", .{});
        }
        self.mode = .idle;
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

    input.play(&selection);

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

    input.play(&selection);
    input.processFrame(&input_override, null, false, &save_states, &selection);
    try testing.expectEqual(null, input_override.player_1);
    try testing.expectEqual(null, input_override.player_2);

    input.play(&selection);
    input.processFrame(&input_override, .live_game, true, &save_states, &selection);
    try testing.expectEqual(null, input_override.player_1);
    try testing.expectEqual(null, input_override.player_2);

    input.play(&selection);
    input.processFrame(&input_override, .live_game, null, &save_states, &selection);
    try testing.expectEqual(null, input_override.player_1);
    try testing.expectEqual(null, input_override.player_2);

    input.play(&selection);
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

    input.play(&selection);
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

    input.play(&selection);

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
    input.play(&selection);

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
    input.play(&selection);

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
    input.play(&selection);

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
    input.play(&selection);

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
    input.play(&selection);
    try testing.expectEqual(null, save_states.getPendingRequest());

    input.processFrame(&input_override, .practice, false, &save_states, &selection);
    try testing.expectEqual(model.Input{ .button_1 = true }, input_override.player_1.?.current_input);
    try testing.expectEqual(
        core.SaveStateRequest{ .slot = .slot_3, .action = .restore },
        save_states.getPendingRequest(),
    );

    save_states.cancelRequest();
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
    input.play(&selection);

    input.processFrame(&input_override, .practice, false, &save_states, &selection);
    try testing.expectEqual(
        core.SaveStateRequest{ .slot = .slot_1, .action = .restore },
        save_states.getPendingRequest(),
    );

    save_states.cancelRequest();
    input.processFrame(&input_override, .practice, false, &save_states, &selection);
    try testing.expectEqual(model.Input{ .button_1 = true }, input_override.player_1.?.current_input);
    try testing.expectEqual(null, save_states.getPendingRequest());
}

test "should not request restoring the restore slot when it is empty" {
    var input_override = game.InputOverride{};
    var input = ToolAssistedInput.init(testing.allocator);
    defer input.deinit();
    var save_states = core.SaveStates(.{}).init(testing.allocator);
    defer save_states.deinit();
    const selection = core.TaiEditor.Selection.initial;

    try input.sequence.append(input.allocator, .{ .player_1 = .{ .button_1 = true } });

    input.play_config.restore_slot = .slot_7;
    input.play(&selection);

    input.processFrame(&input_override, .practice, false, &save_states, &selection);
    try testing.expectEqual(model.Input{ .button_1 = true }, input_override.player_1.?.current_input);
    try testing.expectEqual(null, save_states.getPendingRequest());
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
    input.play(&selection);
    try testing.expectEqual(null, input.takeFastSimulationRequest(&selection));
    input.stop();

    input.play_config.fast_simulation = true;
    input.play_config.range = .selection;
    input.play(&selection);
    try testing.expectEqual(3, input.takeFastSimulationRequest(&selection));
    try testing.expectEqual(null, input.takeFastSimulationRequest(&selection));
    input.stop();

    input.play(&selection);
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
    input.play(&selection);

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
    input.play(&selection);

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
