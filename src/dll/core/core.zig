const std = @import("std");
const build_info = @import("build_info");
const sdk = @import("../../sdk/root.zig");
const core = @import("../core/root.zig");
const game = @import("../game/root.zig");
const model = @import("../model/root.zig");

pub const Core = struct {
    frame_detector: game.FrameDetector,
    capturer: game.Capturer(build_info.game),
    throw_escape_detector: core.ThrowEscapeDetector(.{
        .one_plus_two_mode = switch (build_info.game) {
            .t7 => .strict,
            .t8 => .forgiving,
        },
    }),
    hit_detector: core.HitDetector,
    move_detector: core.MoveDetector,
    move_measurer: core.MoveMeasurer,
    automation: core.Automation(.{}),
    tool_assisted_input: core.ToolAssistedInput,
    controller: core.Controller,
    tai_recording_coordinator: core.TaiRecordingCoordinator,
    camera_director: core.CameraDirector,
    save_states: core.SaveStates(.{}),
    simulation: core.Simulation,

    const Self = @This();

    pub fn init(allocator: std.mem.Allocator) Self {
        return .{
            .frame_detector = .{},
            .capturer = .{},
            .throw_escape_detector = .{},
            .hit_detector = .{},
            .move_detector = .{},
            .move_measurer = .{},
            .automation = .{},
            .tool_assisted_input = core.ToolAssistedInput.init(allocator),
            .controller = core.Controller.init(allocator),
            .tai_recording_coordinator = .{},
            .camera_director = .{},
            .save_states = core.SaveStates(.{}).init(allocator),
            .simulation = .{},
        };
    }

    pub fn deinit(self: *Self) void {
        self.save_states.deinit();
        self.controller.deinit();
        self.tool_assisted_input.deinit();
    }

    pub fn beforeTick(
        self: *Self,
        game_memory: *const game.Memory(build_info.game),
        simulation_override: *game.SimulationOverride,
    ) void {
        const source = captureSource(game_memory);
        self.save_states.beforeTick(game_memory, source);
        if (self.tool_assisted_input.takeFastSimulationRequest()) |frames| {
            self.simulation.requestAdvance(frames, .tool_assisted_input);
        }
        const is_tai_playing = self.tool_assisted_input.mode == .play;
        self.simulation.beforeTick(source, is_tai_playing, simulation_override);
    }

    pub fn afterTick(
        self: *Self,
        io: std.Io,
        settings: *const model.Settings,
        game_memory: *const game.Memory(build_info.game),
        input_override: *game.InputOverride,
        did_tick: bool,
        context: anytype,
        processFrame: *const fn (
            context: @TypeOf(context),
            frame: *const model.Frame,
            previous_frame: ?*const model.Frame,
        ) void,
    ) void {
        if (!self.frame_detector.detect(build_info.game, game_memory)) {
            return;
        }
        var frame = self.capturer.captureFrame(game_memory);
        self.throw_escape_detector.detect(&frame);
        self.hit_detector.detect(&frame);
        self.move_detector.detect(&frame);
        self.move_measurer.measure(&frame);
        self.automation.processFrame(io, &settings.automation, &self.controller, &frame);
        if (did_tick) { // False when a save state is restored during paused simulation.
            self.simulation.processFrame();
            self.tool_assisted_input.processFrame(input_override, frame.source, &self.save_states);
        }
        self.controller.processFrame(&frame, context, processFrame);
        self.tai_recording_coordinator.processFrame(&self.tool_assisted_input, &self.controller);
    }

    pub fn update(
        self: *Self,
        delta_time: f32,
        game_memory_maybe: ?*const game.Memory(build_info.game),
        camera_override: *?model.Camera,
        context: anytype,
        processFrame: *const fn (
            context: @TypeOf(context),
            frame: *const model.Frame,
            previous_frame: ?*const model.Frame,
        ) void,
    ) void {
        self.automation.update(&self.controller);
        self.controller.update(delta_time, context, processFrame);
        const source = if (game_memory_maybe) |game_memory| captureSource(game_memory) else null;
        self.save_states.update(game_memory_maybe, source);
        self.simulation.update(source);
        self.camera_director.update(source, camera_override, self.controller.getCurrentFrame());
    }

    fn captureSource(game_memory: *const game.Memory(build_info.game)) ?model.Source {
        return game.Capturer(build_info.game).captureSource(
            game_memory.player_1.toConstPointer(),
            game_memory.player_2.toConstPointer(),
            game_memory.match.toConstPointer(),
            game_memory.replay_mode.toConstPointer(),
            &game_memory.functions,
        );
    }
};
