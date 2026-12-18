const std = @import("std");
const imgui = @import("imgui");
const build_info = @import("build_info");
const sdk = @import("../../sdk/root.zig");
const core = @import("../core/root.zig");
const game = @import("../game/root.zig");
const model = @import("../model/root.zig");
const ui = @import("root.zig");

pub const Windows = struct {
    is_open: std.EnumArray(Window, bool) = .initFill(false),

    const Self = @This();
    pub const Window = enum {
        settings,
        tai,
        save_states,
        simulation,
        details,
        game_memory,
        captured_frame,
        logs,
        about,

        pub fn getName(self: Window) [:0]const u8 {
            return switch (self) {
                .settings => "Settings",
                .tai => "Tool Assisted Input",
                .save_states => "Save States",
                .simulation => "Simulation",
                .details => "Details",
                .game_memory => "Game Memory",
                .captured_frame => "Captured Frame",
                .logs => "Logs",
                .about => "About",
            };
        }

        fn getShortcut(self: Window) ?Shortcut {
            return switch (self) {
                .settings => .{
                    .key_chord = imgui.ImGuiMod_Ctrl | imgui.ImGuiMod_Alt | imgui.ImGuiKey_S,
                    .label = "Ctrl + Alt + S",
                },
                .tai => .{ .key_chord = imgui.ImGuiMod_Ctrl | imgui.ImGuiKey_T, .label = "Ctrl + T" },
                .save_states => .{ .key_chord = imgui.ImGuiMod_Ctrl | imgui.ImGuiKey_L, .label = "Ctrl + L" },
                .simulation => .{ .key_chord = imgui.ImGuiMod_Ctrl | imgui.ImGuiKey_G, .label = "Ctrl + G" },
                .details => .{ .key_chord = imgui.ImGuiMod_Ctrl | imgui.ImGuiKey_D, .label = "Ctrl + D" },
                .game_memory, .captured_frame, .logs, .about => null,
            };
        }
    };
    const Shortcut = struct {
        key_chord: imgui.ImGuiKeyChord,
        label: [:0]const u8,
    };
    const WindowConfig = struct {
        size: ?imgui.ImVec2 = null,
        min_size: ?imgui.ImVec2 = null,
        flags: imgui.ImGuiWindowFlags = 0,
    };

    pub fn handleToggleShortcuts(self: *Self) void {
        if (imgui.igGetTopMostPopupModal() != null) {
            return;
        }
        for (std.enums.values(Window)) |window| {
            const shortcut = window.getShortcut() orelse continue;
            if (!imgui.igShortcut_Nil(shortcut.key_chord, imgui.ImGuiInputFlags_RouteGlobal)) {
                continue;
            }
            const is_open = self.is_open.getPtr(window);
            is_open.* = !is_open.*;
        }
    }

    pub fn drawMenuBar(self: *Self) void {
        self.drawWindowMenu();
        self.drawHelpMenu();
    }

    fn drawWindowMenu(self: *Self) void {
        if (!imgui.igBeginMenu("Window", true)) {
            return;
        }
        defer imgui.igEndMenu();
        self.drawMenuItem(.settings);
        imgui.igSeparator();
        self.drawMenuItem(.tai);
        self.drawMenuItem(.save_states);
        self.drawMenuItem(.simulation);
        self.drawMenuItem(.details);
        imgui.igSeparator();
        self.drawMenuItem(.game_memory);
        self.drawMenuItem(.captured_frame);
    }

    fn drawHelpMenu(self: *Self) void {
        if (!imgui.igBeginMenu("Help", true)) {
            return;
        }
        defer imgui.igEndMenu();
        self.drawMenuItem(.logs);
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
        self.drawMenuItem(.about);
    }

    fn drawMenuItem(self: *Self, window: Window) void {
        const shortcut_label = if (window.getShortcut()) |shortcut| shortcut.label.ptr else null;
        if (!imgui.igMenuItem_Bool(window.getName(), shortcut_label, false, true)) {
            return;
        }
        self.is_open.set(window, true);
        imgui.igSetWindowFocus_Str(window.getName());
    }

    pub fn draw(
        self: *Self,
        io: std.Io,
        comptime buffer_logger: type,
        ui_settings: *ui.Settings,
        ui_tai: *ui.Tai,
        simulation_controls: *ui.SimulationControls,
        logs: *ui.Logs,
        details: *const ui.Details,
        settings: *model.Settings,
        controller: *core.Controller,
        tai: *core.ToolAssistedInput,
        tai_coordinator: *core.TaiRecordingCoordinator,
        save_states: *core.SaveStates(.{}),
        simulation: *core.Simulation,
        game_memory: *const game.Memory(build_info.game),
    ) void {
        self.drawWindow(
            .settings,
            .{ .size = .{ .x = 720, .y = 480 }, .flags = imgui.ImGuiWindowFlags_HorizontalScrollbar },
            ui.Settings.draw,
            .{ ui_settings, io, settings },
        );
        self.drawWindow(
            .tai,
            .{ .size = .{ .x = 520, .y = 640 } },
            ui.Tai.draw,
            .{ ui_tai, controller, tai, tai_coordinator, save_states },
        );
        self.drawWindow(
            .save_states,
            .{ .size = .{ .x = 400, .y = 360 } },
            ui.drawSaveStates,
            .{save_states},
        );
        self.drawWindow(
            .simulation,
            .{ .min_size = .{ .x = 0, .y = 0 }, .flags = imgui.ImGuiWindowFlags_AlwaysAutoResize },
            ui.SimulationControls.draw,
            .{ simulation_controls, simulation },
        );
        self.drawWindow(
            .details,
            .{ .size = .{ .x = 400, .y = 600 } },
            ui.Details.draw,
            .{ details, &settings.details },
        );
        self.drawWindow(
            .logs,
            .{ .size = .{ .x = 600, .y = 600 }, .flags = imgui.ImGuiWindowFlags_HorizontalScrollbar },
            ui.Logs.draw,
            .{ logs, buffer_logger },
        );
        self.drawWindow(
            .game_memory,
            .{ .size = .{ .x = 600, .y = 600 }, .flags = imgui.ImGuiWindowFlags_HorizontalScrollbar },
            ui.drawGameMemory,
            .{ build_info.game, game_memory },
        );
        self.drawWindow(
            .captured_frame,
            .{ .size = .{ .x = 600, .y = 600 }, .flags = imgui.ImGuiWindowFlags_HorizontalScrollbar },
            ui.drawCapturedFrame,
            .{controller.getCurrentFrame()},
        );
        self.drawWindow(
            .about,
            .{ .size = .{ .x = 420, .y = 360 }, .flags = imgui.ImGuiWindowFlags_HorizontalScrollbar },
            ui.drawAbout,
            .{ io, ui.AboutConfig{} },
        );
    }

    fn drawWindow(
        self: *Self,
        window: Window,
        config: WindowConfig,
        comptime drawContent: anytype,
        args: anytype,
    ) void {
        const is_open = self.is_open.getPtr(window);
        if (!is_open.*) {
            return;
        }

        const display_size = imgui.igGetIO_Nil().*.DisplaySize;
        imgui.igSetNextWindowPos(
            .{ .x = 0.5 * display_size.x, .y = 0.5 * display_size.y },
            imgui.ImGuiCond_FirstUseEver,
            .{ .x = 0.5, .y = 0.5 },
        );
        if (config.size) |size| {
            imgui.igSetNextWindowSize(size, imgui.ImGuiCond_FirstUseEver);
        }

        if (config.min_size) |min_size| imgui.igPushStyleVar_Vec2(imgui.ImGuiStyleVar_WindowMinSize, min_size);
        const render_content = imgui.igBegin(window.getName(), is_open, config.flags);
        if (config.min_size != null) imgui.igPopStyleVar(1);
        defer imgui.igEnd();
        if (!render_content) {
            return;
        }

        @call(.auto, drawContent, args);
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

test "should draw only the windows that are open" {
    const logger = sdk.log.BufferLogger(.{
        .level = .debug,
        .time_zone = .utc,
        .buffer_size = 4096,
        .max_entries = 64,
    });
    logger.setIo(testing.io);
    const Test = struct {
        var windows: Windows = .{};
        var ui_settings: ui.Settings = undefined;
        var ui_tai: ui.Tai = undefined;
        var simulation_controls: ui.SimulationControls = .{};
        var logs: ui.Logs = .{};
        const details = ui.Details{};
        var settings: model.Settings = .{};
        var controller: core.Controller = undefined;
        var tai: core.ToolAssistedInput = undefined;
        var tai_coordinator: core.TaiRecordingCoordinator = .{};
        var save_states: core.SaveStates(.{}) = undefined;
        var simulation: core.Simulation = .{};
        const game_memory = std.mem.zeroes(game.Memory(build_info.game));

        fn guiFunction(_: sdk.ui.TestContext) !void {
            windows.draw(
                testing.io,
                logger,
                &ui_settings,
                &ui_tai,
                &simulation_controls,
                &logs,
                &details,
                &settings,
                &controller,
                &tai,
                &tai_coordinator,
                &save_states,
                &simulation,
                &game_memory,
            );
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            for (std.enums.values(Windows.Window)) |window| {
                try ctx.expectItemNotExistsFmt("//{s}", .{window.getName()});
            }

            windows.is_open.set(.tai, true);
            windows.is_open.set(.logs, true);
            ctx.yield(3); // Test engine caches item lookups for 2 frames.
            for (std.enums.values(Windows.Window)) |window| {
                switch (window) {
                    .tai, .logs => try ctx.expectItemExistsFmt("//{s}", .{window.getName()}),
                    else => try ctx.expectItemNotExistsFmt("//{s}", .{window.getName()}),
                }
            }

            windows.is_open = .initFill(true);
            ctx.yield(1);
            for (std.enums.values(Windows.Window)) |window| {
                try ctx.expectItemExistsFmt("//{s}", .{window.getName()});
            }
        }
    };
    Test.ui_settings = .init(testing.allocator);
    defer Test.ui_settings.deinit();
    Test.ui_tai = .init(testing.allocator);
    defer Test.ui_tai.deinit();
    Test.controller = .init(testing.allocator);
    defer Test.controller.deinit();
    Test.tai = .init(testing.allocator);
    defer Test.tai.deinit();
    Test.save_states = .init(testing.allocator);
    defer Test.save_states.deinit();
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should close the window when its close button is clicked" {
    const logger = sdk.log.BufferLogger(.{
        .level = .debug,
        .time_zone = .utc,
        .buffer_size = 4096,
        .max_entries = 64,
    });
    logger.setIo(testing.io);
    const Test = struct {
        var windows: Windows = .{};
        var ui_settings: ui.Settings = undefined;
        var ui_tai: ui.Tai = undefined;
        var simulation_controls: ui.SimulationControls = .{};
        var logs: ui.Logs = .{};
        const details = ui.Details{};
        var settings: model.Settings = .{};
        var controller: core.Controller = undefined;
        var tai: core.ToolAssistedInput = undefined;
        var tai_coordinator: core.TaiRecordingCoordinator = .{};
        var save_states: core.SaveStates(.{}) = undefined;
        var simulation: core.Simulation = .{};
        const game_memory = std.mem.zeroes(game.Memory(build_info.game));

        fn guiFunction(_: sdk.ui.TestContext) !void {
            windows.draw(
                testing.io,
                logger,
                &ui_settings,
                &ui_tai,
                &simulation_controls,
                &logs,
                &details,
                &settings,
                &controller,
                &tai,
                &tai_coordinator,
                &save_states,
                &simulation,
                &game_memory,
            );
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            try testing.expectEqual(true, windows.is_open.get(.save_states));
            ctx.windowClose("//Save States");
            try testing.expectEqual(false, windows.is_open.get(.save_states));
        }
    };
    Test.windows.is_open.set(.save_states, true);
    Test.ui_settings = .init(testing.allocator);
    defer Test.ui_settings.deinit();
    Test.ui_tai = .init(testing.allocator);
    defer Test.ui_tai.deinit();
    Test.controller = .init(testing.allocator);
    defer Test.controller.deinit();
    Test.tai = .init(testing.allocator);
    defer Test.tai.deinit();
    Test.save_states = .init(testing.allocator);
    defer Test.save_states.deinit();
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should open windows when window menu items are clicked" {
    const Test = struct {
        var windows: Windows = .{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            _ = imgui.igBegin("Window", null, imgui.ImGuiWindowFlags_MenuBar);
            defer imgui.igEnd();
            if (!imgui.igBeginMenuBar()) return;
            defer imgui.igEndMenuBar();
            windows.drawMenuBar();
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("Window");

            try testing.expectEqual(false, windows.is_open.get(.settings));
            ctx.menuClick("Window/Settings");
            try testing.expectEqual(true, windows.is_open.get(.settings));

            try testing.expectEqual(false, windows.is_open.get(.tai));
            ctx.menuClick("Window/Tool Assisted Input");
            try testing.expectEqual(true, windows.is_open.get(.tai));

            try testing.expectEqual(false, windows.is_open.get(.save_states));
            ctx.menuClick("Window/Save States");
            try testing.expectEqual(true, windows.is_open.get(.save_states));

            try testing.expectEqual(false, windows.is_open.get(.simulation));
            ctx.menuClick("Window/Simulation");
            try testing.expectEqual(true, windows.is_open.get(.simulation));

            try testing.expectEqual(false, windows.is_open.get(.details));
            ctx.menuClick("Window/Details");
            try testing.expectEqual(true, windows.is_open.get(.details));

            try testing.expectEqual(false, windows.is_open.get(.game_memory));
            ctx.menuClick("Window/Game Memory");
            try testing.expectEqual(true, windows.is_open.get(.game_memory));

            try testing.expectEqual(false, windows.is_open.get(.captured_frame));
            ctx.menuClick("Window/Captured Frame");
            try testing.expectEqual(true, windows.is_open.get(.captured_frame));
        }
    };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should open windows when help menu items are clicked" {
    const Test = struct {
        var windows: Windows = .{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            _ = imgui.igBegin("Window", null, imgui.ImGuiWindowFlags_MenuBar);
            defer imgui.igEnd();
            if (!imgui.igBeginMenuBar()) return;
            defer imgui.igEndMenuBar();
            windows.drawMenuBar();
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("Window");

            try testing.expectEqual(false, windows.is_open.get(.logs));
            ctx.menuClick("Help/Logs");
            try testing.expectEqual(true, windows.is_open.get(.logs));

            try testing.expectEqual(false, windows.is_open.get(.about));
            ctx.menuClick("Help/About");
            try testing.expectEqual(true, windows.is_open.get(.about));
        }
    };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should focus already open window when its menu item is clicked" {
    const Test = struct {
        var windows: Windows = .{};
        var is_details_window_focused = false;

        fn guiFunction(_: sdk.ui.TestContext) !void {
            {
                _ = imgui.igBegin("Window", null, imgui.ImGuiWindowFlags_MenuBar);
                defer imgui.igEnd();
                if (imgui.igBeginMenuBar()) {
                    defer imgui.igEndMenuBar();
                    windows.drawMenuBar();
                }
            }
            _ = imgui.igBegin("Details", null, 0);
            is_details_window_focused = imgui.igIsWindowFocused(0);
            imgui.igEnd();
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("Window");
            ctx.windowFocus("", 0);
            try testing.expectEqual(false, is_details_window_focused);

            ctx.menuClick("Window/Details");
            try testing.expectEqual(true, is_details_window_focused);
        }
    };
    Test.windows.is_open.set(.details, true);
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should toggle windows when window keyboard shortcuts are pressed" {
    const Test = struct {
        var windows: Windows = .{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            windows.handleToggleShortcuts();
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            try testing.expectEqual(false, windows.is_open.get(.settings));
            ctx.keyPress(imgui.ImGuiMod_Ctrl | imgui.ImGuiMod_Alt | imgui.ImGuiKey_S, 1);
            try testing.expectEqual(true, windows.is_open.get(.settings));
            ctx.keyPress(imgui.ImGuiMod_Ctrl | imgui.ImGuiMod_Alt | imgui.ImGuiKey_S, 1);
            try testing.expectEqual(false, windows.is_open.get(.settings));

            try testing.expectEqual(false, windows.is_open.get(.tai));
            ctx.keyPress(imgui.ImGuiMod_Ctrl | imgui.ImGuiKey_T, 1);
            try testing.expectEqual(true, windows.is_open.get(.tai));
            ctx.keyPress(imgui.ImGuiMod_Ctrl | imgui.ImGuiKey_T, 1);
            try testing.expectEqual(false, windows.is_open.get(.tai));

            try testing.expectEqual(false, windows.is_open.get(.save_states));
            ctx.keyPress(imgui.ImGuiMod_Ctrl | imgui.ImGuiKey_L, 1);
            try testing.expectEqual(true, windows.is_open.get(.save_states));
            ctx.keyPress(imgui.ImGuiMod_Ctrl | imgui.ImGuiKey_L, 1);
            try testing.expectEqual(false, windows.is_open.get(.save_states));

            try testing.expectEqual(false, windows.is_open.get(.simulation));
            ctx.keyPress(imgui.ImGuiMod_Ctrl | imgui.ImGuiKey_G, 1);
            try testing.expectEqual(true, windows.is_open.get(.simulation));
            ctx.keyPress(imgui.ImGuiMod_Ctrl | imgui.ImGuiKey_G, 1);
            try testing.expectEqual(false, windows.is_open.get(.simulation));

            try testing.expectEqual(false, windows.is_open.get(.details));
            ctx.keyPress(imgui.ImGuiMod_Ctrl | imgui.ImGuiKey_D, 1);
            try testing.expectEqual(true, windows.is_open.get(.details));
            ctx.keyPress(imgui.ImGuiMod_Ctrl | imgui.ImGuiKey_D, 1);
            try testing.expectEqual(false, windows.is_open.get(.details));
        }
    };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should not toggle windows when window keyboard shortcuts are pressed while a modal popup is open" {
    const Test = struct {
        var windows: Windows = .{};
        var open_modal = false;

        fn guiFunction(_: sdk.ui.TestContext) !void {
            windows.handleToggleShortcuts();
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
            try testing.expectEqual(false, windows.is_open.get(.settings));
            ctx.keyPress(imgui.ImGuiMod_Ctrl | imgui.ImGuiKey_T, 1);
            try testing.expectEqual(false, windows.is_open.get(.tai));
            ctx.keyPress(imgui.ImGuiMod_Ctrl | imgui.ImGuiKey_L, 1);
            try testing.expectEqual(false, windows.is_open.get(.save_states));
            ctx.keyPress(imgui.ImGuiMod_Ctrl | imgui.ImGuiKey_G, 1);
            try testing.expectEqual(false, windows.is_open.get(.simulation));
            ctx.keyPress(imgui.ImGuiMod_Ctrl | imgui.ImGuiKey_D, 1);
            try testing.expectEqual(false, windows.is_open.get(.details));

            ctx.popupCloseAll();
            ctx.keyPress(imgui.ImGuiMod_Ctrl | imgui.ImGuiKey_T, 1);
            try testing.expectEqual(true, windows.is_open.get(.tai));
        }
    };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}
