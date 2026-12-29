const std = @import("std");
const build_info = @import("build_info");
const sdk = @import("../../sdk/root.zig");
const core = @import("../core/root.zig");
const game = @import("../game/root.zig");
const model = @import("../model/root.zig");

pub const Core = struct {
    frame_detector: game.FrameDetector,
    frame_pipeline: core.FramePipeline,
    previous_frame_pipeline: core.FramePipeline,
    automation: core.Automation(.{}),
    tool_assisted_input: core.ToolAssistedInput,
    tai_editor: core.TaiEditor,
    controller: core.Controller,
    tai_recording_coordinator: core.TaiRecordingCoordinator,
    camera_director: core.CameraDirector,
    save_states: core.SaveStates(.{}),
    simulation: core.Simulation,
    practice_setup: core.PracticeSetup,

    const Self = @This();

    pub fn init(allocator: std.mem.Allocator) Self {
        return .{
            .frame_detector = .{},
            .frame_pipeline = .{},
            .previous_frame_pipeline = .{},
            .automation = .{},
            .tool_assisted_input = core.ToolAssistedInput.init(allocator),
            .tai_editor = .init(allocator),
            .controller = core.Controller.init(allocator),
            .tai_recording_coordinator = .{},
            .camera_director = .{},
            .save_states = core.SaveStates(.{}).init(allocator),
            .simulation = .{},
            .practice_setup = .{},
        };
    }

    pub fn deinit(self: *Self, game_memory_maybe: ?*const game.Memory(build_info.game)) void {
        self.practice_setup.abort(game_memory_maybe);
        self.save_states.deinit();
        self.controller.deinit();
        self.tai_editor.deinit();
        self.tool_assisted_input.deinit();
    }

    pub fn afterEngineTick(self: *Self, game_memory: *const game.Memory(build_info.game)) void {
        self.practice_setup.afterEngineTick(game_memory, captureSource(game_memory));
    }

    pub fn beforeGameplayTick(
        self: *Self,
        game_memory: *const game.Memory(build_info.game),
        simulation_override: *game.SimulationOverride,
    ) void {
        const source = captureSource(game_memory);
        const is_online = game.isOnline(build_info.game, game_memory);
        const restored_snapshot = self.save_states.beforeTick(
            game_memory,
            source,
            is_online,
            &self.frame_pipeline,
            &self.previous_frame_pipeline,
        );
        if (restored_snapshot) |snapshot| {
            self.frame_pipeline = snapshot.frame_pipeline;
            self.previous_frame_pipeline = snapshot.previous_frame_pipeline;
            self.frame_detector = .{}; // Makes sure the restored frame gets captured again.
        }
        if (self.tool_assisted_input.takeFastSimulationRequest(&self.tai_editor.selection)) |frames| {
            self.simulation.requestAdvance(frames, .tool_assisted_input);
        }
        const is_tai_playing = self.tool_assisted_input.mode == .play;
        self.simulation.beforeTick(source, is_online, is_tai_playing, simulation_override);
    }

    pub fn afterGameplayTick(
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
        if (did_tick) {
            self.previous_frame_pipeline = self.frame_pipeline;
        } else {
            self.frame_pipeline = self.previous_frame_pipeline;
        }
        var frame = self.frame_pipeline.captureFrame(game_memory);
        self.automation.processFrame(io, &settings.automation, &self.controller, &frame);
        if (did_tick) { // Don't progress TAI when a save state is restored while simulation is paused.
            self.simulation.processFrame();
            const is_online = game.isOnline(build_info.game, game_memory);
            self.tool_assisted_input.processFrame(
                input_override,
                frame.source,
                is_online,
                &self.save_states,
                &self.tai_editor.selection,
            );
        }
        self.tai_recording_coordinator.beforeProcessFrame(&self.tool_assisted_input, &self.controller, did_tick);
        self.controller.processFrame(&frame, context, processFrame);
        self.tai_recording_coordinator.afterProcessFrame(&self.tool_assisted_input, &self.controller, did_tick);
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
        const is_online = if (game_memory_maybe) |game_memory| game.isOnline(build_info.game, game_memory) else null;
        self.save_states.update(game_memory_maybe, source, is_online);
        self.tool_assisted_input.clearRestoreSlotWhenEmpty(&self.save_states);
        self.simulation.update(source, is_online);
        self.practice_setup.update(game_memory_maybe, source);
        self.camera_director.update(source, is_online, camera_override, self.controller.getCurrentFrame());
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
