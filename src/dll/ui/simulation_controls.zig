const std = @import("std");
const imgui = @import("imgui");
const sdk = @import("../../sdk/root.zig");
const core = @import("../core/root.zig");

pub const SimulationControls = struct {
    advance_frames: usize = 60,

    const Self = @This();

    pub fn handleShortcuts(self: *const Self, simulation: *core.Simulation) void {
        if (imgui.igGetTopMostPopupModal() != null) {
            return;
        }
        handleRealtimeShortcut(simulation);
        handlePauseShortcut(simulation);
        handleSpeedShortcut(simulation);
        handleNextFrameShortcut(simulation);
        self.handleAdvanceShortcut(simulation);
    }

    pub fn draw(self: *Self, simulation: *core.Simulation) void {
        const spacing = imgui.igGetStyle().*.ItemSpacing.x;
        drawRealtimeButton(simulation);
        imgui.igSameLine(0, spacing);
        drawPauseButton(simulation);
        imgui.igSameLine(0, spacing);
        drawSpeedButton(simulation);
        imgui.igSameLine(0, 0);
        drawSpeedSelection(simulation);
        imgui.igSameLine(0, 2 * spacing);
        drawNextFrameButton(simulation);
        imgui.igSameLine(0, spacing);
        self.drawAdvanceButton(simulation);
        imgui.igSameLine(0, 0);
        self.drawAdvanceFramesInput(simulation);
    }

    fn drawRealtimeButton(simulation: *core.Simulation) void {
        const disabled = isRealtimeDisabled(simulation);
        if (disabled) imgui.igBeginDisabled(true);
        defer if (disabled) imgui.igEndDisabled();
        if (imgui.igButton(" ▶ ###realtime", .{})) {
            simulation.setMode(.realtime);
        }
        if (imgui.igIsItemHovered(0)) {
            imgui.igSetTooltip("Resume Normal Simulation [Shift + F1]");
        }
    }

    fn handleRealtimeShortcut(simulation: *core.Simulation) void {
        if (isRealtimeDisabled(simulation)) {
            return;
        }
        if (imgui.igShortcut_Nil(imgui.ImGuiMod_Shift | imgui.ImGuiKey_F1, imgui.ImGuiInputFlags_RouteGlobal)) {
            simulation.setMode(.realtime);
        }
    }

    fn isRealtimeDisabled(simulation: *const core.Simulation) bool {
        return isModeDisabled(simulation, .realtime);
    }

    fn drawPauseButton(simulation: *core.Simulation) void {
        const disabled = isPauseDisabled(simulation);
        if (disabled) imgui.igBeginDisabled(true);
        defer if (disabled) imgui.igEndDisabled();
        if (imgui.igButton(" ⏸ ###pause", .{})) {
            simulation.setMode(.paused);
        }
        if (imgui.igIsItemHovered(0)) {
            imgui.igSetTooltip("Pause Simulation [Shift + F2]");
        }
    }

    fn handlePauseShortcut(simulation: *core.Simulation) void {
        if (isPauseDisabled(simulation)) {
            return;
        }
        if (imgui.igShortcut_Nil(imgui.ImGuiMod_Shift | imgui.ImGuiKey_F2, imgui.ImGuiInputFlags_RouteGlobal)) {
            simulation.setMode(.paused);
        }
    }

    fn isPauseDisabled(simulation: *const core.Simulation) bool {
        return isModeDisabled(simulation, .paused);
    }

    fn drawSpeedButton(simulation: *core.Simulation) void {
        const disabled = isSpeedDisabled(simulation);
        if (disabled) imgui.igBeginDisabled(true);
        defer if (disabled) imgui.igEndDisabled();
        var buffer: [32]u8 = undefined;
        const label = std.mem.printSentinel(
            &buffer,
            " ⏲ {d:.2}x ###speed",
            .{simulation.speed},
            0,
        ) catch " ⏲ ###speed";
        if (imgui.igButton(label, .{})) {
            simulation.setMode(.speed);
        }
        if (imgui.igIsItemHovered(0)) {
            imgui.igSetTooltip("Simulate At %.2fx Speed [Shift + F3]", @as(f64, simulation.speed));
        }
    }

    fn handleSpeedShortcut(simulation: *core.Simulation) void {
        if (isSpeedDisabled(simulation)) {
            return;
        }
        if (imgui.igShortcut_Nil(imgui.ImGuiMod_Shift | imgui.ImGuiKey_F3, imgui.ImGuiInputFlags_RouteGlobal)) {
            simulation.setMode(.speed);
        }
    }

    fn isSpeedDisabled(simulation: *const core.Simulation) bool {
        return isModeDisabled(simulation, .speed);
    }

    fn isModeDisabled(simulation: *const core.Simulation, mode: core.Simulation.Mode) bool {
        return !simulation.is_allowed or (simulation.mode == mode and simulation.advance == null);
    }

    fn drawSpeedSelection(simulation: *core.Simulation) void {
        const combo_flags = imgui.ImGuiComboFlags_NoPreview | imgui.ImGuiComboFlags_PopupAlignLeft;
        const is_combo_open = imgui.igBeginCombo("###speed_selection", null, combo_flags);
        if (imgui.igIsItemHovered(0)) {
            imgui.igSetTooltip("Select Speed");
        }
        if (!is_combo_open) {
            return;
        }
        defer imgui.igEndCombo();
        if (imgui.igSliderFloat("###speed_slider", &simulation.speed, 0.1, 4.0, "%.2fx", 0)) {
            selectSpeedMode(simulation);
        }
        var buffer: [32]u8 = undefined;
        for ([_]f32{ 0.1, 0.25, 0.5, 0.75, 1.25, 1.5, 2.0, 4.0 }) |option| {
            const text = std.mem.printSentinel(&buffer, "{d:.2}x", .{option}, 0) catch "error";
            if (imgui.igSelectable_Bool(text, simulation.speed == option, 0, .{})) {
                simulation.speed = option;
                selectSpeedMode(simulation);
            }
        }
    }

    fn selectSpeedMode(simulation: *core.Simulation) void {
        if (!simulation.is_allowed or simulation.mode == .speed) {
            return;
        }
        simulation.setMode(.speed);
    }

    fn drawNextFrameButton(simulation: *core.Simulation) void {
        const is_held = imgui.igGetActiveID() == imgui.igGetID_Str("###next_frame");
        const disabled = isNextFrameDisabled(simulation) and !(simulation.is_allowed and is_held);
        if (disabled) imgui.igBeginDisabled(true);
        defer if (disabled) imgui.igEndDisabled();
        imgui.igPushItemFlag(imgui.ImGuiItemFlags_ButtonRepeat, true);
        defer imgui.igPopItemFlag();
        if (imgui.igButton(" ⏵ ###next_frame", .{}) and !isNextFrameDisabled(simulation)) {
            simulation.requestAdvance(1, .user);
        }
        if (imgui.igIsItemHovered(0)) {
            imgui.igSetTooltip("Next Frame [Shift + F7]");
        }
    }

    fn handleNextFrameShortcut(simulation: *core.Simulation) void {
        if (isNextFrameDisabled(simulation)) {
            return;
        }
        const flags = imgui.ImGuiInputFlags_RouteGlobal | imgui.ImGuiInputFlags_Repeat;
        if (imgui.igShortcut_Nil(imgui.ImGuiMod_Shift | imgui.ImGuiKey_F7, flags)) {
            simulation.requestAdvance(1, .user);
        }
    }

    fn isNextFrameDisabled(simulation: *const core.Simulation) bool {
        return !simulation.is_allowed or simulation.advance != null;
    }

    fn drawAdvanceButton(self: *const Self, simulation: *core.Simulation) void {
        const is_held = imgui.igGetActiveID() == imgui.igGetID_Str("###advance");
        // Disabling a held button would release it, so it stays enabled to repeat once the advance finishes.
        const disabled = isAdvanceDisabled(simulation) and !(simulation.is_allowed and is_held);
        if (disabled) imgui.igBeginDisabled(true);
        defer if (disabled) imgui.igEndDisabled();
        imgui.igPushItemFlag(imgui.ImGuiItemFlags_ButtonRepeat, true);
        defer imgui.igPopItemFlag();
        if (imgui.igButton(" ⏩ ###advance", .{}) and !isAdvanceDisabled(simulation)) {
            simulation.requestAdvance(self.advance_frames, .user);
        }
        if (imgui.igIsItemHovered(0)) {
            imgui.igSetTooltip("Advance %llu Frames [Shift + F8]", @as(c_ulonglong, self.advance_frames));
        }
    }

    fn handleAdvanceShortcut(self: *const Self, simulation: *core.Simulation) void {
        if (isAdvanceDisabled(simulation)) {
            return;
        }
        const flags = imgui.ImGuiInputFlags_RouteGlobal | imgui.ImGuiInputFlags_Repeat;
        if (imgui.igShortcut_Nil(imgui.ImGuiMod_Shift | imgui.ImGuiKey_F8, flags)) {
            simulation.requestAdvance(self.advance_frames, .user);
        }
    }

    fn isAdvanceDisabled(simulation: *const core.Simulation) bool {
        return !simulation.is_allowed or simulation.advance != null;
    }

    fn drawAdvanceFramesInput(self: *Self, simulation: *const core.Simulation) void {
        const disabled = isAdvanceFramesInputDisabled(simulation);
        if (disabled) imgui.igBeginDisabled(true);
        defer if (disabled) imgui.igEndDisabled();
        var buffer: [64]u8 = undefined;
        const format: [:0]const u8 = if (simulation.advance) |advance| std.mem.printSentinel(
            &buffer,
            "{}/{} f",
            .{ advance.total_frames - advance.frames_left, advance.total_frames },
            0,
        ) catch "%llu f" else "%llu f";
        const padding = imgui.igGetStyle().*.FramePadding.x;
        const text_width = imgui.igCalcTextSize(format, null, false, -1).x;
        imgui.igSetNextItemWidth(@max(4 * imgui.igGetFontSize(), text_width + 2 * padding));
        const min: usize = 1;
        const max: usize = std.math.maxInt(u32);
        _ = imgui.igDragScalar(
            "###advance_frames",
            imgui.ImGuiDataType_U64,
            &self.advance_frames,
            0.5,
            &min,
            &max,
            format,
            imgui.ImGuiSliderFlags_AlwaysClamp,
        );
        if (imgui.igIsItemHovered(0)) {
            imgui.igSetTooltip("Number Of Frames To Advance");
        }
    }

    fn isAdvanceFramesInputDisabled(simulation: *const core.Simulation) bool {
        return simulation.advance != null;
    }
};

