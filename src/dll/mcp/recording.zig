const std = @import("std");
const build_info = @import("build_info");
const sdk = @import("../../sdk/root.zig");
const core = @import("../core/root.zig");
const game = @import("../game/root.zig");
const mcp = @import("root.zig");

pub const get_recording_state = sdk.mcp.Tool(mcp.Context).from(
    .{
        .name = "get_recording_state",
        .title = "Get Recording State",
        .description =
        \\Returns the state of the recording: what is happening to it, its length in frames,
        \\the current frame, the playback speed, its file and whether it has unsaved changes.
        \\Mode live shows the game as it happens, recording appends the frames of the game to the recording,
        \\and the other modes show frames from the recording.
        ,
        .annotations = .query,
    },
    NoArguments,
    RecordingState,
    mcp.gameTool(getRecordingState),
);

pub const start_recording = sdk.mcp.Tool(mcp.Context).from(
    .{
        .name = "start_recording",
        .title = "Start Recording",
        .description =
        \\Starts recording frames of the game.
        \\When the recording is at a frame, new frames are inserted after it. Otherwise they are appended.
        \\Returns the recording state after the change.
        ,
        .annotations = .idempotent_change,
    },
    NoArguments,
    RecordingState,
    mcp.gameTool(startRecording),
);

pub const play_recording = sdk.mcp.Tool(mcp.Context).from(
    .{
        .name = "play_recording",
        .title = "Play Recording",
        .description =
        \\Plays the recording from the current frame, or from the start when there is no current frame.
        \\Fails when the recording is empty. Returns the recording state after the change.
        ,
        .annotations = .idempotent_change,
    },
    NoArguments,
    RecordingState,
    mcp.gameTool(playRecording),
);

pub const pause_recording = sdk.mcp.Tool(mcp.Context).from(
    .{
        .name = "pause_recording",
        .title = "Pause Recording",
        .description =
        \\Pauses the recording at the current frame. When live, pauses at the last frame.
        \\Fails when the recording is empty. Returns the recording state after the change.
        ,
        .annotations = .idempotent_change,
    },
    NoArguments,
    RecordingState,
    mcp.gameTool(pauseRecording),
);

pub const go_live = sdk.mcp.Tool(mcp.Context).from(
    .{
        .name = "go_live",
        .title = "Go Live",
        .description =
        \\Stops recording, playing or pausing and shows the game as it happens. Keeps the recorded frames.
        \\Returns the recording state after the change.
        ,
        .annotations = .idempotent_change,
    },
    NoArguments,
    RecordingState,
    mcp.gameTool(goLive),
);

pub const go_to_frame = sdk.mcp.Tool(mcp.Context).from(
    .{
        .name = "go_to_frame",
        .title = "Go To Frame",
        .description =
        \\Makes the frame with the given zero-based index the current frame of the recording.
        \\Pauses when live or recording, and keeps playing when playing.
        \\Returns the recording state after the change.
        ,
        .annotations = .idempotent_change,
    },
    GoToFrameArguments,
    RecordingState,
    mcp.gameTool(goToFrame),
);

pub const set_playback_speed = sdk.mcp.Tool(mcp.Context).from(
    .{
        .name = "set_playback_speed",
        .title = "Set Playback Speed",
        .description =
        \\Sets the playback speed of the recording, where 1 is real time and negative speeds play backward.
        \\Returns the recording state after the change.
        ,
        .annotations = .idempotent_change,
    },
    SetPlaybackSpeedArguments,
    RecordingState,
    mcp.gameTool(setPlaybackSpeed),
);

pub const clear_recording = sdk.mcp.Tool(mcp.Context).from(
    .{
        .name = "clear_recording",
        .title = "Clear Recording",
        .description =
        \\Deletes all frames of the recording, including unsaved ones, and goes live.
        \\Returns the recording state after the change.
        ,
        .annotations = .{
            .read_only = false,
            .destructive = true,
            .idempotent = true,
            .open_world = false,
        },
    },
    NoArguments,
    RecordingState,
    mcp.gameTool(clearRecording),
);

const NoArguments = struct {};

const GoToFrameArguments = struct {
    frame_index: usize,
};

const SetPlaybackSpeedArguments = struct {
    speed: f32,
};

