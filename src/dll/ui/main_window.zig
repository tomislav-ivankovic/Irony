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
        io: std.Io,
        file_dialog_context: *imgui.ImGuiFileDialog,
        is_open: *bool,
        windows: *ui.Windows,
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

        self.drawMenuBar(
            io,
            file_dialog_context,
            is_open,
            windows,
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
        io: std.Io,
        file_dialog_context: *imgui.ImGuiFileDialog,
        is_open: *bool,
        windows: *ui.Windows,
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

        self.file_menu.draw(io, file_dialog_context, controller, is_open);
        self.view.camera.drawMenuBar();
        ui.drawCameraMenu(camera_director);
        windows.drawMenuBar();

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

const testing = std.testing;

test "should show file name and unsaved changes indicator in window title" {
    const Test = struct {
        var main_window: ui.MainWindow = .{};
        var is_open = true;
        var windows: ui.Windows = .{};
        var file_dialog_context: *imgui.ImGuiFileDialog = undefined;
        var controller: core.Controller = undefined;
        var camera_director: core.CameraDirector = .{};
        var settings: model.Settings = .{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            main_window.draw(
                testing.io,
                file_dialog_context,
                &is_open,
                &windows,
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
        var windows: ui.Windows = .{};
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
                &windows,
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

test "should draw memory usage and version info only when enabled in settings" {
    const Test = struct {
        var main_window: ui.MainWindow = .{};
        var is_open = true;
        var windows: ui.Windows = .{};
        var file_dialog_context: *imgui.ImGuiFileDialog = undefined;
        var controller: core.Controller = undefined;
        var camera_director: core.CameraDirector = .{};
        var settings: model.Settings = .{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            main_window.draw(
                testing.io,
                file_dialog_context,
                &is_open,
                &windows,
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
    Test.file_dialog_context = imgui.IGFD_Create() orelse @panic("Failed to create file dialog context.");
    defer imgui.IGFD_Destroy(Test.file_dialog_context);
    Test.controller = .init(testing.allocator);
    defer Test.controller.deinit();
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should draw match bar only when enabled in settings" {
    const Test = struct {
        var main_window: ui.MainWindow = .{};
        var is_open = true;
        var windows: ui.Windows = .{};
        var file_dialog_context: *imgui.ImGuiFileDialog = undefined;
        var controller: core.Controller = undefined;
        var camera_director: core.CameraDirector = .{};
        var settings: model.Settings = .{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            main_window.draw(
                testing.io,
                file_dialog_context,
                &is_open,
                &windows,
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
    Test.file_dialog_context = imgui.IGFD_Create() orelse @panic("Failed to create file dialog context.");
    defer imgui.IGFD_Destroy(Test.file_dialog_context);
    Test.controller = .init(testing.allocator);
    defer Test.controller.deinit();
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}
