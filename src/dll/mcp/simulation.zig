const std = @import("std");
const build_info = @import("build_info");
const sdk = @import("../../sdk/root.zig");
const core = @import("../core/root.zig");
const game = @import("../game/root.zig");
const mcp = @import("root.zig");

pub const get_simulation_state = sdk.mcp.Tool(mcp.Context).from(NoArguments, SimulationState, .{
    .metadata = .{
        .name = "get_simulation_state",
        .title = "Get Simulation State",
        .description =
        \\Returns the state of the game simulation: whether controlling it is allowed, its mode, its speed
        \\and the number of frames left to advance. Mode realtime runs the game normally, paused stops it
        \\and speed runs it at the given speed, where 1 is real time.
        \\Controlling the simulation is allowed in practice, replay playback and offline matches.
        ,
        .annotations = .query,
    },
    .function = mcp.onMainThread(getSimulationState),
});

pub const set_simulation_mode = sdk.mcp.Tool(mcp.Context).from(SetSimulationModeArguments, SimulationState, .{
    .metadata = .{
        .name = "set_simulation_mode",
        .title = "Set Simulation Mode",
        .description =
        \\Sets the mode of the game simulation: realtime, paused or speed. Cancels advancing frames.
        \\When speed is set, it is the speed used in the speed mode, where 1 is real time.
        \\Fails when controlling the simulation is not allowed. Returns the simulation state after the change.
        ,
        .annotations = .idempotent_change,
    },
    .function = mcp.onMainThread(setSimulationMode),
});

pub const advance_simulation = sdk.mcp.Tool(mcp.Context).from(AdvanceSimulationArguments, SimulationState, .{
    .metadata = .{
        .name = "advance_simulation",
        .title = "Advance Simulation",
        .description =
        \\Runs the given number of game frames as fast as possible and then returns to the simulation mode,
        \\for example to step one frame at a time while paused. Waits until advancing ends, which also happens
        \\when the simulation mode changes or controlling the simulation stops being allowed.
        \\Fails when controlling the simulation is not allowed. Returns the simulation state after advancing.
        ,
        .annotations = .{
            .read_only = false,
            .destructive = false,
            .idempotent = false,
            .open_world = false,
        },
    },
    .function = advanceSimulation,
});

const NoArguments = struct {};

const SetSimulationModeArguments = struct {
    mode: core.Simulation.Mode,
    speed: ?f32 = null,
};

const AdvanceSimulationArguments = struct {
    frames: usize,
};

const SimulationState = struct {
    is_allowed: bool,
    mode: core.Simulation.Mode,
    speed: f32,
    frames_left_to_advance: ?usize,

    const Self = @This();

    fn fromSimulation(simulation: *const core.Simulation) Self {
        return .{
            .is_allowed = simulation.is_allowed,
            .mode = simulation.mode,
            .speed = simulation.speed,
            .frames_left_to_advance = if (simulation.advance) |advance| advance.frames_left else null,
        };
    }
};

fn getSimulationState(context: *mcp.GameContext, _: *const NoArguments) anyerror!SimulationState {
    return .fromSimulation(&context.core.simulation);
}

fn setSimulationMode(context: *mcp.GameContext, arguments: *const SetSimulationModeArguments) anyerror!SimulationState {
    const simulation = &context.core.simulation;
    expectAllowed(simulation) catch |err| {
        sdk.misc.error_context.append("Failed to set the simulation mode.", .{});
        return err;
    };
    if (arguments.speed) |speed| {
        if (!std.math.isFinite(speed) or speed <= 0) {
            sdk.misc.error_context.new("Simulation speed {d} is not a positive finite number.", .{speed});
            return error.InvalidSimulationSpeed;
        }
        simulation.speed = speed;
    }
    simulation.setMode(arguments.mode);
    return .fromSimulation(simulation);
}

fn advanceSimulation(context: *mcp.Context, arguments: *const AdvanceSimulationArguments) anyerror!SimulationState {
    mcp.onMainThread(startAdvancing)(context, arguments) catch |err| {
        sdk.misc.error_context.append("Failed to advance the simulation.", .{});
        return err;
    };
    while (true) {
        const state = mcp.onMainThread(getSimulationState)(context, &.{}) catch |err| {
            sdk.misc.error_context.append("Failed to wait for the simulation to advance.", .{});
            return err;
        };
        if (state.frames_left_to_advance == null) {
            return state;
        }
    }
}

fn startAdvancing(context: *mcp.GameContext, arguments: *const AdvanceSimulationArguments) anyerror!void {
    const simulation = &context.core.simulation;
    expectAllowed(simulation) catch |err| {
        sdk.misc.error_context.append("Failed to start advancing the simulation.", .{});
        return err;
    };
    if (arguments.frames == 0) {
        sdk.misc.error_context.new("Frames to advance must be at least 1.", .{});
        return error.NoFramesToAdvance;
    }
    simulation.requestAdvance(arguments.frames, .user);
}

