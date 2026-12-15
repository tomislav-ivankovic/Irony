const std = @import("std");
const builtin = @import("builtin");
const imgui = @import("imgui");
const build_info = @import("build_info");
const sdk = @import("../../sdk/root.zig");
const core = @import("../core/root.zig");
const game = @import("../game/root.zig");
const model = @import("../model/root.zig");
const rendering = @import("../rendering/root.zig");
const ui = @import("root.zig");

pub const MainWindow = struct {
    match_bar: ui.MatchBar = .{},
    quadrant_layout: ui.QuadrantLayout = .{},
    view: ui.View = .{},
    details: ui.Details = .{},
    controls: ui.Controls(.{}) = .{},
    file_menu: ui.FileMenu(.{}) = .{},
    match_bar_height: f32 = 0,
    controls_height: f32 = 0,
    menu_bar_right_side_width: f32 = 0,

    const Self = @This();
    const QuadrantContext = struct {
        self: *Self,
        settings: *const model.Settings,
        frame: ?*const model.Frame,
        previous_frame: ?*const model.Frame,
    };

    pub fn processFrame(
        self: *Self,
        settings: *const model.Settings,
        frame: *const model.Frame,
        previous_frame: ?*const model.Frame,
        catalog: ?*const game.Catalog,
    ) void {
        self.match_bar.processFrame(&settings.match_bar, frame);
        self.view.processFrame(settings, frame);
        self.details.processFrame(&settings.details, frame, previous_frame, catalog);
    }

    pub fn update(self: *Self, io: std.Io, delta_time: f32, controller: *core.Controller) void {
        self.match_bar.update(delta_time);
        self.view.update(delta_time);
        self.details.update(delta_time);
        self.file_menu.update(io, controller);
    }

    pub fn handleKeybinds(self: *Self, controller: *core.Controller) void {
        self.controls.handleKeybinds(controller);
    }

    pub fn draw(
        self: *Self,
        ui_instance: *ui.Ui,
        io: std.Io,
        file_dialog_context: *imgui.ImGuiFileDialog,
        controller: *core.Controller,
        camera_director: *core.CameraDirector,
        settings: *model.Settings,
        latest_version: ui.LatestVersion,
        memory_usage: usize,
    ) void {
        const style = imgui.igGetStyle();
        const display_size = imgui.igGetIO_Nil().*.DisplaySize;
        imgui.igSetNextWindowPos(
            .{ .x = 0.5 * display_size.x, .y = 0.5 * display_size.y },
            imgui.ImGuiCond_FirstUseEver,
            .{ .x = 0.5, .y = 0.5 },
        );
        imgui.igSetNextWindowSize(.{ .x = 960, .y = 640 }, imgui.ImGuiCond_FirstUseEver);
        imgui.igPushStyleVar_Vec2(imgui.ImGuiStyleVar_WindowMinSize, .{
            .x = 240,
            .y = self.controls_height + (2 * imgui.igGetFrameHeight()) + (2 * style.*.WindowPadding.y),
        });
        defer imgui.igPopStyleVar(1);

        var title_buffer: [260]u8 = undefined;
        const asterisk = if (controller.contains_unsaved_changes) "*" else "";
        const file_name = if (controller.getFilePath()) |path| sdk.os.pathToFileName(path) else "Untitled";
        const title = std.mem.printSentinel(
            &title_buffer,
            build_info.display_name ++ " - {s}{s}###main_window",
            .{ asterisk, file_name },
            0,
        ) catch build_info.display_name ++ "###main_window";

        const render_content = imgui.igBegin(title, &ui_instance.is_open, imgui.ImGuiWindowFlags_MenuBar);
        defer imgui.igEnd();
        if (builtin.is_test) {
            const rect = imgui.ImRect{
                .Min = imgui.igGetItemRectMin(),
                .Max = imgui.igGetItemRectMax(),
            };
            const visible_title = title[0 .. std.mem.indexOf(u8, title, "###") orelse title.len];
            const id = imgui.igGetID_StrStr(visible_title.ptr, visible_title.ptr + visible_title.len);
            imgui.teItemAdd(imgui.igGetCurrentContext(), id, &rect, null);
        }
        handleWindowToggleShortcuts(ui_instance);
        if (!render_content) {
            return;
        }

        self.drawMenuBar(
            ui_instance,
            io,
            file_dialog_context,
            controller,
            camera_director,
            &settings.general.ui,
            latest_version,
            memory_usage,
        );

        var available_size = imgui.igGetContentRegionAvail();
        available_size.y -= style.*.ItemSpacing.y;
        const views_height = available_size.y - self.match_bar_height - self.controls_height;
        if (views_height < 0) {
            imgui.igSetCursorPosY(imgui.igGetCursorPosY() + views_height);
        }

        if (settings.match_bar.enabled) {
            if (imgui.igBeginChild_Str("match_bar", .{ .y = self.match_bar_height }, 0, 0)) {
                const start_y = imgui.igGetCursorPosY();
                self.match_bar.draw(&settings.match_bar);
                self.match_bar_height = imgui.igGetCursorPosY() - start_y;
            }
            imgui.igEndChild();
        } else {
            self.match_bar_height = -style.*.ItemSpacing.y;
        }
        if (views_height > 3) {
            if (imgui.igBeginChild_Str("views", .{ .y = views_height }, 0, imgui.ImGuiWindowFlags_NoScrollbar)) {
                const context = QuadrantContext{
                    .self = self,
                    .settings = settings,
                    .frame = controller.getCurrentFrame(),
                    .previous_frame = controller.getPreviousFrame(),
                };
                self.quadrant_layout.draw(context, &.{
                    .top_left = .{ .id = "front", .content = drawFrontView, .window_flags = imgui.ImGuiWindowFlags_NoMove },
                    .top_right = .{ .id = "side", .content = drawSideView, .window_flags = imgui.ImGuiWindowFlags_NoMove },
                    .bottom_left = .{ .id = "top", .content = drawTopView, .window_flags = imgui.ImGuiWindowFlags_NoMove },
                    .bottom_right = .{ .id = "details", .content = drawDetails },
                });
            }
            imgui.igEndChild();
        }
        if (imgui.igBeginChild_Str("controls", .{}, 0, 0)) {
            const start_y = imgui.igGetCursorPosY();
            self.controls.draw(controller);
            self.controls_height = imgui.igGetCursorPosY() - start_y;
        }
        imgui.igEndChild();
    }

    pub fn draw3D(
        self: *const Self,
        shape_renderer: *rendering.Shapes,
        settings: *const model.Settings,
        controller: *const core.Controller,
    ) void {
        const frame = controller.getCurrentFrame() orelse return;
        self.view.draw3D(shape_renderer, settings, frame, controller.getPreviousFrame());
    }

    fn drawMenuBar(
        self: *Self,
        ui_instance: *ui.Ui,
        io: std.Io,
        file_dialog_context: *imgui.ImGuiFileDialog,
        controller: *core.Controller,
        camera_director: *core.CameraDirector,
        settings: *const model.GeneralSettings.Ui,
        latest_version: ui.LatestVersion,
        memory_usage: usize,
    ) void {
        if (!imgui.igBeginMenuBar()) {
            return;
        }
        defer imgui.igEndMenuBar();

        self.file_menu.draw(io, file_dialog_context, controller, &ui_instance.is_open);
        self.view.camera.drawMenuBar();
        ui.drawCameraMenu(camera_director);
        drawWindowMenu(ui_instance);
        drawHelpMenu(ui_instance);

        if (!settings.show_memory_usage and !settings.show_version_info) {
            return;
        }

        const available_size = imgui.igGetContentRegionAvail();
        const empty_space_width = @max(available_size.x - self.menu_bar_right_side_width, 0);
        imgui.igSetCursorPosX(imgui.igGetCursorPosX() + empty_space_width);

        const right_side_start_x = imgui.igGetCursorPosX();
        if (settings.show_memory_usage) {
            ui.drawMemoryUsage(memory_usage);
        }
        if (settings.show_version_info) {
            ui.drawVersionInfo(latest_version, .{});
        }
        const right_side_end_x = imgui.igGetCursorPosX() - imgui.igGetStyle().*.ItemSpacing.x;
        self.menu_bar_right_side_width = right_side_end_x - right_side_start_x;
    }

    fn handleWindowToggleShortcuts(ui_instance: *ui.Ui) void {
        handleWindowToggleShortcut(
            imgui.ImGuiMod_Ctrl | imgui.ImGuiMod_Alt | imgui.ImGuiKey_S,
            &ui_instance.settings_window.is_open,
        );
        handleWindowToggleShortcut(
            imgui.ImGuiMod_Ctrl | imgui.ImGuiKey_T,
            &ui_instance.tai_window.is_open,
        );
        handleWindowToggleShortcut(
            imgui.ImGuiMod_Ctrl | imgui.ImGuiKey_L,
            &ui_instance.save_states_window.is_open,
        );
        handleWindowToggleShortcut(
            imgui.ImGuiMod_Ctrl | imgui.ImGuiKey_G,
            &ui_instance.simulation_window.is_open,
        );
        handleWindowToggleShortcut(
            imgui.ImGuiMod_Ctrl | imgui.ImGuiKey_D,
            &ui_instance.details_window.is_open,
        );
    }

    fn drawWindowMenu(ui_instance: *ui.Ui) void {
        if (!imgui.igBeginMenu("Window", true)) {
            return;
        }
        defer imgui.igEndMenu();
        if (imgui.igMenuItem_Bool(ui.SettingsWindow.name, "Ctrl + Alt + S", false, true)) {
            ui_instance.settings_window.is_open = true;
            imgui.igSetWindowFocus_Str(ui.SettingsWindow.name);
        }
        imgui.igSeparator();
        if (imgui.igMenuItem_Bool(ui.TaiWindow.name, "Ctrl + T", false, true)) {
            ui_instance.tai_window.is_open = true;
            imgui.igSetWindowFocus_Str(ui.TaiWindow.name);
        }
        if (imgui.igMenuItem_Bool(ui.SaveStatesWindow.name, "Ctrl + L", false, true)) {
            ui_instance.save_states_window.is_open = true;
            imgui.igSetWindowFocus_Str(ui.SaveStatesWindow.name);
        }
        if (imgui.igMenuItem_Bool(ui.SimulationWindow.name, "Ctrl + G", false, true)) {
            ui_instance.simulation_window.is_open = true;
            imgui.igSetWindowFocus_Str(ui.SimulationWindow.name);
        }
        if (imgui.igMenuItem_Bool(ui.DetailsWindow.name, "Ctrl + D", false, true)) {
            ui_instance.details_window.is_open = true;
            imgui.igSetWindowFocus_Str(ui.DetailsWindow.name);
        }
        imgui.igSeparator();
        if (imgui.igMenuItem_Bool(ui.GameMemoryWindow.name, null, false, true)) {
            ui_instance.game_memory_window.is_open = true;
            imgui.igSetWindowFocus_Str(ui.GameMemoryWindow.name);
        }
        if (imgui.igMenuItem_Bool(ui.FrameWindow.name, null, false, true)) {
            ui_instance.frame_window.is_open = true;
            imgui.igSetWindowFocus_Str(ui.FrameWindow.name);
        }
    }

    fn handleWindowToggleShortcut(key_chord: imgui.ImGuiKeyChord, is_open: *bool) void {
        if (imgui.igGetTopMostPopupModal() != null) {
            return;
        }
        if (!imgui.igShortcut_Nil(key_chord, imgui.ImGuiInputFlags_RouteGlobal)) {
            return;
        }
        is_open.* = !is_open.*;
    }

    fn drawHelpMenu(ui_instance: *ui.Ui) void {
        if (!imgui.igBeginMenu("Help", true)) {
            return;
        }
        defer imgui.igEndMenu();
        if (imgui.igMenuItem_Bool(ui.LogsWindow.name, null, false, true)) {
            ui_instance.logs_window.is_open = true;
            imgui.igSetWindowFocus_Str(ui.LogsWindow.name);
        }
        imgui.igSeparator();
        if (imgui.igBeginMenu("Donate", true)) {
            defer imgui.igEndMenu();
            if (imgui.igMenuItem_Bool("One Time Donation", null, false, true)) {
                const link = build_info.donation_links.one_time;
                if (openLink(link)) {
                    sdk.ui.toasts.send(.info, null, "The donation page has been opened in the browser.", .{});
                } else |err| {
                    sdk.misc.error_context.append("Failed to open link: {s}", .{link});
                    sdk.misc.error_context.logError(err);
                }
            }
            if (imgui.igMenuItem_Bool("Recurring Donation", null, false, true)) {
                const link = build_info.donation_links.recurring;
                if (openLink(link)) {
                    sdk.ui.toasts.send(.info, null, "The donation page has been opened in the browser.", .{});
                } else |err| {
                    sdk.misc.error_context.append("Failed to open link: {s}", .{link});
                    sdk.misc.error_context.logError(err);
                }
            }
        }
        if (imgui.igMenuItem_Bool(ui.AboutWindow(.{}).name, null, false, true)) {
            ui_instance.about_window.is_open = true;
            imgui.igSetWindowFocus_Str(ui.AboutWindow(.{}).name);
        }
    }

    fn drawFrontView(context: QuadrantContext) void {
        const frame = context.frame orelse return;
        context.self.view.draw(context.settings, frame, context.previous_frame, .front);
    }

    fn drawSideView(context: QuadrantContext) void {
        const frame = context.frame orelse return;
        context.self.view.draw(context.settings, frame, context.previous_frame, .side);
    }

    fn drawTopView(context: QuadrantContext) void {
        const frame = context.frame orelse return;
        context.self.view.draw(context.settings, frame, context.previous_frame, .top);
    }

    fn drawDetails(context: QuadrantContext) void {
        context.self.details.draw(&context.settings.details);
    }
};