const RecordingState = struct {
    mode: Mode,
    total_frames: usize,
    current_frame_index: ?usize,
    playback_speed: f32,
    file_path: ?FilePath,
    contains_unsaved_changes: bool,

    const Self = @This();
    const FilePath = sdk.misc.BoundedString(sdk.os.max_file_path_length);
    const Mode = enum {
        live,
        recording,
        paused,
        playing,
        scrubbing,
        loading,
        saving,
    };

    fn fromController(controller: *const core.Controller) Self {
        return .{
            .mode = switch (controller.mode) {
                .live => .live,
                .record => .recording,
                .pause => .paused,
                .playback => .playing,
                .scrub => .scrubbing,
                .load => .loading,
                .save => .saving,
            },
            .total_frames = controller.getTotalFrames(),
            .current_frame_index = controller.getCurrentFrameIndex(),
            .playback_speed = controller.playback_speed,
            .file_path = if (controller.getFilePath()) |path| .fromUntrusted(path) else null,
            .contains_unsaved_changes = controller.contains_unsaved_changes,
        };
    }
};

fn getRecordingState(context: *mcp.GameContext, _: *const NoArguments) anyerror!RecordingState {
    return .fromController(&context.core.controller);
}

fn startRecording(context: *mcp.GameContext, _: *const NoArguments) anyerror!RecordingState {
    const controller = &context.core.controller;
    controller.record();
    return expectMode(controller, .recording, "start recording");
}

fn playRecording(context: *mcp.GameContext, _: *const NoArguments) anyerror!RecordingState {
    const controller = &context.core.controller;
    controller.play();
    return expectMode(controller, .playing, "play the recording");
}

fn pauseRecording(context: *mcp.GameContext, _: *const NoArguments) anyerror!RecordingState {
    const controller = &context.core.controller;
    controller.pause();
    return expectMode(controller, .paused, "pause the recording");
}

fn goLive(context: *mcp.GameContext, _: *const NoArguments) anyerror!RecordingState {
    const controller = &context.core.controller;
    controller.stop();
    return expectMode(controller, .live, "go live");
}

fn goToFrame(context: *mcp.GameContext, arguments: *const GoToFrameArguments) anyerror!RecordingState {
    const controller = &context.core.controller;
    const total_frames = controller.getTotalFrames();
    if (arguments.frame_index >= total_frames) {
        sdk.misc.error_context.new(
            "Frame index {} is out of range. The recording has {} frames.",
            .{ arguments.frame_index, total_frames },
        );
        return error.FrameIndexOutOfRange;
    }
    controller.setCurrentFrameIndex(arguments.frame_index);
    const state = RecordingState.fromController(controller);
    if (state.current_frame_index != arguments.frame_index) {
        sdk.misc.error_context.new(
            "Failed to go to frame {}. Mode is {s} with {} frames.",
            .{ arguments.frame_index, @tagName(state.mode), state.total_frames },
        );
        return error.ActionNotAvailable;
    }
    return state;
}

fn setPlaybackSpeed(context: *mcp.GameContext, arguments: *const SetPlaybackSpeedArguments) anyerror!RecordingState {
    if (!std.math.isFinite(arguments.speed)) {
        sdk.misc.error_context.new("Playback speed {d} is not a finite number.", .{arguments.speed});
        return error.PlaybackSpeedNotFinite;
    }
    const controller = &context.core.controller;
    controller.playback_speed = arguments.speed;
    return .fromController(controller);
}

fn clearRecording(context: *mcp.GameContext, _: *const NoArguments) anyerror!RecordingState {
    const controller = &context.core.controller;
    controller.clear();
    const state = RecordingState.fromController(controller);
    if (state.mode != .live or state.total_frames != 0) {
        sdk.misc.error_context.new(
            "Failed to clear the recording. Mode is {s} with {} frames.",
            .{ @tagName(state.mode), state.total_frames },
        );
        return error.ActionNotAvailable;
    }
    return state;
}

fn expectMode(
    controller: *const core.Controller,
    expected_mode: RecordingState.Mode,
    comptime action: []const u8,
) !RecordingState {
    const state = RecordingState.fromController(controller);
    if (state.mode != expected_mode) {
        sdk.misc.error_context.new(
            "Failed to " ++ action ++ ". Mode is {s} with {} frames.",
            .{ @tagName(state.mode), state.total_frames },
        );
        return error.ActionNotAvailable;
    }
    return state;
}

const testing = std.testing;

