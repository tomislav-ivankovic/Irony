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
        start_index: usize = 0,
        length: usize = std.math.maxInt(usize),
        enable_player_1: bool = true,
        enable_player_2: bool = true,
        repeat: bool = false,
        fast_simulation: bool = false,
        restore_slot: ?core.SaveStateSlot = null,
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
                const end_index = self.getEndIndex();
                if (mode.current_index >= end_index) {
                    if (config.repeat) {
                        mode.current_index = config.start_index;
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
                input_override.player_1 = switch (config.enable_player_1) {
                    true => .{
                        .previous_input = previous_input.player_1,
                        .current_input = current_input.player_1,
                    },
                    false => null,
                };
                input_override.player_2 = switch (config.enable_player_2) {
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

    pub fn play(self: *Self) void {
        if (self.sequence.items.len == 0) {
            return;
        }
        const config = &self.play_config;
        std.log.info(
            "Playing tool assisted inputs. (start: {}, length: {?}, player 1: {}, player 2: {}, repeat: {}, fast simulation: {}, restore: {s})",
            .{
                config.start_index,
                if (config.length == std.math.maxInt(usize)) null else config.length,
                config.enable_player_1,
                config.enable_player_2,
                config.repeat,
                config.fast_simulation,
                if (config.restore_slot) |slot| slot.getName() else "none",
            },
        );
        self.mode = .{ .play = .{
            .current_index = config.start_index,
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

    // Returns the number of frames to simulate fast, only once after play is called with fast simulation enabled.
    // The frames last until the frame produced by the last input of the sequence. Repeating simulates one pass fast.
    pub fn takeFastSimulationRequest(self: *Self) ?usize {
        const mode = switch (self.mode) {
            .idle => return null,
            .play => |*mode| mode,
        };
        if (!mode.is_fast_simulation_requested) {
            return null;
        }
        mode.is_fast_simulation_requested = false;
        // The next frame applies the input at current_index. The frame after the last input's tick is the result.
        return self.getEndIndex() -| mode.current_index + 1;
    }

    fn getEndIndex(self: *const Self) usize {
        return @min(self.play_config.start_index +| self.play_config.length, self.sequence.items.len);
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

    input.processFrame(&input_override, .practice, false, &save_states);
    try testing.expectEqual(null, input_override.player_1);
    try testing.expectEqual(null, input_override.player_2);
}

test "should override inputs with input sequence when put in play mode" {
    var input_override = game.InputOverride{};
    var input = ToolAssistedInput.init(testing.allocator);
    defer input.deinit();
    var save_states = core.SaveStates(.{}).init(testing.allocator);
    defer save_states.deinit();

    try input.sequence.append(input.allocator, .{
        .player_1 = .{ .button_1 = true },
        .player_2 = .{ .button_2 = true },
    });
    try input.sequence.append(input.allocator, .{
        .player_1 = .{ .button_3 = true },
        .player_2 = .{ .button_4 = true },
    });

    input.play();

    input.processFrame(&input_override, .practice, false, &save_states);
    try testing.expect(input_override.player_1 != null);
    try testing.expect(input_override.player_2 != null);
    try testing.expectEqual(model.Input{}, input_override.player_1.?.previous_input);
    try testing.expectEqual(model.Input{}, input_override.player_2.?.previous_input);
    try testing.expectEqual(model.Input{ .button_1 = true }, input_override.player_1.?.current_input);
    try testing.expectEqual(model.Input{ .button_2 = true }, input_override.player_2.?.current_input);

    input.processFrame(&input_override, .practice, false, &save_states);
    try testing.expect(input_override.player_1 != null);
    try testing.expect(input_override.player_2 != null);
    try testing.expectEqual(model.Input{ .button_1 = true }, input_override.player_1.?.previous_input);
    try testing.expectEqual(model.Input{ .button_2 = true }, input_override.player_2.?.previous_input);
    try testing.expectEqual(model.Input{ .button_3 = true }, input_override.player_1.?.current_input);
    try testing.expectEqual(model.Input{ .button_4 = true }, input_override.player_2.?.current_input);

    input.processFrame(&input_override, .practice, false, &save_states);
    try testing.expectEqual(null, input_override.player_1);
    try testing.expectEqual(null, input_override.player_2);
}

test "should not override inputs when frame is captured from a disallowed source" {
    var input_override = game.InputOverride{};
    var input = ToolAssistedInput.init(testing.allocator);
    defer input.deinit();
    var save_states = core.SaveStates(.{}).init(testing.allocator);
    defer save_states.deinit();

    try input.sequence.append(input.allocator, .{
        .player_1 = .{ .button_1 = true },
        .player_2 = .{ .button_2 = true },
    });
    try input.sequence.append(input.allocator, .{
        .player_1 = .{ .button_3 = true },
        .player_2 = .{ .button_4 = true },
    });

    input.play();
    input.processFrame(&input_override, null, false, &save_states);
    try testing.expectEqual(null, input_override.player_1);
    try testing.expectEqual(null, input_override.player_2);

    input.play();
    input.processFrame(&input_override, .live_game, true, &save_states);
    try testing.expectEqual(null, input_override.player_1);
    try testing.expectEqual(null, input_override.player_2);

    input.play();
    input.processFrame(&input_override, .live_game, null, &save_states);
    try testing.expectEqual(null, input_override.player_1);
    try testing.expectEqual(null, input_override.player_2);

    input.play();
    input.processFrame(&input_override, .replay_loading, false, &save_states);
    try testing.expectEqual(null, input_override.player_1);
    try testing.expectEqual(null, input_override.player_2);
}

test "should override inputs in an offline live game" {
    var input_override = game.InputOverride{};
    var input = ToolAssistedInput.init(testing.allocator);
    defer input.deinit();
    var save_states = core.SaveStates(.{}).init(testing.allocator);
    defer save_states.deinit();

    try input.sequence.append(input.allocator, .{
        .player_1 = .{ .button_1 = true },
        .player_2 = .{ .button_2 = true },
    });

    input.play();
    input.processFrame(&input_override, .live_game, false, &save_states);
    try testing.expectEqual(model.Input{ .button_1 = true }, input_override.player_1.?.current_input);
    try testing.expectEqual(model.Input{ .button_2 = true }, input_override.player_2.?.current_input);
}

test "should stop overriding inputs when play mode is stopped" {
    var input_override = game.InputOverride{};
    var input = ToolAssistedInput.init(testing.allocator);
    defer input.deinit();
    var save_states = core.SaveStates(.{}).init(testing.allocator);
    defer save_states.deinit();

    try input.sequence.append(input.allocator, .{
        .player_1 = .{ .button_1 = true },
        .player_2 = .{ .button_2 = true },
    });
    try input.sequence.append(input.allocator, .{
        .player_1 = .{ .button_3 = true },
        .player_2 = .{ .button_4 = true },
    });

    input.play();

    input.processFrame(&input_override, .practice, false, &save_states);
    try testing.expect(input_override.player_1 != null);
    try testing.expect(input_override.player_2 != null);
    try testing.expectEqual(model.Input{}, input_override.player_1.?.previous_input);
    try testing.expectEqual(model.Input{}, input_override.player_2.?.previous_input);
    try testing.expectEqual(model.Input{ .button_1 = true }, input_override.player_1.?.current_input);
    try testing.expectEqual(model.Input{ .button_2 = true }, input_override.player_2.?.current_input);

    input.stop();

    input.processFrame(&input_override, .practice, false, &save_states);
    try testing.expectEqual(null, input_override.player_1);
    try testing.expectEqual(null, input_override.player_2);
}

test "should override inputs with part of sequence when start index and length are used" {
    var input_override = game.InputOverride{};
    var input = ToolAssistedInput.init(testing.allocator);
    defer input.deinit();
    var save_states = core.SaveStates(.{}).init(testing.allocator);
    defer save_states.deinit();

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

    input.play_config.start_index = 1;
    input.play_config.length = 2;
    input.play();

    input.processFrame(&input_override, .practice, false, &save_states);
    try testing.expect(input_override.player_1 != null);
    try testing.expect(input_override.player_2 != null);
    try testing.expectEqual(model.Input{ .button_1 = true }, input_override.player_1.?.previous_input);
    try testing.expectEqual(model.Input{ .button_2 = true }, input_override.player_2.?.previous_input);
    try testing.expectEqual(model.Input{ .button_3 = true }, input_override.player_1.?.current_input);
    try testing.expectEqual(model.Input{ .button_4 = true }, input_override.player_2.?.current_input);

    input.processFrame(&input_override, .practice, false, &save_states);
    try testing.expect(input_override.player_1 != null);
    try testing.expect(input_override.player_2 != null);
    try testing.expectEqual(model.Input{ .button_3 = true }, input_override.player_1.?.previous_input);
    try testing.expectEqual(model.Input{ .button_4 = true }, input_override.player_2.?.previous_input);
    try testing.expectEqual(model.Input{ .up = true }, input_override.player_1.?.current_input);
    try testing.expectEqual(model.Input{ .down = true }, input_override.player_2.?.current_input);

    input.processFrame(&input_override, .practice, false, &save_states);
    try testing.expectEqual(null, input_override.player_1);
    try testing.expectEqual(null, input_override.player_2);
}

test "should override inputs only for enabled players when enable player values are used" {
    var input_override = game.InputOverride{};
    var input = ToolAssistedInput.init(testing.allocator);
    defer input.deinit();
    var save_states = core.SaveStates(.{}).init(testing.allocator);
    defer save_states.deinit();

    try input.sequence.append(input.allocator, .{
        .player_1 = .{ .button_1 = true },
        .player_2 = .{ .button_2 = true },
    });
    try input.sequence.append(input.allocator, .{
        .player_1 = .{ .button_3 = true },
        .player_2 = .{ .button_4 = true },
    });

    input.processFrame(&input_override, .practice, false, &save_states);
    try testing.expectEqual(null, input_override.player_1);
    try testing.expectEqual(null, input_override.player_2);

    input.play_config.enable_player_1 = true;
    input.play_config.enable_player_2 = false;
    input.play();

    input.processFrame(&input_override, .practice, false, &save_states);
    try testing.expect(input_override.player_1 != null);
    try testing.expectEqual(null, input_override.player_2);
    try testing.expectEqual(model.Input{}, input_override.player_1.?.previous_input);
    try testing.expectEqual(model.Input{ .button_1 = true }, input_override.player_1.?.current_input);

    input.processFrame(&input_override, .practice, false, &save_states);
    try testing.expect(input_override.player_1 != null);
    try testing.expectEqual(null, input_override.player_2);
    try testing.expectEqual(model.Input{ .button_1 = true }, input_override.player_1.?.previous_input);
    try testing.expectEqual(model.Input{ .button_3 = true }, input_override.player_1.?.current_input);

    input.processFrame(&input_override, .practice, false, &save_states);
    try testing.expectEqual(null, input_override.player_1);
    try testing.expectEqual(null, input_override.player_2);

    input.play_config.enable_player_1 = false;
    input.play_config.enable_player_2 = true;
    input.play();

    input.processFrame(&input_override, .practice, false, &save_states);
    try testing.expectEqual(null, input_override.player_1);
    try testing.expect(input_override.player_2 != null);
    try testing.expectEqual(model.Input{}, input_override.player_2.?.previous_input);
    try testing.expectEqual(model.Input{ .button_2 = true }, input_override.player_2.?.current_input);

    input.processFrame(&input_override, .practice, false, &save_states);
    try testing.expectEqual(null, input_override.player_1);
    try testing.expect(input_override.player_2 != null);
    try testing.expectEqual(model.Input{ .button_2 = true }, input_override.player_2.?.previous_input);
    try testing.expectEqual(model.Input{ .button_4 = true }, input_override.player_2.?.current_input);

    input.processFrame(&input_override, .practice, false, &save_states);
    try testing.expectEqual(null, input_override.player_1);
    try testing.expectEqual(null, input_override.player_2);
}

test "should repeat the input sequence until stopped when repeat is set to true" {
    var input_override = game.InputOverride{};
    var input = ToolAssistedInput.init(testing.allocator);
    defer input.deinit();
    var save_states = core.SaveStates(.{}).init(testing.allocator);
    defer save_states.deinit();

    try input.sequence.append(input.allocator, .{
        .player_1 = .{ .button_1 = true },
        .player_2 = .{ .button_2 = true },
    });
    try input.sequence.append(input.allocator, .{
        .player_1 = .{ .button_3 = true },
        .player_2 = .{ .button_4 = true },
    });

    input.play_config.repeat = true;
    input.play();

    input.processFrame(&input_override, .practice, false, &save_states);
    try testing.expect(input_override.player_1 != null);
    try testing.expect(input_override.player_2 != null);
    try testing.expectEqual(model.Input{}, input_override.player_1.?.previous_input);
    try testing.expectEqual(model.Input{}, input_override.player_2.?.previous_input);
    try testing.expectEqual(model.Input{ .button_1 = true }, input_override.player_1.?.current_input);
    try testing.expectEqual(model.Input{ .button_2 = true }, input_override.player_2.?.current_input);

    input.processFrame(&input_override, .practice, false, &save_states);
    try testing.expect(input_override.player_1 != null);
    try testing.expect(input_override.player_2 != null);
    try testing.expectEqual(model.Input{ .button_1 = true }, input_override.player_1.?.previous_input);
    try testing.expectEqual(model.Input{ .button_2 = true }, input_override.player_2.?.previous_input);
    try testing.expectEqual(model.Input{ .button_3 = true }, input_override.player_1.?.current_input);
    try testing.expectEqual(model.Input{ .button_4 = true }, input_override.player_2.?.current_input);

    input.processFrame(&input_override, .practice, false, &save_states);
    try testing.expectEqual(model.Input{}, input_override.player_1.?.previous_input);
    try testing.expectEqual(model.Input{}, input_override.player_2.?.previous_input);
    try testing.expectEqual(model.Input{ .button_1 = true }, input_override.player_1.?.current_input);
    try testing.expectEqual(model.Input{ .button_2 = true }, input_override.player_2.?.current_input);

    input.stop();

    input.processFrame(&input_override, .practice, false, &save_states);
    try testing.expectEqual(null, input_override.player_1);
    try testing.expectEqual(null, input_override.player_2);
}

test "should request restoring the restore slot together with the first input when put in play mode" {
    var input_override = game.InputOverride{};
    var input = ToolAssistedInput.init(testing.allocator);
    defer input.deinit();
    var save_states = core.SaveStates(.{}).init(testing.allocator);
    defer save_states.deinit();
    save_states.states.set(.slot_3, .{ .snapshot = .{ .id = 0, .frame_pipeline = .{}, .previous_frame_pipeline = .{} } });

    try input.sequence.append(input.allocator, .{ .player_1 = .{ .button_1 = true } });
    try input.sequence.append(input.allocator, .{ .player_1 = .{ .button_2 = true } });

    input.play_config.restore_slot = .slot_3;
    input.play();
    try testing.expectEqual(null, save_states.getPendingRequest());

    input.processFrame(&input_override, .practice, false, &save_states);
    try testing.expectEqual(model.Input{ .button_1 = true }, input_override.player_1.?.current_input);
    try testing.expectEqual(
        core.SaveStateRequest{ .slot = .slot_3, .action = .restore },
        save_states.getPendingRequest(),
    );

    save_states.cancelRequest();
    input.processFrame(&input_override, .practice, false, &save_states);
    try testing.expectEqual(model.Input{ .button_2 = true }, input_override.player_1.?.current_input);
    try testing.expectEqual(null, save_states.getPendingRequest());
}

test "should request restoring the restore slot only once when repeating" {
    var input_override = game.InputOverride{};
    var input = ToolAssistedInput.init(testing.allocator);
    defer input.deinit();
    var save_states = core.SaveStates(.{}).init(testing.allocator);
    defer save_states.deinit();
    save_states.states.set(.slot_1, .{ .snapshot = .{ .id = 0, .frame_pipeline = .{}, .previous_frame_pipeline = .{} } });

    try input.sequence.append(input.allocator, .{ .player_1 = .{ .button_1 = true } });

    input.play_config.restore_slot = .slot_1;
    input.play_config.repeat = true;
    input.play();

    input.processFrame(&input_override, .practice, false, &save_states);
    try testing.expectEqual(
        core.SaveStateRequest{ .slot = .slot_1, .action = .restore },
        save_states.getPendingRequest(),
    );

    save_states.cancelRequest();
    input.processFrame(&input_override, .practice, false, &save_states);
    try testing.expectEqual(model.Input{ .button_1 = true }, input_override.player_1.?.current_input);
    try testing.expectEqual(null, save_states.getPendingRequest());
}

test "should not request restoring the restore slot when it is empty" {
    var input_override = game.InputOverride{};
    var input = ToolAssistedInput.init(testing.allocator);
    defer input.deinit();
    var save_states = core.SaveStates(.{}).init(testing.allocator);
    defer save_states.deinit();

    try input.sequence.append(input.allocator, .{ .player_1 = .{ .button_1 = true } });

    input.play_config.restore_slot = .slot_7;
    input.play();

    input.processFrame(&input_override, .practice, false, &save_states);
    try testing.expectEqual(model.Input{ .button_1 = true }, input_override.player_1.?.current_input);
    try testing.expectEqual(null, save_states.getPendingRequest());
}

test "should request fast simulation until the frame after the last input only once when playing with fast simulation" {
    var input_override = game.InputOverride{};
    var input = ToolAssistedInput.init(testing.allocator);
    defer input.deinit();
    var save_states = core.SaveStates(.{}).init(testing.allocator);
    defer save_states.deinit();

    try input.sequence.append(input.allocator, .{ .player_1 = .{ .button_1 = true } });
    try input.sequence.append(input.allocator, .{ .player_1 = .{ .button_2 = true } });
    try input.sequence.append(input.allocator, .{ .player_1 = .{ .button_3 = true } });
    try input.sequence.append(input.allocator, .{ .player_1 = .{ .button_4 = true } });

    try testing.expectEqual(null, input.takeFastSimulationRequest());

    input.play_config.fast_simulation = false;
    input.play();
    try testing.expectEqual(null, input.takeFastSimulationRequest());
    input.stop();

    input.play_config.fast_simulation = true;
    input.play_config.start_index = 1;
    input.play_config.length = 2;
    input.play();
    try testing.expectEqual(3, input.takeFastSimulationRequest());
    try testing.expectEqual(null, input.takeFastSimulationRequest());
    input.stop();

    input.play();
    input.processFrame(&input_override, .practice, false, &save_states);
    try testing.expectEqual(2, input.takeFastSimulationRequest());
}
