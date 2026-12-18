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
        self.drawContent(
            io,
            file_dialog_context,
            is_ui_open,
            windows,
            view_camera,
            controller,
            camera_director,
            settings,
            latest_version,
            memory_usage,
            false,
        );
    }

    pub fn drawMain(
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
        const extra_bottom_space = @round(0.1 * imgui.igGetFontSize());
        imgui.igPushStyleVarY(
            imgui.ImGuiStyleVar_FramePadding,
            imgui.igGetStyle().*.FramePadding.y + (0.5 * extra_bottom_space),
        );
        imgui.igPushStyleColor_Vec4(imgui.ImGuiCol_WindowBg, imgui.igGetStyle().*.Colors[imgui.ImGuiCol_PopupBg]);
        imgui.igPushStyleColor_Vec4(imgui.ImGuiCol_MenuBarBg, .{ .x = 0, .y = 0, .z = 0, .w = 0 });
        const is_open = imgui.igBeginMainMenuBar();
        imgui.igPopStyleColor(2);
        imgui.igPopStyleVar(1);
        if (!is_open) {
            return;
        }
        defer imgui.igEndMainMenuBar();
        imgui.igSetCursorPosY(imgui.igGetCursorPosY() - (0.5 * extra_bottom_space));
        imgui.ImGuiStorage_SetFloat(imgui.igGetStateStorage(), extra_bottom_space_storage_id, extra_bottom_space);
        self.drawContent(
            io,
            file_dialog_context,
            is_ui_open,
            windows,
            view_camera,
            controller,
            camera_director,
            settings,
            latest_version,
            memory_usage,
            true,
        );
    }

    fn drawContent(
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
        draw_close_button: bool,
    ) void {
        self.file_menu.draw(io, file_dialog_context, controller, is_ui_open);
        view_camera.drawMenuBar();
        ui.drawCameraMenu(camera_director);
        windows.drawMenuBar();

        if (!settings.show_memory_usage and !settings.show_version_info and !draw_close_button) {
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
        if (draw_close_button) {
            drawCloseButton(is_ui_open);
        }
        const right_side_end_x = imgui.igGetCursorPosX() - imgui.igGetStyle().*.ItemSpacing.x;
        self.right_side_width = right_side_end_x - right_side_start_x;
    }

    fn drawCloseButton(is_ui_open: *bool) void {
        pushBottomSpaceItemSpacing();
        const clicked = imgui.igMenuItem_Bool(" ❌ ###close", null, false, true);
        imgui.igPopStyleVar(1);
        if (clicked) {
            is_ui_open.* = false;
        }
        if (imgui.igIsItemHovered(0)) {
            imgui.igSetTooltip("Close UI [Tab]");
        }
    }
};

const extra_bottom_space_storage_id: imgui.ImGuiID = std.hash.Crc32.hash("menu_bar_bottom_space");

pub fn beginMenuBarMenu(label: [:0]const u8) bool {
    pushBottomSpaceItemSpacing();
    defer imgui.igPopStyleVar(1);
    return imgui.igBeginMenu(label, true);
}

pub fn endMenuBarMenu() void {
    imgui.igEndMenu();
}

fn pushBottomSpaceItemSpacing() void {
    const bottom_space = imgui.ImGuiStorage_GetFloat(imgui.igGetStateStorage(), extra_bottom_space_storage_id, 0);
    const item_spacing = imgui.igGetStyle().*.ItemSpacing.y;
    imgui.igPushStyleVarY(imgui.ImGuiStyleVar_ItemSpacing, item_spacing + (2 * bottom_space));
}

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