const testing = std.testing;

test "should change simulation mode when mode buttons are clicked or mode shortcuts are pressed" {
    const Test = struct {
        var controls = SimulationControls{};
        var simulation = core.Simulation{ .is_allowed = true };

        fn guiFunction(_: sdk.ui.TestContext) !void {
            controls.handleShortcuts(&simulation);
            _ = imgui.igBegin("Window", null, imgui.ImGuiWindowFlags_AlwaysAutoResize);
            defer imgui.igEnd();
            controls.draw(&simulation);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("Window");

            try testing.expectEqual(.realtime, simulation.mode);
            ctx.itemClick("###pause", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(.paused, simulation.mode);
            ctx.itemClick("###speed", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(.speed, simulation.mode);
            ctx.itemClick("###realtime", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(.realtime, simulation.mode);

            ctx.keyPress(imgui.ImGuiMod_Shift | imgui.ImGuiKey_F2, 1);
            try testing.expectEqual(.paused, simulation.mode);
            ctx.keyPress(imgui.ImGuiMod_Shift | imgui.ImGuiKey_F3, 1);
            try testing.expectEqual(.speed, simulation.mode);
            ctx.keyPress(imgui.ImGuiMod_Shift | imgui.ImGuiKey_F1, 1);
            try testing.expectEqual(.realtime, simulation.mode);
        }
    };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should not change the mode when the button of the active mode is clicked" {
    const Test = struct {
        var controls = SimulationControls{};
        var simulation = core.Simulation{ .is_allowed = true, .mode = .paused };

        fn guiFunction(_: sdk.ui.TestContext) !void {
            _ = imgui.igBegin("Window", null, imgui.ImGuiWindowFlags_AlwaysAutoResize);
            defer imgui.igEnd();
            controls.draw(&simulation);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("Window");
            ctx.itemClick("###pause", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(.paused, simulation.mode);
            try testing.expectEqual(null, simulation.advance);
        }
    };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should set speed and speed mode when speed is selected inside speed selection" {
    const Test = struct {
        var controls = SimulationControls{};
        var simulation = core.Simulation{ .is_allowed = true, .speed = 2 };

        fn guiFunction(_: sdk.ui.TestContext) !void {
            _ = imgui.igBegin("Window", null, imgui.ImGuiWindowFlags_AlwaysAutoResize);
            defer imgui.igEnd();
            controls.draw(&simulation);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("Window");
            ctx.itemClick("###speed_selection", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(.realtime, simulation.mode);
            ctx.itemClick("//$FOCUSED/0.25x", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(0.25, simulation.speed);
            try testing.expectEqual(.speed, simulation.mode);
        }
    };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should request advancing one frame when next frame button is clicked or Shift+F7 is pressed" {
    const Test = struct {
        var controls = SimulationControls{};
        var simulation = core.Simulation{ .is_allowed = true };

        fn guiFunction(_: sdk.ui.TestContext) !void {
            controls.handleShortcuts(&simulation);
            _ = imgui.igBegin("Window", null, imgui.ImGuiWindowFlags_AlwaysAutoResize);
            defer imgui.igEnd();
            controls.draw(&simulation);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("Window");

            try testing.expectEqual(null, simulation.advance);
            ctx.itemClick("###next_frame", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(
                core.Simulation.Advance{ .total_frames = 1, .frames_left = 1, .owner = .user },
                simulation.advance,
            );

            simulation.advance = null;
            ctx.yield(3);
            ctx.keyPress(imgui.ImGuiMod_Shift | imgui.ImGuiKey_F7, 1);
            try testing.expectEqual(
                core.Simulation.Advance{ .total_frames = 1, .frames_left = 1, .owner = .user },
                simulation.advance,
            );
        }
    };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should request advancing the entered number of frames when advance button is clicked or Shift+F8 is pressed" {
    const Test = struct {
        var controls = SimulationControls{};
        var simulation = core.Simulation{ .is_allowed = true };

        fn guiFunction(_: sdk.ui.TestContext) !void {
            controls.handleShortcuts(&simulation);
            _ = imgui.igBegin("Window", null, imgui.ImGuiWindowFlags_AlwaysAutoResize);
            defer imgui.igEnd();
            controls.draw(&simulation);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("Window");

            ctx.itemInputValueInt("###advance_frames", 123);
            try testing.expectEqual(123, controls.advance_frames);

            try testing.expectEqual(null, simulation.advance);
            ctx.itemClick("###advance", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(
                core.Simulation.Advance{ .total_frames = 123, .frames_left = 123, .owner = .user },
                simulation.advance,
            );

            simulation.advance = null;
            ctx.yield(3);
            ctx.keyPress(imgui.ImGuiMod_Shift | imgui.ImGuiKey_F8, 1);
            try testing.expectEqual(
                core.Simulation.Advance{ .total_frames = 123, .frames_left = 123, .owner = .user },
                simulation.advance,
            );
        }
    };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should not request advancing while already advancing" {
    const Test = struct {
        var controls = SimulationControls{ .advance_frames = 60 };
        var simulation = core.Simulation{
            .is_allowed = true,
            .advance = .{ .total_frames = 10, .frames_left = 4, .owner = .user },
        };

        fn guiFunction(_: sdk.ui.TestContext) !void {
            controls.handleShortcuts(&simulation);
            _ = imgui.igBegin("Window", null, imgui.ImGuiWindowFlags_AlwaysAutoResize);
            defer imgui.igEnd();
            controls.draw(&simulation);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("Window");
            const expected = core.Simulation.Advance{ .total_frames = 10, .frames_left = 4, .owner = .user };

            ctx.itemClick("###next_frame", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(expected, simulation.advance);
            ctx.itemClick("###advance", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(expected, simulation.advance);
            ctx.keyPress(imgui.ImGuiMod_Shift | imgui.ImGuiKey_F7, 1);
            try testing.expectEqual(expected, simulation.advance);
            ctx.keyPress(imgui.ImGuiMod_Shift | imgui.ImGuiKey_F8, 1);
            try testing.expectEqual(expected, simulation.advance);
        }
    };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should keep requesting advances after each one finishes while next frame or advance button is held" {
    const Test = struct {
        var controls = SimulationControls{ .advance_frames = 2 };
        var simulation = core.Simulation{ .is_allowed = true, .mode = .paused };
        var request_count: usize = 0;

        fn guiFunction(_: sdk.ui.TestContext) !void {
            _ = imgui.igBegin("Window", null, imgui.ImGuiWindowFlags_AlwaysAutoResize);
            defer imgui.igEnd();
            controls.draw(&simulation);
            if (simulation.advance) |advance| {
                if (advance.frames_left == advance.total_frames) {
                    request_count += 1;
                }
            }
            simulation.processFrame();
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("Window");

            ctx.mouseMove("###next_frame", 0);
            ctx.mouseDown(imgui.ImGuiMouseButton_Left);
            ctx.sleepNoSkip(1, 1.0 / 100.0);
            ctx.mouseUp(imgui.ImGuiMouseButton_Left);
            try testing.expect(request_count > 1);

            request_count = 0;
            ctx.mouseMove("###advance", 0);
            ctx.mouseDown(imgui.ImGuiMouseButton_Left);
            ctx.sleepNoSkip(1, 1.0 / 100.0);
            ctx.mouseUp(imgui.ImGuiMouseButton_Left);
            try testing.expect(request_count > 1);
        }
    };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should keep requesting advances after each one finishes while Shift+F7 or Shift+F8 is held" {
    const Test = struct {
        var controls = SimulationControls{ .advance_frames = 2 };
        var simulation = core.Simulation{ .is_allowed = true, .mode = .paused };
        var request_count: usize = 0;

        fn guiFunction(_: sdk.ui.TestContext) !void {
            controls.handleShortcuts(&simulation);
            if (simulation.advance) |advance| {
                if (advance.frames_left == advance.total_frames) {
                    request_count += 1;
                }
            }
            simulation.processFrame();
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.keyHold(imgui.ImGuiMod_Shift | imgui.ImGuiKey_F7, 1);
            try testing.expect(request_count > 1);

            request_count = 0;
            ctx.keyHold(imgui.ImGuiMod_Shift | imgui.ImGuiKey_F8, 1);
            try testing.expect(request_count > 1);
        }
    };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should disable next frame and advance while advancing when they are not held" {
    const Test = struct {
        var controls = SimulationControls{};
        var simulation = core.Simulation{
            .is_allowed = true,
            .advance = .{ .total_frames = 10, .frames_left = 4, .owner = .user },
        };

        fn guiFunction(_: sdk.ui.TestContext) !void {
            _ = imgui.igBegin("Window", null, imgui.ImGuiWindowFlags_AlwaysAutoResize);
            defer imgui.igEnd();
            controls.draw(&simulation);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("Window");
            const disabled = imgui.ImGuiItemFlags_Disabled;
            try testing.expect(ctx.itemInfo("###next_frame", 0).ItemFlags & disabled != 0);
            try testing.expect(ctx.itemInfo("###advance", 0).ItemFlags & disabled != 0);
        }
    };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should cancel advancing when the button of the active mode is clicked while advancing" {
    const Test = struct {
        var controls = SimulationControls{};
        var simulation = core.Simulation{
            .is_allowed = true,
            .mode = .paused,
            .advance = .{ .total_frames = 10, .frames_left = 10, .owner = .user },
        };

        fn guiFunction(_: sdk.ui.TestContext) !void {
            _ = imgui.igBegin("Window", null, imgui.ImGuiWindowFlags_AlwaysAutoResize);
            defer imgui.igEnd();
            controls.draw(&simulation);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("Window");
            ctx.itemClick("###pause", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(.paused, simulation.mode);
            try testing.expectEqual(null, simulation.advance);
        }
    };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should not change the simulation when simulation control is not allowed" {
    const Test = struct {
        var controls = SimulationControls{};
        var simulation = core.Simulation{ .is_allowed = false };

        fn guiFunction(_: sdk.ui.TestContext) !void {
            controls.handleShortcuts(&simulation);
            _ = imgui.igBegin("Window", null, imgui.ImGuiWindowFlags_AlwaysAutoResize);
            defer imgui.igEnd();
            controls.draw(&simulation);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("Window");

            ctx.itemClick("###pause", imgui.ImGuiMouseButton_Left, 0);
            ctx.itemClick("###next_frame", imgui.ImGuiMouseButton_Left, 0);
            ctx.keyPress(imgui.ImGuiMod_Shift | imgui.ImGuiKey_F2, 1);
            ctx.keyPress(imgui.ImGuiMod_Shift | imgui.ImGuiKey_F7, 1);
            try testing.expectEqual(.realtime, simulation.mode);
            try testing.expectEqual(null, simulation.advance);
        }
    };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should change only the speed and the number of frames when simulation control is not allowed" {
    const Test = struct {
        var controls = SimulationControls{ .advance_frames = 60 };
        var simulation = core.Simulation{ .is_allowed = false, .speed = 2 };

        fn guiFunction(_: sdk.ui.TestContext) !void {
            _ = imgui.igBegin("Window", null, imgui.ImGuiWindowFlags_AlwaysAutoResize);
            defer imgui.igEnd();
            controls.draw(&simulation);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("Window");

            ctx.itemClick("###speed_selection", imgui.ImGuiMouseButton_Left, 0);
            ctx.itemClick("//$FOCUSED/0.25x", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(0.25, simulation.speed);
            try testing.expectEqual(.realtime, simulation.mode);

            ctx.itemInputValueInt("###advance_frames", 123);
            try testing.expectEqual(123, controls.advance_frames);
            try testing.expectEqual(null, simulation.advance);
        }
    };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}