test "getRecordingState should return the state of the controller" {
    const game_memory = game.Memory(build_info.game).testingInit(.{});
    var core_instance = core.Core.init(testing.allocator);
    defer core_instance.deinit(null);
    const controller = &core_instance.controller;
    try controller.recording.appendSlice(testing.allocator, &.{ .{}, .{}, .{} });
    controller.setCurrentFrameIndex(1);
    controller.playback_speed = 2;
    controller.file_path = try .fromSlice("recording.irony");
    controller.contains_unsaved_changes = true;
    var context = mcp.GameContext{ .core = &core_instance, .game_memory = &game_memory };
    const state = try getRecordingState(&context, &.{});
    try testing.expectEqual(.paused, state.mode);
    try testing.expectEqual(3, state.total_frames);
    try testing.expectEqual(1, state.current_frame_index);
    try testing.expectEqual(2, state.playback_speed);
    try testing.expectEqualStrings("recording.irony", state.file_path.?.asSlice());
    try testing.expectEqual(true, state.contains_unsaved_changes);
}

test "getRecordingState should return no current frame and no file path when live without a file" {
    const game_memory = game.Memory(build_info.game).testingInit(.{});
    var core_instance = core.Core.init(testing.allocator);
    defer core_instance.deinit(null);
    var context = mcp.GameContext{ .core = &core_instance, .game_memory = &game_memory };
    const state = try getRecordingState(&context, &.{});
    try testing.expectEqual(.live, state.mode);
    try testing.expectEqual(0, state.total_frames);
    try testing.expectEqual(null, state.current_frame_index);
    try testing.expectEqual(null, state.file_path);
}

test "startRecording should start recording" {
    const game_memory = game.Memory(build_info.game).testingInit(.{});
    var core_instance = core.Core.init(testing.allocator);
    defer core_instance.deinit(null);
    var context = mcp.GameContext{ .core = &core_instance, .game_memory = &game_memory };
    const state = try startRecording(&context, &.{});
    try testing.expectEqual(.recording, state.mode);
}

test "playRecording should play the recording when it has frames" {
    const game_memory = game.Memory(build_info.game).testingInit(.{});
    var core_instance = core.Core.init(testing.allocator);
    defer core_instance.deinit(null);
    try core_instance.controller.recording.appendSlice(testing.allocator, &.{ .{}, .{} });
    var context = mcp.GameContext{ .core = &core_instance, .game_memory = &game_memory };
    const state = try playRecording(&context, &.{});
    try testing.expectEqual(.playing, state.mode);
    try testing.expectEqual(0, state.current_frame_index);
}

test "playRecording should fail when the recording is empty" {
    const game_memory = game.Memory(build_info.game).testingInit(.{});
    var core_instance = core.Core.init(testing.allocator);
    defer core_instance.deinit(null);
    var context = mcp.GameContext{ .core = &core_instance, .game_memory = &game_memory };
    defer sdk.misc.error_context.clear();
    try testing.expectError(error.ActionNotAvailable, playRecording(&context, &.{}));
    const message = try testing.allocator.print("{f}", .{sdk.misc.error_context});
    defer testing.allocator.free(message);
    try testing.expectEqualStrings("1) Failed to play the recording. Mode is live with 0 frames.\n", message);
}

test "pauseRecording should pause the recording at the current frame when playing" {
    const game_memory = game.Memory(build_info.game).testingInit(.{});
    var core_instance = core.Core.init(testing.allocator);
    defer core_instance.deinit(null);
    try core_instance.controller.recording.appendSlice(testing.allocator, &.{ .{}, .{}, .{} });
    core_instance.controller.play();
    core_instance.controller.setCurrentFrameIndex(2);
    var context = mcp.GameContext{ .core = &core_instance, .game_memory = &game_memory };
    const state = try pauseRecording(&context, &.{});
    try testing.expectEqual(.paused, state.mode);
    try testing.expectEqual(2, state.current_frame_index);
}

test "pauseRecording should fail when the recording is empty" {
    const game_memory = game.Memory(build_info.game).testingInit(.{});
    var core_instance = core.Core.init(testing.allocator);
    defer core_instance.deinit(null);
    var context = mcp.GameContext{ .core = &core_instance, .game_memory = &game_memory };
    defer sdk.misc.error_context.clear();
    try testing.expectError(error.ActionNotAvailable, pauseRecording(&context, &.{}));
    const message = try testing.allocator.print("{f}", .{sdk.misc.error_context});
    defer testing.allocator.free(message);
    try testing.expectEqualStrings("1) Failed to pause the recording. Mode is live with 0 frames.\n", message);
}