test "should draw close button only in main menu bar" {
    const Test = struct {
        var menu_bar: MenuBar = .{};
        var is_ui_open = true;
        var windows: ui.Windows = .{};
        var view_camera: ui.ViewCamera = .{};
        var file_dialog_context: *imgui.ImGuiFileDialog = undefined;
        var controller: core.Controller = undefined;
        var camera_director: core.CameraDirector = .{};
        const settings = model.GeneralSettings.Ui{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            menu_bar.drawMain(
                testing.io,
                file_dialog_context,
                &is_ui_open,
                &windows,
                &view_camera,
                &controller,
                &camera_director,
                &settings,
                .loading,
                0,
            );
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
                0,
            );
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            try ctx.expectItemExists("//##MainMenuBar/##MenuBar/###close");
            try ctx.expectItemNotExists("//Window/##MenuBar/###close");
        }
    };
    Test.file_dialog_context = imgui.IGFD_Create() orelse @panic("Failed to create file dialog context.");
    defer imgui.IGFD_Destroy(Test.file_dialog_context);
    Test.controller = .init(testing.allocator);
    defer Test.controller.deinit();
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should close the UI when main menu bar close button is clicked" {
    const Test = struct {
        var menu_bar: MenuBar = .{};
        var is_ui_open = true;
        var windows: ui.Windows = .{};
        var view_camera: ui.ViewCamera = .{};
        var file_dialog_context: *imgui.ImGuiFileDialog = undefined;
        var controller: core.Controller = undefined;
        var camera_director: core.CameraDirector = .{};
        const settings = model.GeneralSettings.Ui{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            menu_bar.drawMain(
                testing.io,
                file_dialog_context,
                &is_ui_open,
                &windows,
                &view_camera,
                &controller,
                &camera_director,
                &settings,
                .loading,
                0,
            );
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            try testing.expectEqual(true, is_ui_open);
            ctx.itemClick("//##MainMenuBar/##MenuBar/###close", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(false, is_ui_open);
        }
    };
    Test.file_dialog_context = imgui.IGFD_Create() orelse @panic("Failed to create file dialog context.");
    defer imgui.IGFD_Destroy(Test.file_dialog_context);
    Test.controller = .init(testing.allocator);
    defer Test.controller.deinit();
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should place main menu bar items above the center of the bar" {
    const Test = struct {
        var menu_bar: MenuBar = .{};
        var is_ui_open = true;
        var windows: ui.Windows = .{};
        var view_camera: ui.ViewCamera = .{};
        var file_dialog_context: *imgui.ImGuiFileDialog = undefined;
        var controller: core.Controller = undefined;
        var camera_director: core.CameraDirector = .{};
        const settings = model.GeneralSettings.Ui{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            menu_bar.drawMain(
                testing.io,
                file_dialog_context,
                &is_ui_open,
                &windows,
                &view_camera,
                &controller,
                &camera_director,
                &settings,
                .loading,
                0,
            );
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            const bar = ctx.windowInfo("//##MainMenuBar", 0).RectFull;
            const item = ctx.itemInfo("//##MainMenuBar/##MenuBar/###close", 0).RectFull;
            const bar_center = 0.5 * (bar.Min.y + bar.Max.y);
            const item_center = 0.5 * (item.Min.y + item.Max.y);
            try testing.expect(item_center < bar_center);
        }
    };
    Test.file_dialog_context = imgui.IGFD_Create() orelse @panic("Failed to create file dialog context.");
    defer imgui.IGFD_Destroy(Test.file_dialog_context);
    Test.controller = .init(testing.allocator);
    defer Test.controller.deinit();
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should react to clicks in the extra space at the bottom of the main menu bar" {
    const Test = struct {
        var menu_bar: MenuBar = .{};
        var is_ui_open = true;
        var windows: ui.Windows = .{};
        var view_camera: ui.ViewCamera = .{};
        var file_dialog_context: *imgui.ImGuiFileDialog = undefined;
        var controller: core.Controller = undefined;
        var camera_director: core.CameraDirector = .{};
        const settings = model.GeneralSettings.Ui{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            menu_bar.drawMain(
                testing.io,
                file_dialog_context,
                &is_ui_open,
                &windows,
                &view_camera,
                &controller,
                &camera_director,
                &settings,
                .loading,
                0,
            );
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            const bar = ctx.windowInfo("//##MainMenuBar", 0).RectFull;
            const bottom_y = bar.Max.y - 1.5;

            const file = ctx.itemInfo("//##MainMenuBar/##MenuBar/File", 0).RectFull;
            ctx.mouseMoveToPos(.{ .x = 0.5 * (file.Min.x + file.Max.x), .y = bottom_y });
            ctx.mouseClick(imgui.ImGuiMouseButton_Left);
            try ctx.expectItemExists("//###Menu_00/New");
            ctx.keyPress(imgui.ImGuiKey_Escape, 1);

            const close = ctx.itemInfo("//##MainMenuBar/##MenuBar/###close", 0).RectFull;
            try testing.expectEqual(true, is_ui_open);
            ctx.mouseMoveToPos(.{ .x = 0.5 * (close.Min.x + close.Max.x), .y = bottom_y });
            ctx.mouseClick(imgui.ImGuiMouseButton_Left);
            try testing.expectEqual(false, is_ui_open);
        }
    };
    Test.file_dialog_context = imgui.IGFD_Create() orelse @panic("Failed to create file dialog context.");
    defer imgui.IGFD_Destroy(Test.file_dialog_context);
    Test.controller = .init(testing.allocator);
    defer Test.controller.deinit();
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}