fn expectAllowed(simulation: *const core.Simulation) !void {
    if (!simulation.is_allowed) {
        sdk.misc.error_context.new(
            "Controlling the simulation is not allowed here. It is allowed in practice, replay playback and offline matches.",
            .{},
        );
        return error.SimulationControlNotAllowed;
    }
}

const testing = std.testing;

test "getSimulationState should return the state of the simulation" {
    const game_memory = game.Memory(build_info.game).testingInit(.{});
    var core_instance = core.Core.init(testing.allocator);
    defer core_instance.deinit(null);
    core_instance.simulation.update(.practice, false);
    core_instance.simulation.setMode(.paused);
    core_instance.simulation.requestAdvance(3, .user);
    var context = mcp.GameContext{
        .io = testing.io,
        .allocator = testing.allocator,
        .core = &core_instance,
        .game_memory = &game_memory,
    };
    try testing.expectEqual(SimulationState{
        .is_allowed = true,
        .mode = .paused,
        .speed = 0.5,
        .frames_left_to_advance = 3,
    }, try getSimulationState(&context, &.{}));
}

test "setSimulationMode should set the mode and the speed when given" {
    const game_memory = game.Memory(build_info.game).testingInit(.{});
    var core_instance = core.Core.init(testing.allocator);
    defer core_instance.deinit(null);
    core_instance.simulation.update(.practice, false);
    var context = mcp.GameContext{
        .io = testing.io,
        .allocator = testing.allocator,
        .core = &core_instance,
        .game_memory = &game_memory,
    };

    const paused_state = try setSimulationMode(&context, &.{ .mode = .paused });
    try testing.expectEqual(.paused, paused_state.mode);
    try testing.expectEqual(0.5, paused_state.speed);

    const speed_state = try setSimulationMode(&context, &.{ .mode = .speed, .speed = 8 });
    try testing.expectEqual(.speed, speed_state.mode);
    try testing.expectEqual(8, speed_state.speed);
    try testing.expectEqual(.speed, core_instance.simulation.mode);
    try testing.expectEqual(8, core_instance.simulation.speed);
}

test "setSimulationMode should cancel advancing" {
    const game_memory = game.Memory(build_info.game).testingInit(.{});
    var core_instance = core.Core.init(testing.allocator);
    defer core_instance.deinit(null);
    core_instance.simulation.update(.practice, false);
    core_instance.simulation.requestAdvance(10, .user);
    var context = mcp.GameContext{
        .io = testing.io,
        .allocator = testing.allocator,
        .core = &core_instance,
        .game_memory = &game_memory,
    };
    const state = try setSimulationMode(&context, &.{ .mode = .paused });
    try testing.expectEqual(null, state.frames_left_to_advance);
}

test "setSimulationMode should fail when the speed is not a positive finite number" {
    const game_memory = game.Memory(build_info.game).testingInit(.{});
    var core_instance = core.Core.init(testing.allocator);
    defer core_instance.deinit(null);
    core_instance.simulation.update(.practice, false);
    var context = mcp.GameContext{
        .io = testing.io,
        .allocator = testing.allocator,
        .core = &core_instance,
        .game_memory = &game_memory,
    };
    defer sdk.misc.error_context.clear();
    try testing.expectError(error.InvalidSimulationSpeed, setSimulationMode(&context, &.{ .mode = .speed, .speed = 0 }));
    try testing.expectError(error.InvalidSimulationSpeed, setSimulationMode(&context, &.{ .mode = .speed, .speed = -1 }));
    try testing.expectError(
        error.InvalidSimulationSpeed,
        setSimulationMode(&context, &.{ .mode = .speed, .speed = std.math.inf(f32) }),
    );
    try testing.expectError(
        error.InvalidSimulationSpeed,
        setSimulationMode(&context, &.{ .mode = .speed, .speed = std.math.nan(f32) }),
    );
    const message = try testing.allocator.print("{f}", .{sdk.misc.error_context});
    defer testing.allocator.free(message);
    try testing.expectEqualStrings("1) Simulation speed nan is not a positive finite number.\n", message);
    try testing.expectEqual(.realtime, core_instance.simulation.mode);
    try testing.expectEqual(0.5, core_instance.simulation.speed);
}