fn openLink(url: [:0]const u8) !void {
    const open = imgui.igGetPlatformIO_Nil().*.Platform_OpenInShellFn orelse {
        sdk.misc.error_context.new("Platform_OpenInShellFn is null.", .{});
        return error.LinkOpenError;
    };
    const success = open(imgui.igGetCurrentContext(), url);
    if (!success) {
        sdk.misc.error_context.new("Platform_OpenInShellFn returned false.", .{});
        return error.LinkOpenError;
    }
}

const testing = std.testing;

test "should show file name and unsaved changes indicator in window title" {
    const Test = struct {
        var ui_instance: ui.Ui = undefined;
        var file_dialog_context: *imgui.ImGuiFileDialog = undefined;
        var controller: core.Controller = undefined;
        var camera_director: core.CameraDirector = .{};
        var settings: model.Settings = .{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            ui_instance.main_window.draw(
                &ui_instance,
                testing.io,
                file_dialog_context,
                &controller,
                &camera_director,
                &settings,
                .loading,
                0,
            );
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("###main_window");

            try ctx.expectItemExists(build_info.display_name ++ " - Untitled");

            controller.contains_unsaved_changes = true;
            ctx.yield(1);
            try ctx.expectItemExists(build_info.display_name ++ " - *Untitled");

            controller.file_path = .fromArray("C:\\recordings\\recording.irony".*);
            ctx.yield(1);
            try ctx.expectItemExists(build_info.display_name ++ " - *recording.irony");

            controller.contains_unsaved_changes = false;
            ctx.yield(1);
            try ctx.expectItemExists(build_info.display_name ++ " - recording.irony");
        }
    };
    Test.ui_instance = .init(testing.allocator);
    defer Test.ui_instance.deinit();
    Test.file_dialog_context = imgui.IGFD_Create() orelse @panic("Failed to create file dialog context.");
    defer imgui.IGFD_Destroy(Test.file_dialog_context);
    Test.controller = .init(testing.allocator);
    defer Test.controller.deinit();
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should close the UI when window close button is clicked" {
    const Test = struct {
        var ui_instance: ui.Ui = undefined;
        var file_dialog_context: *imgui.ImGuiFileDialog = undefined;
        var controller: core.Controller = undefined;
        var camera_director: core.CameraDirector = .{};
        var settings: model.Settings = .{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            if (!ui_instance.is_open) {
                return;
            }
            ui_instance.main_window.draw(
                &ui_instance,
                testing.io,
                file_dialog_context,
                &controller,
                &camera_director,
                &settings,
                .loading,
                0,
            );
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            try testing.expectEqual(true, ui_instance.is_open);
            ctx.windowClose("###main_window");
            try testing.expectEqual(false, ui_instance.is_open);
        }
    };
    Test.ui_instance = .init(testing.allocator);
    defer Test.ui_instance.deinit();
    Test.ui_instance.is_open = true;
    Test.file_dialog_context = imgui.IGFD_Create() orelse @panic("Failed to create file dialog context.");
    defer imgui.IGFD_Destroy(Test.file_dialog_context);
    Test.controller = .init(testing.allocator);
    defer Test.controller.deinit();
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should open windows when window menu items are clicked" {
    const Test = struct {
        var ui_instance: ui.Ui = undefined;
        var file_dialog_context: *imgui.ImGuiFileDialog = undefined;
        var controller: core.Controller = undefined;
        var camera_director: core.CameraDirector = .{};
        var settings: model.Settings = .{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            ui_instance.main_window.draw(
                &ui_instance,
                testing.io,
                file_dialog_context,
                &controller,
                &camera_director,
                &settings,
                .loading,
                0,
            );
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("###main_window");

            try testing.expectEqual(false, ui_instance.settings_window.is_open);
            ctx.menuClick("Window/Settings");
            try testing.expectEqual(true, ui_instance.settings_window.is_open);

            try testing.expectEqual(false, ui_instance.tai_window.is_open);
            ctx.menuClick("Window/Tool Assisted Input");
            try testing.expectEqual(true, ui_instance.tai_window.is_open);

            try testing.expectEqual(false, ui_instance.save_states_window.is_open);
            ctx.menuClick("Window/Save States");
            try testing.expectEqual(true, ui_instance.save_states_window.is_open);

            try testing.expectEqual(false, ui_instance.simulation_window.is_open);
            ctx.menuClick("Window/Simulation");
            try testing.expectEqual(true, ui_instance.simulation_window.is_open);

            try testing.expectEqual(false, ui_instance.details_window.is_open);
            ctx.menuClick("Window/Details");
            try testing.expectEqual(true, ui_instance.details_window.is_open);

            try testing.expectEqual(false, ui_instance.game_memory_window.is_open);
            ctx.menuClick("Window/Game Memory");
            try testing.expectEqual(true, ui_instance.game_memory_window.is_open);

            try testing.expectEqual(false, ui_instance.frame_window.is_open);
            ctx.menuClick("Window/Captured Frame");
            try testing.expectEqual(true, ui_instance.frame_window.is_open);
        }
    };
    Test.ui_instance = .init(testing.allocator);
    defer Test.ui_instance.deinit();
    Test.file_dialog_context = imgui.IGFD_Create() orelse @panic("Failed to create file dialog context.");
    defer imgui.IGFD_Destroy(Test.file_dialog_context);
    Test.controller = .init(testing.allocator);
    defer Test.controller.deinit();
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should focus already open window when its window menu item is clicked" {
    const Test = struct {
        var ui_instance: ui.Ui = undefined;
        var file_dialog_context: *imgui.ImGuiFileDialog = undefined;
        var controller: core.Controller = undefined;
        var camera_director: core.CameraDirector = .{};
        var settings: model.Settings = .{};
        var is_details_window_focused = false;

        fn guiFunction(_: sdk.ui.TestContext) !void {
            ui_instance.main_window.draw(
                &ui_instance,
                testing.io,
                file_dialog_context,
                &controller,
                &camera_director,
                &settings,
                .loading,
                0,
            );
            ui_instance.details_window.draw(&ui_instance.main_window.details, &settings.details);
            _ = imgui.igBegin(ui.DetailsWindow.name, null, 0);
            is_details_window_focused = imgui.igIsWindowFocused(0);
            imgui.igEnd();
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("###main_window");
            ctx.windowFocus("", 0);
            try testing.expectEqual(false, is_details_window_focused);

            ctx.menuClick("Window/Details");
            try testing.expectEqual(true, is_details_window_focused);
        }
    };
    Test.ui_instance = .init(testing.allocator);
    defer Test.ui_instance.deinit();
    Test.ui_instance.details_window.is_open = true;
    Test.file_dialog_context = imgui.IGFD_Create() orelse @panic("Failed to create file dialog context.");
    defer imgui.IGFD_Destroy(Test.file_dialog_context);
    Test.controller = .init(testing.allocator);
    defer Test.controller.deinit();
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should toggle windows when window keyboard shortcuts are pressed" {
    const Test = struct {
        var ui_instance: ui.Ui = undefined;
        var file_dialog_context: *imgui.ImGuiFileDialog = undefined;
        var controller: core.Controller = undefined;
        var camera_director: core.CameraDirector = .{};
        var settings: model.Settings = .{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            ui_instance.main_window.draw(
                &ui_instance,
                testing.io,
                file_dialog_context,
                &controller,
                &camera_director,
                &settings,
                .loading,
                0,
            );
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            try testing.expectEqual(false, ui_instance.settings_window.is_open);
            ctx.keyPress(imgui.ImGuiMod_Ctrl | imgui.ImGuiMod_Alt | imgui.ImGuiKey_S, 1);
            try testing.expectEqual(true, ui_instance.settings_window.is_open);
            ctx.keyPress(imgui.ImGuiMod_Ctrl | imgui.ImGuiMod_Alt | imgui.ImGuiKey_S, 1);
            try testing.expectEqual(false, ui_instance.settings_window.is_open);

            try testing.expectEqual(false, ui_instance.tai_window.is_open);
            ctx.keyPress(imgui.ImGuiMod_Ctrl | imgui.ImGuiKey_T, 1);
            try testing.expectEqual(true, ui_instance.tai_window.is_open);
            ctx.keyPress(imgui.ImGuiMod_Ctrl | imgui.ImGuiKey_T, 1);
            try testing.expectEqual(false, ui_instance.tai_window.is_open);

            try testing.expectEqual(false, ui_instance.save_states_window.is_open);
            ctx.keyPress(imgui.ImGuiMod_Ctrl | imgui.ImGuiKey_L, 1);
            try testing.expectEqual(true, ui_instance.save_states_window.is_open);
            ctx.keyPress(imgui.ImGuiMod_Ctrl | imgui.ImGuiKey_L, 1);
            try testing.expectEqual(false, ui_instance.save_states_window.is_open);

            try testing.expectEqual(false, ui_instance.simulation_window.is_open);
            ctx.keyPress(imgui.ImGuiMod_Ctrl | imgui.ImGuiKey_G, 1);
            try testing.expectEqual(true, ui_instance.simulation_window.is_open);
            ctx.keyPress(imgui.ImGuiMod_Ctrl | imgui.ImGuiKey_G, 1);
            try testing.expectEqual(false, ui_instance.simulation_window.is_open);

            try testing.expectEqual(false, ui_instance.details_window.is_open);
            ctx.keyPress(imgui.ImGuiMod_Ctrl | imgui.ImGuiKey_D, 1);
            try testing.expectEqual(true, ui_instance.details_window.is_open);
            ctx.keyPress(imgui.ImGuiMod_Ctrl | imgui.ImGuiKey_D, 1);
            try testing.expectEqual(false, ui_instance.details_window.is_open);
        }
    };
    Test.ui_instance = .init(testing.allocator);
    defer Test.ui_instance.deinit();
    Test.file_dialog_context = imgui.IGFD_Create() orelse @panic("Failed to create file dialog context.");
    defer imgui.IGFD_Destroy(Test.file_dialog_context);
    Test.controller = .init(testing.allocator);
    defer Test.controller.deinit();
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should toggle windows when window keyboard shortcuts are pressed while main window is collapsed" {
    const Test = struct {
        var ui_instance: ui.Ui = undefined;
        var file_dialog_context: *imgui.ImGuiFileDialog = undefined;
        var controller: core.Controller = undefined;
        var camera_director: core.CameraDirector = .{};
        var settings: model.Settings = .{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            ui_instance.main_window.draw(
                &ui_instance,
                testing.io,
                file_dialog_context,
                &controller,
                &camera_director,
                &settings,
                .loading,
                0,
            );
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.windowCollapse("###main_window", true);
            defer ctx.windowCollapse("###main_window", false);

            try testing.expectEqual(false, ui_instance.settings_window.is_open);
            ctx.keyPress(imgui.ImGuiMod_Ctrl | imgui.ImGuiMod_Alt | imgui.ImGuiKey_S, 1);
            try testing.expectEqual(true, ui_instance.settings_window.is_open);
            ctx.keyPress(imgui.ImGuiMod_Ctrl | imgui.ImGuiMod_Alt | imgui.ImGuiKey_S, 1);
            try testing.expectEqual(false, ui_instance.settings_window.is_open);

            try testing.expectEqual(false, ui_instance.tai_window.is_open);
            ctx.keyPress(imgui.ImGuiMod_Ctrl | imgui.ImGuiKey_T, 1);
            try testing.expectEqual(true, ui_instance.tai_window.is_open);
            ctx.keyPress(imgui.ImGuiMod_Ctrl | imgui.ImGuiKey_T, 1);
            try testing.expectEqual(false, ui_instance.tai_window.is_open);

            try testing.expectEqual(false, ui_instance.save_states_window.is_open);
            ctx.keyPress(imgui.ImGuiMod_Ctrl | imgui.ImGuiKey_L, 1);
            try testing.expectEqual(true, ui_instance.save_states_window.is_open);
            ctx.keyPress(imgui.ImGuiMod_Ctrl | imgui.ImGuiKey_L, 1);
            try testing.expectEqual(false, ui_instance.save_states_window.is_open);

            try testing.expectEqual(false, ui_instance.simulation_window.is_open);
            ctx.keyPress(imgui.ImGuiMod_Ctrl | imgui.ImGuiKey_G, 1);
            try testing.expectEqual(true, ui_instance.simulation_window.is_open);
            ctx.keyPress(imgui.ImGuiMod_Ctrl | imgui.ImGuiKey_G, 1);
            try testing.expectEqual(false, ui_instance.simulation_window.is_open);

            try testing.expectEqual(false, ui_instance.details_window.is_open);
            ctx.keyPress(imgui.ImGuiMod_Ctrl | imgui.ImGuiKey_D, 1);
            try testing.expectEqual(true, ui_instance.details_window.is_open);
            ctx.keyPress(imgui.ImGuiMod_Ctrl | imgui.ImGuiKey_D, 1);
            try testing.expectEqual(false, ui_instance.details_window.is_open);
        }
    };
    Test.ui_instance = .init(testing.allocator);
    defer Test.ui_instance.deinit();
    Test.file_dialog_context = imgui.IGFD_Create() orelse @panic("Failed to create file dialog context.");
    defer imgui.IGFD_Destroy(Test.file_dialog_context);
    Test.controller = .init(testing.allocator);
    defer Test.controller.deinit();
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should not toggle windows when window keyboard shortcuts are pressed while a modal popup is open" {
    const Test = struct {
        var ui_instance: ui.Ui = undefined;
        var file_dialog_context: *imgui.ImGuiFileDialog = undefined;
        var controller: core.Controller = undefined;
        var camera_director: core.CameraDirector = .{};
        var settings: model.Settings = .{};
        var open_modal = false;

        fn guiFunction(_: sdk.ui.TestContext) !void {
            ui_instance.main_window.draw(
                &ui_instance,
                testing.io,
                file_dialog_context,
                &controller,
                &camera_director,
                &settings,
                .loading,
                0,
            );
            if (open_modal) {
                _ = imgui.igOpenPopup_Str("Modal", 0);
                open_modal = false;
            }
            if (imgui.igBeginPopupModal("Modal", null, 0)) {
                imgui.igEndPopup();
            }
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            open_modal = true;
            ctx.yield(1);

            ctx.keyPress(imgui.ImGuiMod_Ctrl | imgui.ImGuiMod_Alt | imgui.ImGuiKey_S, 1);
            try testing.expectEqual(false, ui_instance.settings_window.is_open);
            ctx.keyPress(imgui.ImGuiMod_Ctrl | imgui.ImGuiKey_T, 1);
            try testing.expectEqual(false, ui_instance.tai_window.is_open);
            ctx.keyPress(imgui.ImGuiMod_Ctrl | imgui.ImGuiKey_L, 1);
            try testing.expectEqual(false, ui_instance.save_states_window.is_open);
            ctx.keyPress(imgui.ImGuiMod_Ctrl | imgui.ImGuiKey_G, 1);
            try testing.expectEqual(false, ui_instance.simulation_window.is_open);
            ctx.keyPress(imgui.ImGuiMod_Ctrl | imgui.ImGuiKey_D, 1);
            try testing.expectEqual(false, ui_instance.details_window.is_open);

            ctx.popupCloseAll();
            ctx.keyPress(imgui.ImGuiMod_Ctrl | imgui.ImGuiKey_T, 1);
            try testing.expectEqual(true, ui_instance.tai_window.is_open);
        }
    };
    Test.ui_instance = .init(testing.allocator);
    defer Test.ui_instance.deinit();
    Test.file_dialog_context = imgui.IGFD_Create() orelse @panic("Failed to create file dialog context.");
    defer imgui.IGFD_Destroy(Test.file_dialog_context);
    Test.controller = .init(testing.allocator);
    defer Test.controller.deinit();
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should open windows when help menu items are clicked" {
    const Test = struct {
        var ui_instance: ui.Ui = undefined;
        var file_dialog_context: *imgui.ImGuiFileDialog = undefined;
        var controller: core.Controller = undefined;
        var camera_director: core.CameraDirector = .{};
        var settings: model.Settings = .{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            ui_instance.main_window.draw(
                &ui_instance,
                testing.io,
                file_dialog_context,
                &controller,
                &camera_director,
                &settings,
                .loading,
                0,
            );
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("###main_window");

            try testing.expectEqual(false, ui_instance.logs_window.is_open);
            ctx.menuClick("Help/Logs");
            try testing.expectEqual(true, ui_instance.logs_window.is_open);

            try testing.expectEqual(false, ui_instance.about_window.is_open);
            ctx.menuClick("Help/About");
            try testing.expectEqual(true, ui_instance.about_window.is_open);
        }
    };
    Test.ui_instance = .init(testing.allocator);
    defer Test.ui_instance.deinit();
    Test.file_dialog_context = imgui.IGFD_Create() orelse @panic("Failed to create file dialog context.");
    defer imgui.IGFD_Destroy(Test.file_dialog_context);
    Test.controller = .init(testing.allocator);
    defer Test.controller.deinit();
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should draw memory usage and version info only when enabled in settings" {
    const Test = struct {
        var ui_instance: ui.Ui = undefined;
        var file_dialog_context: *imgui.ImGuiFileDialog = undefined;
        var controller: core.Controller = undefined;
        var camera_director: core.CameraDirector = .{};
        var settings: model.Settings = .{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            ui_instance.main_window.draw(
                &ui_instance,
                testing.io,
                file_dialog_context,
                &controller,
                &camera_director,
                &settings,
                .loading,
                123,
            );
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("###main_window");

            settings.general.ui.show_memory_usage = true;
            settings.general.ui.show_version_info = true;
            ctx.yield(1);
            try ctx.expectItemExists("##MenuBar/123 B");
            try ctx.expectItemExists("##MenuBar/v" ++ build_info.version);

            settings.general.ui.show_memory_usage = false;
            settings.general.ui.show_version_info = true;
            ctx.yield(3); // Test engine caches item lookups for 2 frames.
            try ctx.expectItemNotExists("##MenuBar/123 B");
            try ctx.expectItemExists("##MenuBar/v" ++ build_info.version);

            settings.general.ui.show_memory_usage = true;
            settings.general.ui.show_version_info = false;
            ctx.yield(3); // Test engine caches item lookups for 2 frames.
            try ctx.expectItemExists("##MenuBar/123 B");
            try ctx.expectItemNotExists("##MenuBar/v" ++ build_info.version);

            settings.general.ui.show_memory_usage = false;
            settings.general.ui.show_version_info = false;
            ctx.yield(3); // Test engine caches item lookups for 2 frames.
            try ctx.expectItemNotExists("##MenuBar/123 B");
            try ctx.expectItemNotExists("##MenuBar/v" ++ build_info.version);
        }
    };
    Test.ui_instance = .init(testing.allocator);
    defer Test.ui_instance.deinit();
    Test.file_dialog_context = imgui.IGFD_Create() orelse @panic("Failed to create file dialog context.");
    defer imgui.IGFD_Destroy(Test.file_dialog_context);
    Test.controller = .init(testing.allocator);
    defer Test.controller.deinit();
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should draw match bar only when enabled in settings" {
    const Test = struct {
        var ui_instance: ui.Ui = undefined;
        var file_dialog_context: *imgui.ImGuiFileDialog = undefined;
        var controller: core.Controller = undefined;
        var camera_director: core.CameraDirector = .{};
        var settings: model.Settings = .{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            ui_instance.main_window.draw(
                &ui_instance,
                testing.io,
                file_dialog_context,
                &controller,
                &camera_director,
                &settings,
                .loading,
                0,
            );
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("###main_window");

            settings.match_bar.enabled = true;
            ctx.yield(1);
            try ctx.expectItemExists("match_bar");

            settings.match_bar.enabled = false;
            ctx.yield(3); // Test engine caches item lookups for 2 frames.
            try ctx.expectItemNotExists("match_bar");
        }
    };
    Test.ui_instance = .init(testing.allocator);
    defer Test.ui_instance.deinit();
    Test.file_dialog_context = imgui.IGFD_Create() orelse @panic("Failed to create file dialog context.");
    defer imgui.IGFD_Destroy(Test.file_dialog_context);
    Test.controller = .init(testing.allocator);
    defer Test.controller.deinit();
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}
