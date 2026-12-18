const std = @import("std");
const builtin = @import("builtin");
const imgui = @import("imgui");
const build_info = @import("build_info");
const sdk = @import("../../sdk/root.zig");
const core = @import("../core/root.zig");
const model = @import("../model/root.zig");
const ui = @import("root.zig");

pub const MainWindow = struct {
    match_bar_height: f32 = 0,
    playback_controls_height: f32 = 0,

    const Self = @This();

    pub fn draw(
        self: *Self,
        io: std.Io,
        file_dialog_context: *imgui.ImGuiFileDialog,
        is_open: *bool,
        menu_bar: *ui.MenuBar,
        windows: *ui.Windows,
        match_bar: *const ui.MatchBar,
        views: *ui.Views,
        details: *const ui.Details,
        playback_controls: *ui.PlaybackControls(.{}),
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
            .y = self.playback_controls_height + (2 * imgui.igGetFrameHeight()) + (2 * style.*.WindowPadding.y),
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

        const render_content = imgui.igBegin(title, is_open, imgui.ImGuiWindowFlags_MenuBar);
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
        if (!render_content) {
            return;
        }

        menu_bar.draw(
            io,
            file_dialog_context,
            is_open,
            windows,
            &views.view.camera,
            controller,
            camera_director,
            &settings.general.ui,
            latest_version,
            memory_usage,
        );

        var available_size = imgui.igGetContentRegionAvail();
        available_size.y -= style.*.ItemSpacing.y;
        const views_height = available_size.y - self.match_bar_height - self.playback_controls_height;
        if (views_height < 0) {
            imgui.igSetCursorPosY(imgui.igGetCursorPosY() + views_height);
        }

        if (settings.match_bar.show_in_main_window) {
            if (imgui.igBeginChild_Str("match_bar", .{ .y = self.match_bar_height }, 0, 0)) {
                const start_y = imgui.igGetCursorPosY();
                match_bar.draw(&settings.match_bar);
                self.match_bar_height = imgui.igGetCursorPosY() - start_y;
            }
            imgui.igEndChild();
        } else {
            self.match_bar_height = -style.*.ItemSpacing.y;
        }
        if (views_height > 3) {
            if (imgui.igBeginChild_Str("views", .{ .y = views_height }, 0, imgui.ImGuiWindowFlags_NoScrollbar)) {
                if (windows.is_open.get(.views)) {
                    details.draw(&settings.details);
                } else {
                    views.draw(settings, details, controller.getCurrentFrame(), controller.getPreviousFrame());
                }
            }
            imgui.igEndChild();
        }
        if (imgui.igBeginChild_Str("playback_controls", .{}, 0, 0)) {
            const start_y = imgui.igGetCursorPosY();
            playback_controls.draw(controller);
            self.playback_controls_height = imgui.igGetCursorPosY() - start_y;
        }
        imgui.igEndChild();
    }
};

const testing = std.testing;

