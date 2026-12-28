const std = @import("std");
const build_info = @import("build_info");
const sdk = @import("../../sdk/root.zig");
const core = @import("../core/root.zig");
const game = @import("../game/root.zig");
const model = @import("../model/root.zig");
const mcp = @import("root.zig");

pub const get_frame = sdk.mcp.Tool(mcp.Context).from(GetFrameArguments, model.Frame, .{
    .metadata = .{
        .name = "get_frame",
        .title = "Get Frame",
        .description =
        \\Returns one frame of the recording, or the current frame when frame_index is omitted.
        \\The current frame is the frame of the game when live, otherwise the frame of the recording that is shown.
        \\A frame contains the game, the match state (match_phase, frames_since_round_start, frames_left_in_round, ...),
        \\the stage (stage_id, walls, floor_gimmicks), the camera and two players (players/0 and players/1)
        \\with their character, animation and move, attack, health, input, position, hurt_cylinders, hit_lines and more.
        \\A whole frame is a few thousand tokens. The output is the frame itself, for example: /players/0/health.
        ,
        .annotations = .query,
        .selectable = true,
    },
    .function = mcp.onMainThread(getFrame),
});

pub const get_frames = sdk.mcp.Tool(mcp.Context).from(GetFramesArguments, FramesOutput, .{
    .metadata = .{
        .name = "get_frames",
        .title = "Get Frames",
        .description =
        \\Returns consecutive frames of the recording in the same format as get_frame, starting at the frame index start,
        \\or at the current frame of the recording when start is omitted. Returns at most limit frames, which defaults
        \\to 60 (one second) and has no maximum. Fewer frames are returned when the recording ends sooner.
        \\Whole frames are about 15 KB each, so select only what is needed for long ranges.
        \\The output contains start and frames, for example: /frames/*/players/0/health.
        ,
        .annotations = .query,
        .selectable = true,
    },
    .function = mcp.onMainThread(getFrames),
    .deinit = deinitFrames,
});

const GetFrameArguments = struct {
    frame_index: ?usize = null,
};

const GetFramesArguments = struct {
    start: ?usize = null,
    limit: usize = 60,
};

const FramesOutput = struct {
    start: usize,
    frames: []const model.Frame,
};

fn getFrame(context: *mcp.GameContext, arguments: *const GetFrameArguments) anyerror!model.Frame {
    const controller = &context.core.controller;
    if (arguments.frame_index) |frame_index| {
        const frame = controller.getFrameAt(frame_index) orelse {
            sdk.misc.error_context.new(
                "Frame index {} is out of range. The recording has {} frames.",
                .{ frame_index, controller.getTotalFrames() },
            );
            return error.FrameIndexOutOfRange;
        };
        return frame.*;
    }
    const frame = controller.getCurrentFrame() orelse {
        sdk.misc.error_context.new("There is no current frame.", .{});
        return error.NoCurrentFrame;
    };
    return frame.*;
}

fn getFrames(context: *mcp.GameContext, arguments: *const GetFramesArguments) anyerror!FramesOutput {
    const controller = &context.core.controller;
    const total_frames = controller.getTotalFrames();
    const start = arguments.start orelse controller.getCurrentFrameIndex() orelse {
        sdk.misc.error_context.new("The recording has no current frame. Set start to read recorded frames.", .{});
        return error.NoCurrentFrame;
    };
    if (start >= total_frames) {
        sdk.misc.error_context.new(
            "Start {} is out of range. The recording has {} frames.",
            .{ start, total_frames },
        );
        return error.FrameIndexOutOfRange;
    }
    const len = @min(arguments.limit, total_frames - start);
    const frames = context.allocator.alloc(model.Frame, len) catch |err| {
        sdk.misc.error_context.new("Failed to allocate memory for {} frames.", .{len});
        return err;
    };
    for (frames, start..) |*frame, index| {
        frame.* = (controller.getFrameAt(index) orelse unreachable).*;
    }
    return .{ .start = start, .frames = frames };
}

fn deinitFrames(context: *mcp.Context, output: *FramesOutput) void {
    context.allocator.free(output.frames);
}

const testing = std.testing;

test "getFrame should return the frame of the recording at the frame index" {
    const game_memory = game.Memory(build_info.game).testingInit(.{});
    var core_instance = core.Core.init(testing.allocator);
    defer core_instance.deinit(null);
    try core_instance.controller.recording.appendSlice(testing.allocator, &.{
        .{ .frames_since_round_start = 10 },
        .{ .frames_since_round_start = 11 },
    });
    var context = mcp.GameContext{
        .io = testing.io,
        .allocator = testing.allocator,
        .core = &core_instance,
        .game_memory = &game_memory,
    };

    const frame = try getFrame(&context, &.{ .frame_index = 1 });

    try testing.expectEqual(11, frame.frames_since_round_start);
}

test "getFrame should return the live frame when live and frame index is omitted" {
    const game_memory = game.Memory(build_info.game).testingInit(.{});
    var core_instance = core.Core.init(testing.allocator);
    defer core_instance.deinit(null);
    core_instance.controller.mode = .{ .live = .{ .current_frame = .{ .frames_since_round_start = 42 } } };
    var context = mcp.GameContext{
        .io = testing.io,
        .allocator = testing.allocator,
        .core = &core_instance,
        .game_memory = &game_memory,
    };

    const frame = try getFrame(&context, &.{ .frame_index = null });

    try testing.expectEqual(42, frame.frames_since_round_start);
}

test "getFrame should return the shown frame of the recording when paused and frame index is omitted" {
    const game_memory = game.Memory(build_info.game).testingInit(.{});
    var core_instance = core.Core.init(testing.allocator);
    defer core_instance.deinit(null);
    try core_instance.controller.recording.appendSlice(testing.allocator, &.{
        .{ .frames_since_round_start = 10 },
        .{ .frames_since_round_start = 11 },
        .{ .frames_since_round_start = 12 },
    });
    core_instance.controller.setCurrentFrameIndex(1);
    var context = mcp.GameContext{
        .io = testing.io,
        .allocator = testing.allocator,
        .core = &core_instance,
        .game_memory = &game_memory,
    };

    const frame = try getFrame(&context, &.{ .frame_index = null });

    try testing.expectEqual(11, frame.frames_since_round_start);
}

test "getFrame should fail when the frame index is out of range" {
    const game_memory = game.Memory(build_info.game).testingInit(.{});
    var core_instance = core.Core.init(testing.allocator);
    defer core_instance.deinit(null);
    try core_instance.controller.recording.appendSlice(testing.allocator, &.{ .{}, .{} });
    var context = mcp.GameContext{
        .io = testing.io,
        .allocator = testing.allocator,
        .core = &core_instance,
        .game_memory = &game_memory,
    };
    defer sdk.misc.error_context.clear();

    try testing.expectError(error.FrameIndexOutOfRange, getFrame(&context, &.{ .frame_index = 2 }));

    const message = try testing.allocator.print("{f}", .{sdk.misc.error_context});
    defer testing.allocator.free(message);
    try testing.expectEqualStrings("1) Frame index 2 is out of range. The recording has 2 frames.\n", message);
}

test "getFrame should fail when there is no current frame" {
    const game_memory = game.Memory(build_info.game).testingInit(.{});
    var core_instance = core.Core.init(testing.allocator);
    defer core_instance.deinit(null);
    var context = mcp.GameContext{
        .io = testing.io,
        .allocator = testing.allocator,
        .core = &core_instance,
        .game_memory = &game_memory,
    };
    defer sdk.misc.error_context.clear();

    try testing.expectError(error.NoCurrentFrame, getFrame(&context, &.{ .frame_index = null }));

    const message = try testing.allocator.print("{f}", .{sdk.misc.error_context});
    defer testing.allocator.free(message);
    try testing.expectEqualStrings("1) There is no current frame.\n", message);
}

test "getFrames should copy at most limit frames starting at start" {
    const game_memory = game.Memory(build_info.game).testingInit(.{});
    var core_instance = core.Core.init(testing.allocator);
    defer core_instance.deinit(null);
    try core_instance.controller.recording.appendSlice(testing.allocator, &.{
        .{ .frames_since_round_start = 10 },
        .{ .frames_since_round_start = 11 },
        .{ .frames_since_round_start = 12 },
        .{ .frames_since_round_start = 13 },
    });
    var context = mcp.GameContext{
        .io = testing.io,
        .allocator = testing.allocator,
        .core = &core_instance,
        .game_memory = &game_memory,
    };

    const output = try getFrames(&context, &.{ .start = 1, .limit = 2 });
    defer testing.allocator.free(output.frames);

    try testing.expectEqual(1, output.start);
    try testing.expectEqual(2, output.frames.len);
    try testing.expectEqual(11, output.frames[0].frames_since_round_start);
    try testing.expectEqual(12, output.frames[1].frames_since_round_start);
}

test "getFrames should copy fewer frames than limit when the recording ends sooner" {
    const game_memory = game.Memory(build_info.game).testingInit(.{});
    var core_instance = core.Core.init(testing.allocator);
    defer core_instance.deinit(null);
    try core_instance.controller.recording.appendSlice(testing.allocator, &.{
        .{ .frames_since_round_start = 10 },
        .{ .frames_since_round_start = 11 },
        .{ .frames_since_round_start = 12 },
    });
    var context = mcp.GameContext{
        .io = testing.io,
        .allocator = testing.allocator,
        .core = &core_instance,
        .game_memory = &game_memory,
    };

    const output = try getFrames(&context, &.{ .start = 2, .limit = 60 });
    defer testing.allocator.free(output.frames);

    try testing.expectEqual(1, output.frames.len);
    try testing.expectEqual(12, output.frames[0].frames_since_round_start);
}

test "getFrames should start at the current frame of the recording when start is omitted" {
    const game_memory = game.Memory(build_info.game).testingInit(.{});
    var core_instance = core.Core.init(testing.allocator);
    defer core_instance.deinit(null);
    try core_instance.controller.recording.appendSlice(testing.allocator, &.{
        .{ .frames_since_round_start = 10 },
        .{ .frames_since_round_start = 11 },
        .{ .frames_since_round_start = 12 },
    });
    core_instance.controller.setCurrentFrameIndex(1);
    var context = mcp.GameContext{
        .io = testing.io,
        .allocator = testing.allocator,
        .core = &core_instance,
        .game_memory = &game_memory,
    };

    const output = try getFrames(&context, &.{ .start = null, .limit = 60 });
    defer testing.allocator.free(output.frames);

    try testing.expectEqual(1, output.start);
    try testing.expectEqual(2, output.frames.len);
    try testing.expectEqual(11, output.frames[0].frames_since_round_start);
}

test "getFrames should fail when start is omitted and the recording has no current frame" {
    const game_memory = game.Memory(build_info.game).testingInit(.{});
    var core_instance = core.Core.init(testing.allocator);
    defer core_instance.deinit(null);
    try core_instance.controller.recording.appendSlice(testing.allocator, &.{ .{}, .{} });
    var context = mcp.GameContext{
        .io = testing.io,
        .allocator = testing.allocator,
        .core = &core_instance,
        .game_memory = &game_memory,
    };
    defer sdk.misc.error_context.clear();

    try testing.expectError(error.NoCurrentFrame, getFrames(&context, &.{ .start = null, .limit = 60 }));

    const message = try testing.allocator.print("{f}", .{sdk.misc.error_context});
    defer testing.allocator.free(message);
    try testing.expectEqualStrings(
        \\1) The recording has no current frame. Set start to read recorded frames.
        \\
    , message);
}

test "getFrames should fail when start is out of range" {
    const game_memory = game.Memory(build_info.game).testingInit(.{});
    var core_instance = core.Core.init(testing.allocator);
    defer core_instance.deinit(null);
    try core_instance.controller.recording.appendSlice(testing.allocator, &.{ .{}, .{} });
    var context = mcp.GameContext{
        .io = testing.io,
        .allocator = testing.allocator,
        .core = &core_instance,
        .game_memory = &game_memory,
    };
    defer sdk.misc.error_context.clear();

    try testing.expectError(error.FrameIndexOutOfRange, getFrames(&context, &.{ .start = 2, .limit = 60 }));

    const message = try testing.allocator.print("{f}", .{sdk.misc.error_context});
    defer testing.allocator.free(message);
    try testing.expectEqualStrings(
        \\1) Start 2 is out of range. The recording has 2 frames.
        \\
    , message);
}

test "deinitFrames should free the frames with the allocator of the context" {
    var queue = mcp.GameQueue.empty;
    var context = mcp.Context{
        .io = testing.io,
        .allocator = testing.allocator,
        .queue = &queue,
    };
    var output = FramesOutput{
        .start = 0,
        .frames = try testing.allocator.dupe(model.Frame, &.{ .{}, .{} }),
    };
    deinitFrames(&context, &output);
}