test "goLive should go live and keep the frames" {
    const game_memory = game.Memory(build_info.game).testingInit(.{});
    var core_instance = core.Core.init(testing.allocator);
    defer core_instance.deinit(null);
    try core_instance.controller.recording.appendSlice(testing.allocator, &.{ .{}, .{} });
    core_instance.controller.pause();
    var context = mcp.GameContext{ .core = &core_instance, .game_memory = &game_memory };
    const state = try goLive(&context, &.{});
    try testing.expectEqual(.live, state.mode);
    try testing.expectEqual(2, state.total_frames);
}

test "goToFrame should pause at the frame when live" {
    const game_memory = game.Memory(build_info.game).testingInit(.{});
    var core_instance = core.Core.init(testing.allocator);
    defer core_instance.deinit(null);
    try core_instance.controller.recording.appendSlice(testing.allocator, &.{ .{}, .{}, .{} });
    var context = mcp.GameContext{ .core = &core_instance, .game_memory = &game_memory };
    const state = try goToFrame(&context, &.{ .frame_index = 1 });
    try testing.expectEqual(.paused, state.mode);
    try testing.expectEqual(1, state.current_frame_index);
}

test "goToFrame should fail when the frame index is out of range" {
    const game_memory = game.Memory(build_info.game).testingInit(.{});
    var core_instance = core.Core.init(testing.allocator);
    defer core_instance.deinit(null);
    try core_instance.controller.recording.appendSlice(testing.allocator, &.{ .{}, .{}, .{} });
    var context = mcp.GameContext{ .core = &core_instance, .game_memory = &game_memory };
    defer sdk.misc.error_context.clear();
    try testing.expectError(error.FrameIndexOutOfRange, goToFrame(&context, &.{ .frame_index = 3 }));
    const message = try testing.allocator.print("{f}", .{sdk.misc.error_context});
    defer testing.allocator.free(message);
    try testing.expectEqualStrings("1) Frame index 3 is out of range. The recording has 3 frames.\n", message);
}

test "setPlaybackSpeed should set the playback speed" {
    const game_memory = game.Memory(build_info.game).testingInit(.{});
    var core_instance = core.Core.init(testing.allocator);
    defer core_instance.deinit(null);
    var context = mcp.GameContext{ .core = &core_instance, .game_memory = &game_memory };
    const state = try setPlaybackSpeed(&context, &.{ .speed = 0.5 });
    try testing.expectEqual(0.5, state.playback_speed);
    try testing.expectEqual(0.5, core_instance.controller.playback_speed);
}

test "setPlaybackSpeed should set negative and large playback speeds" {
    const game_memory = game.Memory(build_info.game).testingInit(.{});
    var core_instance = core.Core.init(testing.allocator);
    defer core_instance.deinit(null);
    var context = mcp.GameContext{ .core = &core_instance, .game_memory = &game_memory };
    const negative_state = try setPlaybackSpeed(&context, &.{ .speed = -2 });
    try testing.expectEqual(-2, negative_state.playback_speed);
    const large_state = try setPlaybackSpeed(&context, &.{ .speed = 100 });
    try testing.expectEqual(100, large_state.playback_speed);
}

test "setPlaybackSpeed should fail when the speed is not finite" {
    const game_memory = game.Memory(build_info.game).testingInit(.{});
    var core_instance = core.Core.init(testing.allocator);
    defer core_instance.deinit(null);
    var context = mcp.GameContext{ .core = &core_instance, .game_memory = &game_memory };
    defer sdk.misc.error_context.clear();
    try testing.expectError(error.PlaybackSpeedNotFinite, setPlaybackSpeed(&context, &.{ .speed = std.math.inf(f32) }));
    try testing.expectError(error.PlaybackSpeedNotFinite, setPlaybackSpeed(&context, &.{ .speed = std.math.nan(f32) }));
    const message = try testing.allocator.print("{f}", .{sdk.misc.error_context});
    defer testing.allocator.free(message);
    try testing.expectEqualStrings("1) Playback speed nan is not a finite number.\n", message);
    try testing.expectEqual(1, core_instance.controller.playback_speed);
}

test "clearRecording should delete all frames and go live" {
    const game_memory = game.Memory(build_info.game).testingInit(.{});
    var core_instance = core.Core.init(testing.allocator);
    defer core_instance.deinit(null);
    try core_instance.controller.recording.appendSlice(testing.allocator, &.{ .{}, .{} });
    core_instance.controller.pause();
    var context = mcp.GameContext{ .core = &core_instance, .game_memory = &game_memory };
    const state = try clearRecording(&context, &.{});
    try testing.expectEqual(.live, state.mode);
    try testing.expectEqual(0, state.total_frames);
}