test "should show file name and unsaved changes indicator in window title" {
    const Test = struct {
        var main_window: ui.MainWindow = .{};
        var is_open = true;
        var menu_bar: ui.MenuBar = .{};
        var windows: ui.Windows = .{};
        const match_bar = ui.MatchBar{};
        var views: ui.Views = .{};
        const details = ui.Details{};
        var playback_controls: ui.PlaybackControls(.{}) = .{};
        var file_dialog_context: *imgui.ImGuiFileDialog = undefined;
        var controller: core.Controller = undefined;
        var camera_director: core.CameraDirector = .{};
        var settings: model.Settings = .{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            main_window.draw(
                testing.io,
                file_dialog_context,
                &is_open,
                &menu_bar,
                &windows,
                &match_bar,
                &views,
                &details,
                &playback_controls,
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
    Test.file_dialog_context = imgui.IGFD_Create() orelse @panic("Failed to create file dialog context.");
    defer imgui.IGFD_Destroy(Test.file_dialog_context);
    Test.controller = .init(testing.allocator);
    defer Test.controller.deinit();
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should close the UI when window close button is clicked" {
    const Test = struct {
        var main_window: ui.MainWindow = .{};
        var is_open = true;
        var menu_bar: ui.MenuBar = .{};
        var windows: ui.Windows = .{};
        const match_bar = ui.MatchBar{};
        var views: ui.Views = .{};
        const details = ui.Details{};
        var playback_controls: ui.PlaybackControls(.{}) = .{};
        var file_dialog_context: *imgui.ImGuiFileDialog = undefined;
        var controller: core.Controller = undefined;
        var camera_director: core.CameraDirector = .{};
        var settings: model.Settings = .{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            if (!is_open) {
                return;
            }
            main_window.draw(
                testing.io,
                file_dialog_context,
                &is_open,
                &menu_bar,
                &windows,
                &match_bar,
                &views,
                &details,
                &playback_controls,
                &controller,
                &camera_director,
                &settings,
                .loading,
                0,
            );
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            try testing.expectEqual(true, is_open);
            ctx.windowClose("###main_window");
            try testing.expectEqual(false, is_open);
        }
    };
    Test.file_dialog_context = imgui.IGFD_Create() orelse @panic("Failed to create file dialog context.");
    defer imgui.IGFD_Destroy(Test.file_dialog_context);
    Test.controller = .init(testing.allocator);
    defer Test.controller.deinit();
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should draw match bar only when show in main window is enabled in settings" {
    const Test = struct {
        var main_window: ui.MainWindow = .{};
        var is_open = true;
        var menu_bar: ui.MenuBar = .{};
        var windows: ui.Windows = .{};
        const match_bar = ui.MatchBar{};
        var views: ui.Views = .{};
        const details = ui.Details{};
        var playback_controls: ui.PlaybackControls(.{}) = .{};
        var file_dialog_context: *imgui.ImGuiFileDialog = undefined;
        var controller: core.Controller = undefined;
        var camera_director: core.CameraDirector = .{};
        var settings: model.Settings = .{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            main_window.draw(
                testing.io,
                file_dialog_context,
                &is_open,
                &menu_bar,
                &windows,
                &match_bar,
                &views,
                &details,
                &playback_controls,
                &controller,
                &camera_director,
                &settings,
                .loading,
                0,
            );
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("###main_window");

            settings.match_bar.show_in_main_window = true;
            ctx.yield(1);
            try ctx.expectItemExists("match_bar");

            settings.match_bar.show_in_main_window = false;
            ctx.yield(3); // Test engine caches item lookups for 2 frames.
            try ctx.expectItemNotExists("match_bar");
        }
    };
    Test.file_dialog_context = imgui.IGFD_Create() orelse @panic("Failed to create file dialog context.");
    defer imgui.IGFD_Destroy(Test.file_dialog_context);
    Test.controller = .init(testing.allocator);
    defer Test.controller.deinit();
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should draw only the details table instead of views when views window is open" {
    const Test = struct {
        var main_window: ui.MainWindow = .{};
        var is_open = true;
        var menu_bar: ui.MenuBar = .{};
        var windows: ui.Windows = .{};
        const match_bar = ui.MatchBar{};
        var views: ui.Views = .{};
        const details = ui.Details{};
        var playback_controls: ui.PlaybackControls(.{}) = .{};
        var file_dialog_context: *imgui.ImGuiFileDialog = undefined;
        var controller: core.Controller = undefined;
        var camera_director: core.CameraDirector = .{};
        var settings: model.Settings = .{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            main_window.draw(
                testing.io,
                file_dialog_context,
                &is_open,
                &menu_bar,
                &windows,
                &match_bar,
                &views,
                &details,
                &playback_controls,
                &controller,
                &camera_director,
                &settings,
                .loading,
                0,
            );
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef(ctx.windowInfo("//###main_window/views", 0).ID);

            try ctx.expectItemExists("front");
            try ctx.expectItemExists("details");
            try ctx.expectItemNotExists("table/$$0/Property");

            windows.is_open.set(.views, true);
            ctx.yield(3); // Test engine caches item lookups for 2 frames.
            try ctx.expectItemNotExists("front");
            try ctx.expectItemNotExists("details");
            try ctx.expectItemExists("table/$$0/Property");
        }
    };
    Test.file_dialog_context = imgui.IGFD_Create() orelse @panic("Failed to create file dialog context.");
    defer imgui.IGFD_Destroy(Test.file_dialog_context);
    Test.controller = .init(testing.allocator);
    defer Test.controller.deinit();
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}
