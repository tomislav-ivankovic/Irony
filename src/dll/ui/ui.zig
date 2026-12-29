const std = @import("std");
const imgui = @import("imgui");
const build_info = @import("build_info");
const dll = @import("../../dll.zig");
const sdk = @import("../../sdk/root.zig");
const core = @import("../core/root.zig");
const game = @import("../game/root.zig");
const model = @import("../model/root.zig");
const rendering = @import("../rendering/root.zig");
const ui = @import("root.zig");

pub const Ui = struct {
    is_first_draw: bool,
    is_open: bool,
    main_window: ui.MainWindow,
    windows: ui.Windows,
    menu_bar: ui.MenuBar,
    match_bar: ui.MatchBar,
    details: ui.Details,
    views: ui.Views,
    playback_controls: ui.PlaybackControls(.{}),
    settings: ui.Settings,
    tai: ui.Tai,
    simulation_controls: ui.SimulationControls,
    practice_setup: ui.PracticeSetup,
    logs: ui.Logs,
    free_look_camera: ui.FreeLookCamera,

    const Self = @This();

    pub fn init(allocator: std.mem.Allocator) Self {
        return .{
            .is_first_draw = true,
            .is_open = false,
            .main_window = .{},
            .windows = .{},
            .menu_bar = .{},
            .match_bar = .{},
            .details = .{},
            .views = .{},
            .playback_controls = .{},
            .settings = .init(allocator),
            .tai = .{},
            .simulation_controls = .{},
            .practice_setup = .{},
            .logs = .{},
            .free_look_camera = .{},
        };
    }

    pub fn deinit(self: *Self) void {
        self.settings.deinit();
    }

    pub fn processFrame(
        self: *Self,
        settings: *const model.Settings,
        frame: *const model.Frame,
        previous_frame: ?*const model.Frame,
        catalog: ?*const game.Catalog,
    ) void {
        self.match_bar.processFrame(&settings.match_bar, frame);
        self.details.processFrame(&settings.details, frame, previous_frame, catalog);
        self.views.processFrame(settings, frame);
    }

    pub fn update(self: *Self, io: std.Io, delta_time: f32, controller: *core.Controller) void {
        sdk.ui.toasts.update(delta_time);
        self.match_bar.update(delta_time);
        self.details.update(delta_time);
        self.views.update(delta_time);
        self.menu_bar.update(io, controller);
    }

    pub fn draw(
        self: *Self,
        io: std.Io,
        delta_time: f32,
        file_dialog_context: *imgui.ImGuiFileDialog,
        settings_maybe: ?*model.Settings,
        game_memory_maybe: ?*const game.Memory(build_info.game),
        controller: *core.Controller,
        camera_director: *core.CameraDirector,
        tai: *core.ToolAssistedInput,
        tai_editor: *core.TaiEditor,
        tai_coordinator: *core.TaiRecordingCoordinator,
        save_states: *core.SaveStates(.{}),
        simulation: *core.Simulation,
        practice_setup: *core.PracticeSetup,
        latest_version: ui.LatestVersion,
        memory_usage: usize,
    ) void {
        const defaults = (model.Settings{}).general.ui;

        const font_size = if (settings_maybe) |s| s.general.ui.font_size else defaults.font_size;
        imgui.igPushFont(null, font_size);
        defer imgui.igPopFont();

        const background_color = if (settings_maybe) |s| s.general.ui.background_color else defaults.background_color;
        imgui.igPushStyleColor_Vec4(imgui.ImGuiCol_WindowBg, background_color.toImVec());
        defer imgui.igPopStyleColor(1);

        sdk.ui.toasts.draw();

        const game_memory = game_memory_maybe orelse {
            ui.drawMessageWindow("Loading", "Searching for memory addresses and offsets...", .center, true);
            return;
        };
        const settings = settings_maybe orelse {
            ui.drawMessageWindow("Loading", "Loading settings...", .center, true);
            return;
        };
        if (controller.mode == .record) {
            ui.drawMessageWindow("Recording", "⏺ Recording...", .top, false);
        }
        if (controller.mode == .save) {
            ui.drawMessageWindow("Saving", "Saving the recording...", .top, true);
        }
        if (controller.mode == .load) {
            ui.drawMessageWindow("Loading", "Loading the recording...", .top, true);
        }

        self.handleFirstDraw();
        self.handleOpenKey();
        self.playback_controls.handleKeybinds(controller);
        ui.TaiControls.handleKeybinds(tai, &tai_editor.selection);
        ui.handleCameraShortcuts(camera_director);
        ui.handleSaveStatesShortcuts(save_states);
        self.simulation_controls.handleShortcuts(simulation);
        self.free_look_camera.processInput(camera_director, delta_time, &settings.free_look_camera);

        if (!self.is_open) {
            return;
        }
        self.windows.handleToggleShortcuts();
        imgui.igPushStyleVar_Vec2(imgui.ImGuiStyleVar_WindowMinSize, .{ .x = 240, .y = 200 });
        defer imgui.igPopStyleVar(1);

        switch (settings.general.ui.layout) {
            .main_window => self.main_window.draw(
                io,
                file_dialog_context,
                &self.is_open,
                &self.menu_bar,
                &self.windows,
                &self.match_bar,
                &self.views,
                &self.details,
                &self.playback_controls,
                controller,
                camera_director,
                settings,
                latest_version,
                memory_usage,
            ),
            .menu_bar => self.menu_bar.drawMain(
                io,
                file_dialog_context,
                &self.is_open,
                &self.windows,
                &self.views.view.camera,
                controller,
                camera_director,
                &settings.general.ui,
                latest_version,
                memory_usage,
            ),
        }
        self.windows.draw(
            io,
            dll.buffer_logger,
            &self.match_bar,
            &self.views,
            &self.playback_controls,
            &self.details,
            &self.settings,
            &self.tai,
            &self.simulation_controls,
            &self.practice_setup,
            &self.logs,
            settings,
            controller,
            tai,
            tai_editor,
            tai_coordinator,
            save_states,
            simulation,
            practice_setup,
            game_memory,
        );
        self.playback_controls.drawDialogs(controller);
    }

    pub fn draw3D(
        self: *const Self,
        shape_renderer: *rendering.Shapes,
        settings: *const model.Settings,
        controller: *const core.Controller,
    ) void {
        if (!settings.general.rendering_3d.enabled) {
            return;
        }
        const frame = controller.getCurrentFrame() orelse return;
        self.views.draw3D(shape_renderer, settings, frame, controller.getPreviousFrame());
    }

    fn handleFirstDraw(self: *Self) void {
        if (!self.is_first_draw) {
            return;
        }
        sdk.ui.toasts.send(.success, null, "{s} initialized. Press [Tab] to open the UI.", .{build_info.display_name});
        self.is_first_draw = false;
    }

    fn handleOpenKey(self: *Self) void {
        _ = imgui.igShortcut_Nil(imgui.ImGuiKey_Tab, imgui.ImGuiInputFlags_RouteGlobal);
        _ = imgui.igShortcut_Nil(imgui.ImGuiMod_Shift | imgui.ImGuiKey_Tab, imgui.ImGuiInputFlags_RouteGlobal);
        const tab_pressed = imgui.igShortcut_Nil(imgui.ImGuiKey_Tab, imgui.ImGuiInputFlags_RouteAlways);
        const shift_tab_pressed = imgui.igShortcut_Nil(
            imgui.ImGuiMod_Shift | imgui.ImGuiKey_Tab,
            imgui.ImGuiInputFlags_RouteAlways,
        );
        if (!tab_pressed and !shift_tab_pressed) {
            return;
        }
        self.is_open = !self.is_open;
    }
};
