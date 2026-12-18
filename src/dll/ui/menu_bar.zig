const std = @import("std");
const imgui = @import("imgui");
const build_info = @import("build_info");
const sdk = @import("../../sdk/root.zig");
const core = @import("../core/root.zig");
const model = @import("../model/root.zig");
const ui = @import("root.zig");

pub const MenuBar = struct {
    file_menu: ui.FileMenu(.{}) = .{},
    right_side_width: f32 = 0,

    const Self = @This();

    pub fn update(self: *Self, io: std.Io, controller: *core.Controller) void {
        self.file_menu.update(io, controller);
    }

    pub fn draw(
        self: *Self,
        io: std.Io,
        file_dialog_context: *imgui.ImGuiFileDialog,
        is_ui_open: *bool,
        windows: *ui.Windows,
        view_camera: *ui.ViewCamera,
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

        self.file_menu.draw(io, file_dialog_context, controller, is_ui_open);
        view_camera.drawMenuBar();
        ui.drawCameraMenu(camera_director);
        windows.drawMenuBar();

        if (!settings.show_memory_usage and !settings.show_version_info) {
            return;
        }

        const available_size = imgui.igGetContentRegionAvail();
        const empty_space_width = @max(available_size.x - self.right_side_width, 0);
        imgui.igSetCursorPosX(imgui.igGetCursorPosX() + empty_space_width);

        const right_side_start_x = imgui.igGetCursorPosX();
        if (settings.show_memory_usage) {
            ui.drawMemoryUsage(memory_usage);
        }
        if (settings.show_version_info) {
            ui.drawVersionInfo(latest_version, .{});
        }
        const right_side_end_x = imgui.igGetCursorPosX() - imgui.igGetStyle().*.ItemSpacing.x;
        self.right_side_width = right_side_end_x - right_side_start_x;
    }
};

const testing = std.testing;

test "should draw memory usage and version info only when enabled in settings" {
    const Test = struct {
        var menu_bar: MenuBar = .{};
        var is_ui_open = true;
        var windows: ui.Windows = .{};
        var view_camera: ui.ViewCamera = .{};
        var file_dialog_context: *imgui.ImGuiFileDialog = undefined;
        var controller: core.Controller = undefined;
        var camera_director: core.CameraDirector = .{};
        var settings: model.GeneralSettings.Ui = .{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            _ = imgui.igBegin("Window", null, imgui.ImGuiWindowFlags_MenuBar);
            defer imgui.igEnd();
            menu_bar.draw(
                testing.io,
                file_dialog_context,
                &is_ui_open,
                &windows,
                &view_camera,
                &controller,
                &camera_director,
                &settings,
                .loading,
                123,
            );
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("Window");

            settings.show_memory_usage = true;
            settings.show_version_info = true;
            ctx.yield(1);
            try ctx.expectItemExists("##MenuBar/123 B");
            try ctx.expectItemExists("##MenuBar/v" ++ build_info.version);

            settings.show_memory_usage = false;
            settings.show_version_info = true;
            ctx.yield(3); // Test engine caches item lookups for 2 frames.
            try ctx.expectItemNotExists("##MenuBar/123 B");
            try ctx.expectItemExists("##MenuBar/v" ++ build_info.version);

            settings.show_memory_usage = true;
            settings.show_version_info = false;
            ctx.yield(3); // Test engine caches item lookups for 2 frames.
            try ctx.expectItemExists("##MenuBar/123 B");
            try ctx.expectItemNotExists("##MenuBar/v" ++ build_info.version);

            settings.show_memory_usage = false;
            settings.show_version_info = false;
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