test "setSimulationMode should fail when controlling the simulation is not allowed" {
    const game_memory = game.Memory(build_info.game).testingInit(.{});
    var core_instance = core.Core.init(testing.allocator);
    defer core_instance.deinit(null);
    core_instance.simulation.update(.live_game, true);
    var context = mcp.GameContext{
        .io = testing.io,
        .allocator = testing.allocator,
        .core = &core_instance,
        .game_memory = &game_memory,
    };
    defer sdk.misc.error_context.clear();
    try testing.expectError(error.SimulationControlNotAllowed, setSimulationMode(&context, &.{ .mode = .paused }));
    const message = try testing.allocator.print("{f}", .{sdk.misc.error_context});
    defer testing.allocator.free(message);
    try testing.expectEqualStrings(
        \\1) Failed to set the simulation mode.
        \\2) Controlling the simulation is not allowed here. It is allowed in practice, replay playback and offline matches.
        \\
    , message);
    try testing.expectEqual(.realtime, core_instance.simulation.mode);
}

test "startAdvancing should fail when zero frames are requested" {
    const game_memory = game.Memory(build_info.game).testingInit(.{});
    var core_instance = core.Core.init(testing.allocator);
    defer core_instance.deinit(null);
    core_instance.simulation.update(.practice, false);
    var context = mcp.GameContext{
        .io = testing.io,
        .allocator = testing.allocator,
        .core = &core_instance,
        .game_memory = &game_memory,
    };
    defer sdk.misc.error_context.clear();
    try testing.expectError(error.NoFramesToAdvance, startAdvancing(&context, &.{ .frames = 0 }));
    const message = try testing.allocator.print("{f}", .{sdk.misc.error_context});
    defer testing.allocator.free(message);
    try testing.expectEqualStrings("1) Frames to advance must be at least 1.\n", message);
}

test "advanceSimulation should advance the frames and wait until advancing ends" {
    const Functions = struct {
        fn advance(context: *mcp.Context, is_done: *std.atomic.Value(bool)) anyerror!SimulationState {
            defer is_done.store(true, .release);
            return advanceSimulation(context, &.{ .frames = 3 });
        }
    };
    const game_memory = game.Memory(build_info.game).testingInit(.{});
    var core_instance = core.Core.init(testing.allocator);
    defer core_instance.deinit(null);
    core_instance.simulation.update(.practice, false);
    core_instance.simulation.setMode(.paused);
    var game_context = mcp.GameContext{
        .io = testing.io,
        .allocator = testing.allocator,
        .core = &core_instance,
        .game_memory = &game_memory,
    };
    var queue = mcp.GameQueue.empty;
    var context = mcp.Context{ .io = testing.io, .allocator = testing.allocator, .queue = &queue };

    var is_done = std.atomic.Value(bool).init(false);
    var advancing = try testing.io.concurrent(Functions.advance, .{ &context, &is_done });
    var advanced_frames: usize = 0;
    while (!is_done.load(.acquire)) {
        queue.process(testing.io, &game_context);
        if (core_instance.simulation.advance != null) {
            core_instance.simulation.processFrame();
            advanced_frames += 1;
        }
        std.Thread.yield() catch {};
    }
    try testing.expectEqual(SimulationState{
        .is_allowed = true,
        .mode = .paused,
        .speed = 0.5,
        .frames_left_to_advance = null,
    }, try advancing.await(testing.io));
    try testing.expectEqual(3, advanced_frames);
}

test "advanceSimulation should fail when controlling the simulation is not allowed" {
    const Functions = struct {
        fn advance(context: *mcp.Context, message: *std.Io.Writer, is_done: *std.atomic.Value(bool)) !void {
            defer is_done.store(true, .release);
            defer sdk.misc.error_context.clear();
            if (advanceSimulation(context, &.{ .frames = 3 })) |_| {
                return error.TestUnexpectedResult;
            } else |err| {
                try message.print("{s}: {f}", .{ @errorName(err), sdk.misc.error_context });
            }
        }
    };
    const game_memory = game.Memory(build_info.game).testingInit(.{});
    var core_instance = core.Core.init(testing.allocator);
    defer core_instance.deinit(null);
    var game_context = mcp.GameContext{
        .io = testing.io,
        .allocator = testing.allocator,
        .core = &core_instance,
        .game_memory = &game_memory,
    };
    var queue = mcp.GameQueue.empty;
    var context = mcp.Context{ .io = testing.io, .allocator = testing.allocator, .queue = &queue };
    var message = std.Io.Writer.Allocating.init(testing.allocator);
    defer message.deinit();

    var is_done = std.atomic.Value(bool).init(false);
    var advancing = try testing.io.concurrent(Functions.advance, .{ &context, &message.writer, &is_done });
    while (!is_done.load(.acquire)) {
        queue.process(testing.io, &game_context);
        std.Thread.yield() catch {};
    }
    try advancing.await(testing.io);
    try testing.expectEqualStrings(
        \\SimulationControlNotAllowed: 1) Failed to advance the simulation.
        \\2) Failed to start advancing the simulation.
        \\3) Controlling the simulation is not allowed here. It is allowed in practice, replay playback and offline matches.
        \\
    , message.written());
    try testing.expectEqual(null, core_instance.simulation.advance);
}
