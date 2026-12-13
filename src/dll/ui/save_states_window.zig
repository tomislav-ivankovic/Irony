const std = @import("std");
const builtin = @import("builtin");
const imgui = @import("imgui");
const sdk = @import("../../sdk/root.zig");
const core = @import("../core/root.zig");

pub const SaveStatesWindow = struct {
    is_open: bool = false,

    const Self = @This();
    pub const name = "Save States";

    pub fn handleShortcuts(save_states: *core.SaveStates(.{})) void {
        if (imgui.igGetTopMostPopupModal() != null) {
            return;
        }
        var iterator = save_states.states.iterator();
        while (iterator.next()) |entry| {
            handleRestoreShortcut(save_states, entry.key);
            handleTakeSnapshotShortcut(save_states, entry.key);
        }
    }

    pub fn draw(self: *Self, save_states: *core.SaveStates(.{})) void {
        if (!self.is_open) {
            return;
        }

        const display_size = imgui.igGetIO_Nil().*.DisplaySize;
        imgui.igSetNextWindowPos(
            .{ .x = 0.5 * display_size.x, .y = 0.5 * display_size.y },
            imgui.ImGuiCond_FirstUseEver,
            .{ .x = 0.5, .y = 0.5 },
        );
        imgui.igSetNextWindowSize(.{ .x = 400, .y = 360 }, imgui.ImGuiCond_FirstUseEver);

        const render_content = imgui.igBegin(name, &self.is_open, 0);
        defer imgui.igEnd();
        if (!render_content) {
            return;
        }

        const table_flags = imgui.ImGuiTableFlags_ScrollY | imgui.ImGuiTableFlags_Borders;
        if (!imgui.igBeginTable("table", 3, table_flags, .{}, 0)) {
            return;
        }
        defer imgui.igEndTable();

        imgui.igTableSetupScrollFreeze(0, 1);
        imgui.igTableSetupColumn("Slot", imgui.ImGuiTableColumnFlags_WidthFixed, 0, 0);
        imgui.igTableSetupColumn("State", imgui.ImGuiTableColumnFlags_WidthStretch, 0, 0);
        imgui.igTableSetupColumn("Actions", imgui.ImGuiTableColumnFlags_WidthFixed, 0, 0);
        imgui.igTableHeadersRow();

        var iterator = save_states.states.iterator();
        while (iterator.next()) |entry| {
            drawRow(save_states, entry.key, entry.value.*);
        }
    }

    fn drawRow(save_states: *core.SaveStates(.{}), slot: core.SaveStateSlot, state: ?core.SaveState) void {
        imgui.igPushID_Str(@tagName(slot));
        defer imgui.igPopID();
        imgui.igTableNextRow(0, 0);

        _ = imgui.igTableNextColumn();
        {
            const text = slot.getShortName();
            const text_size = imgui.igCalcTextSize(text, null, false, -1);
            const available_size = imgui.igGetContentRegionAvail();
            const offset = @max(0, 0.5 * (available_size.x - text_size.x));
            imgui.igSetCursorPosX(imgui.igGetCursorPosX() + offset);
            imgui.igText("%s", text.ptr);
        }

        _ = imgui.igTableNextColumn();
        drawStateText(save_states.pending_request, slot, state);

        _ = imgui.igTableNextColumn();
        drawRestoreButton(save_states, slot);
        imgui.igSameLine(0, imgui.igGetStyle().*.ItemInnerSpacing.x);
        drawTakeSnapshotButton(save_states, slot);
        imgui.igSameLine(0, imgui.igGetStyle().*.ItemInnerSpacing.x);
        if (hasPendingRequest(save_states, slot)) {
            drawCancelRequestButton(save_states);
        } else {
            drawClearSlotButton(save_states, slot);
        }
    }

    fn getSlotKey(slot: core.SaveStateSlot) imgui.ImGuiKeyChord {
        return switch (slot) {
            .slot_1 => imgui.ImGuiKey_1,
            .slot_2 => imgui.ImGuiKey_2,
            .slot_3 => imgui.ImGuiKey_3,
            .slot_4 => imgui.ImGuiKey_4,
            .slot_5 => imgui.ImGuiKey_5,
            .slot_6 => imgui.ImGuiKey_6,
            .slot_7 => imgui.ImGuiKey_7,
            .slot_8 => imgui.ImGuiKey_8,
            .slot_9 => imgui.ImGuiKey_9,
            .slot_10 => imgui.ImGuiKey_0,
        };
    }

    fn getSlotKeyName(slot: core.SaveStateSlot) [:0]const u8 {
        return switch (slot) {
            .slot_1 => "1",
            .slot_2 => "2",
            .slot_3 => "3",
            .slot_4 => "4",
            .slot_5 => "5",
            .slot_6 => "6",
            .slot_7 => "7",
            .slot_8 => "8",
            .slot_9 => "9",
            .slot_10 => "0",
        };
    }

    fn hasPendingRequest(save_states: *const core.SaveStates(.{}), slot: core.SaveStateSlot) bool {
        const request = save_states.pending_request orelse return false;
        return request.slot == slot;
    }

    fn isRestoreDisabled(save_states: *const core.SaveStates(.{}), slot: core.SaveStateSlot) bool {
        return !save_states.is_allowed or
            save_states.states.get(slot) == null or
            hasPendingRequest(save_states, slot);
    }

    fn drawRestoreButton(save_states: *core.SaveStates(.{}), slot: core.SaveStateSlot) void {
        imgui.igPushStyleVar_Vec2(imgui.ImGuiStyleVar_FramePadding, .{});
        defer imgui.igPopStyleVar(1);

        imgui.igBeginDisabled(isRestoreDisabled(save_states, slot));
        defer imgui.igEndDisabled();

        if (imgui.igButton(" ↧ ###restore", .{})) {
            save_states.request(.{ .slot = slot, .action = .restore });
        }
        if (imgui.igIsItemHovered(0)) {
            imgui.igSetTooltip("Restore [%s]", getSlotKeyName(slot).ptr);
        }
    }

    fn handleRestoreShortcut(save_states: *core.SaveStates(.{}), slot: core.SaveStateSlot) void {
        if (isRestoreDisabled(save_states, slot)) {
            return;
        }
        if (!imgui.igShortcut_Nil(getSlotKey(slot), imgui.ImGuiInputFlags_RouteGlobal)) {
            return;
        }
        save_states.request(.{ .slot = slot, .action = .restore });
    }

    fn isTakeSnapshotDisabled(save_states: *const core.SaveStates(.{}), slot: core.SaveStateSlot) bool {
        return !save_states.is_allowed or hasPendingRequest(save_states, slot);
    }

    fn drawTakeSnapshotButton(save_states: *core.SaveStates(.{}), slot: core.SaveStateSlot) void {
        imgui.igPushStyleVar_Vec2(imgui.ImGuiStyleVar_FramePadding, .{});
        defer imgui.igPopStyleVar(1);

        imgui.igBeginDisabled(isTakeSnapshotDisabled(save_states, slot));
        defer imgui.igEndDisabled();

        if (imgui.igButton(" 📷 ###take_snapshot", .{})) {
            save_states.request(.{ .slot = slot, .action = .take_snapshot });
        }
        if (imgui.igIsItemHovered(0)) {
            imgui.igSetTooltip("Take Snapshot [Ctrl + %s]", getSlotKeyName(slot).ptr);
        }
    }

    fn handleTakeSnapshotShortcut(save_states: *core.SaveStates(.{}), slot: core.SaveStateSlot) void {
        if (isTakeSnapshotDisabled(save_states, slot)) {
            return;
        }
        const key_chord = imgui.ImGuiMod_Ctrl | getSlotKey(slot);
        if (!imgui.igShortcut_Nil(key_chord, imgui.ImGuiInputFlags_RouteGlobal)) {
            return;
        }
        save_states.request(.{ .slot = slot, .action = .take_snapshot });
    }

    fn isClearSlotDisabled(save_states: *const core.SaveStates(.{}), slot: core.SaveStateSlot) bool {
        return save_states.states.get(slot) == null;
    }

    fn drawClearSlotButton(save_states: *core.SaveStates(.{}), slot: core.SaveStateSlot) void {
        imgui.igPushStyleVar_Vec2(imgui.ImGuiStyleVar_FramePadding, .{});
        defer imgui.igPopStyleVar(1);

        imgui.igBeginDisabled(isClearSlotDisabled(save_states, slot));
        defer imgui.igEndDisabled();

        if (imgui.igButton(" 🗑 ###clear_slot", .{})) {
            save_states.clearSlot(slot);
        }
        if (imgui.igIsItemHovered(0)) {
            imgui.igSetTooltip("Clear Slot");
        }
    }

    fn drawCancelRequestButton(save_states: *core.SaveStates(.{})) void {
        imgui.igPushStyleVar_Vec2(imgui.ImGuiStyleVar_FramePadding, .{});
        defer imgui.igPopStyleVar(1);

        if (imgui.igButton(" ❌ ###cancel_request", .{})) {
            save_states.cancelRequest();
        }
        if (imgui.igIsItemHovered(0)) {
            imgui.igSetTooltip("Cancel Request");
        }
    }

    fn drawStateText(
        pending_request: ?core.SaveStateRequest,
        slot: core.SaveStateSlot,
        state: ?core.SaveState,
    ) void {
        const pending_action: ?core.SaveStateRequest.Action = block: {
            const request = pending_request orelse break :block null;
            break :block if (request.slot == slot) request.action else null;
        };
        const text: [:0]const u8, const color = if (pending_action) |action| switch (action) {
            .take_snapshot => .{ "Pending snapshot...", imgui.igGetStyle().*.Colors[imgui.ImGuiCol_TextDisabled] },
            .restore => .{ "Pending restore...", imgui.igGetStyle().*.Colors[imgui.ImGuiCol_Text] },
        } else if (state) |s| .{
            switch (s) {
                .snapshot => "Snapshot",
            },
            imgui.igGetStyle().*.Colors[imgui.ImGuiCol_Text],
        } else .{
            "Empty",
            imgui.igGetStyle().*.Colors[imgui.ImGuiCol_TextDisabled],
        };
        imgui.igTextColored(color, "%s", text.ptr);
        if (builtin.is_test) {
            const rect = imgui.ImRect{
                .Min = imgui.igGetItemRectMin(),
                .Max = imgui.igGetItemRectMax(),
            };
            imgui.teItemAdd(imgui.igGetCurrentContext(), imgui.igGetID_Str(text), &rect, null);
        }
    }
};

const testing = std.testing;

test "should not draw anything when window is closed" {
    const Test = struct {
        var window: SaveStatesWindow = .{ .is_open = false };
        var save_states: core.SaveStates(.{}) = undefined;

        fn guiFunction(_: sdk.ui.TestContext) !void {
            window.draw(&save_states);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            try ctx.expectItemNotExists("//" ++ SaveStatesWindow.name);
        }
    };
    Test.save_states = .init(testing.allocator);
    defer Test.save_states.deinit();
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should draw the type of the saved state or empty in every row" {
    const Test = struct {
        var window: SaveStatesWindow = .{ .is_open = true };
        var save_states: core.SaveStates(.{}) = undefined;

        fn guiFunction(_: sdk.ui.TestContext) !void {
            window.draw(&save_states);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("//" ++ SaveStatesWindow.name ++ "/table");
            try ctx.expectItemExists("slot_1/Empty");
            try ctx.expectItemExists("slot_2/Snapshot");
            try ctx.expectItemExists("slot_10/Empty");
        }
    };
    Test.save_states = .init(testing.allocator);
    defer Test.save_states.deinit();
    Test.save_states.states.set(.slot_2, .{ .snapshot = .{ .id = 0, .frame_pipeline = .{}, .previous_frame_pipeline = .{} } });
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should draw pending snapshot or pending restore instead of the state of the slot with the pending request" {
    const Test = struct {
        var window: SaveStatesWindow = .{ .is_open = true };
        var save_states: core.SaveStates(.{}) = undefined;

        fn guiFunction(_: sdk.ui.TestContext) !void {
            window.draw(&save_states);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("//" ++ SaveStatesWindow.name ++ "/table");

            save_states.request(.{ .slot = .slot_3, .action = .take_snapshot });
            ctx.yield(1);
            try ctx.expectItemExists("slot_3/Pending snapshot...");
            try ctx.expectItemExists("slot_4/Snapshot");

            save_states.request(.{ .slot = .slot_4, .action = .restore });
            ctx.yield(1);
            try ctx.expectItemExists("slot_4/Pending restore...");
            try ctx.expectItemExists("slot_3/Empty");
        }
    };
    Test.save_states = .init(testing.allocator);
    defer Test.save_states.deinit();
    Test.save_states.states.set(.slot_4, .{ .snapshot = .{ .id = 0, .frame_pipeline = .{}, .previous_frame_pipeline = .{} } });
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should request taking a snapshot into the slot when take snapshot is clicked" {
    const Test = struct {
        var window: SaveStatesWindow = .{ .is_open = true };
        var save_states: core.SaveStates(.{}) = undefined;

        fn guiFunction(_: sdk.ui.TestContext) !void {
            window.draw(&save_states);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("//" ++ SaveStatesWindow.name ++ "/table");
            ctx.itemClick("slot_5/###take_snapshot", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(
                core.SaveStateRequest{ .slot = .slot_5, .action = .take_snapshot },
                save_states.pending_request,
            );
        }
    };
    Test.save_states = .init(testing.allocator);
    defer Test.save_states.deinit();
    Test.save_states.is_allowed = true;
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should request restoring the slot when restore is clicked" {
    const Test = struct {
        var window: SaveStatesWindow = .{ .is_open = true };
        var save_states: core.SaveStates(.{}) = undefined;

        fn guiFunction(_: sdk.ui.TestContext) !void {
            window.draw(&save_states);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("//" ++ SaveStatesWindow.name ++ "/table");
            ctx.itemClick("slot_6/###restore", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(
                core.SaveStateRequest{ .slot = .slot_6, .action = .restore },
                save_states.pending_request,
            );
        }
    };
    Test.save_states = .init(testing.allocator);
    defer Test.save_states.deinit();
    Test.save_states.is_allowed = true;
    Test.save_states.states.set(.slot_6, .{ .snapshot = .{ .id = 0, .frame_pipeline = .{}, .previous_frame_pipeline = .{} } });
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should clear the slot when clear slot is clicked" {
    const Test = struct {
        var window: SaveStatesWindow = .{ .is_open = true };
        var save_states: core.SaveStates(.{}) = undefined;

        fn guiFunction(_: sdk.ui.TestContext) !void {
            window.draw(&save_states);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("//" ++ SaveStatesWindow.name ++ "/table");
            ctx.itemClick("slot_7/###clear_slot", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(null, save_states.states.get(.slot_7));
        }
    };
    Test.save_states = .init(testing.allocator);
    defer Test.save_states.deinit();
    Test.save_states.states.set(.slot_7, .{ .snapshot = .{ .id = 0, .frame_pipeline = .{}, .previous_frame_pipeline = .{} } });
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "restore and clear slot should be disabled when the slot is empty" {
    const Test = struct {
        var window: SaveStatesWindow = .{ .is_open = true };
        var save_states: core.SaveStates(.{}) = undefined;

        fn guiFunction(_: sdk.ui.TestContext) !void {
            window.draw(&save_states);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("//" ++ SaveStatesWindow.name ++ "/table");
            ctx.itemClick("slot_8/###restore", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(null, save_states.pending_request);
            const clear_slot_flags = ctx.itemInfo("slot_8/###clear_slot", 0).ItemFlags;
            try testing.expect(clear_slot_flags & imgui.ImGuiItemFlags_Disabled != 0);
        }
    };
    Test.save_states = .init(testing.allocator);
    defer Test.save_states.deinit();
    Test.save_states.is_allowed = true;
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "restore and take snapshot should do nothing on the row with the pending request" {
    const Test = struct {
        var window: SaveStatesWindow = .{ .is_open = true };
        var save_states: core.SaveStates(.{}) = undefined;

        fn guiFunction(_: sdk.ui.TestContext) !void {
            window.draw(&save_states);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("//" ++ SaveStatesWindow.name ++ "/table");

            save_states.request(.{ .slot = .slot_2, .action = .take_snapshot });
            ctx.itemClick("slot_2/###restore", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(
                core.SaveStateRequest{ .slot = .slot_2, .action = .take_snapshot },
                save_states.pending_request,
            );
            try testing.expectEqual(core.SaveState{ .snapshot = .{ .id = 0, .frame_pipeline = .{}, .previous_frame_pipeline = .{} } }, save_states.states.get(.slot_2));

            save_states.request(.{ .slot = .slot_2, .action = .restore });
            ctx.itemClick("slot_2/###take_snapshot", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(
                core.SaveStateRequest{ .slot = .slot_2, .action = .restore },
                save_states.pending_request,
            );
        }
    };
    Test.save_states = .init(testing.allocator);
    defer Test.save_states.deinit();
    Test.save_states.is_allowed = true;
    Test.save_states.states.set(.slot_2, .{ .snapshot = .{ .id = 0, .frame_pipeline = .{}, .previous_frame_pipeline = .{} } });
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should draw cancel request instead of clear slot on the row with the pending request" {
    const Test = struct {
        var window: SaveStatesWindow = .{ .is_open = true };
        var save_states: core.SaveStates(.{}) = undefined;

        fn guiFunction(_: sdk.ui.TestContext) !void {
            window.draw(&save_states);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("//" ++ SaveStatesWindow.name ++ "/table");
            try ctx.expectItemExists("slot_4/###cancel_request");
            try ctx.expectItemNotExists("slot_4/###clear_slot");
            try ctx.expectItemExists("slot_5/###clear_slot");
            try ctx.expectItemNotExists("slot_5/###cancel_request");
        }
    };
    Test.save_states = .init(testing.allocator);
    defer Test.save_states.deinit();
    Test.save_states.request(.{ .slot = .slot_4, .action = .take_snapshot });
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should cancel the pending request when cancel request is clicked" {
    const Test = struct {
        var window: SaveStatesWindow = .{ .is_open = true };
        var save_states: core.SaveStates(.{}) = undefined;

        fn guiFunction(_: sdk.ui.TestContext) !void {
            window.draw(&save_states);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("//" ++ SaveStatesWindow.name ++ "/table");
            ctx.itemClick("slot_3/###cancel_request", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(null, save_states.pending_request);
            try testing.expectEqual(core.SaveState{ .snapshot = .{ .id = 0, .frame_pipeline = .{}, .previous_frame_pipeline = .{} } }, save_states.states.get(.slot_3));
        }
    };
    Test.save_states = .init(testing.allocator);
    defer Test.save_states.deinit();
    Test.save_states.states.set(.slot_3, .{ .snapshot = .{ .id = 0, .frame_pipeline = .{}, .previous_frame_pipeline = .{} } });
    Test.save_states.request(.{ .slot = .slot_3, .action = .restore });
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should request restoring the slot when its number key is pressed" {
    const Test = struct {
        var save_states: core.SaveStates(.{}) = undefined;

        fn guiFunction(_: sdk.ui.TestContext) !void {
            SaveStatesWindow.handleShortcuts(&save_states);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.keyPress(imgui.ImGuiKey_1, 1);
            try testing.expectEqual(
                core.SaveStateRequest{ .slot = .slot_1, .action = .restore },
                save_states.pending_request,
            );
            ctx.keyPress(imgui.ImGuiKey_0, 1);
            try testing.expectEqual(
                core.SaveStateRequest{ .slot = .slot_10, .action = .restore },
                save_states.pending_request,
            );
        }
    };
    Test.save_states = .init(testing.allocator);
    defer Test.save_states.deinit();
    Test.save_states.is_allowed = true;
    Test.save_states.states.set(.slot_1, .{ .snapshot = .{ .id = 0, .frame_pipeline = .{}, .previous_frame_pipeline = .{} } });
    Test.save_states.states.set(.slot_10, .{ .snapshot = .{ .id = 1, .frame_pipeline = .{}, .previous_frame_pipeline = .{} } });
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should request taking a snapshot into the slot when ctrl and its number key are pressed" {
    const Test = struct {
        var save_states: core.SaveStates(.{}) = undefined;

        fn guiFunction(_: sdk.ui.TestContext) !void {
            SaveStatesWindow.handleShortcuts(&save_states);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.keyPress(imgui.ImGuiMod_Ctrl | imgui.ImGuiKey_3, 1);
            try testing.expectEqual(
                core.SaveStateRequest{ .slot = .slot_3, .action = .take_snapshot },
                save_states.pending_request,
            );
            ctx.keyPress(imgui.ImGuiMod_Ctrl | imgui.ImGuiKey_0, 1);
            try testing.expectEqual(
                core.SaveStateRequest{ .slot = .slot_10, .action = .take_snapshot },
                save_states.pending_request,
            );
        }
    };
    Test.save_states = .init(testing.allocator);
    defer Test.save_states.deinit();
    Test.save_states.is_allowed = true;
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "restore shortcut should do nothing when the slot is empty" {
    const Test = struct {
        var save_states: core.SaveStates(.{}) = undefined;

        fn guiFunction(_: sdk.ui.TestContext) !void {
            SaveStatesWindow.handleShortcuts(&save_states);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.keyPress(imgui.ImGuiKey_2, 1);
            try testing.expectEqual(null, save_states.pending_request);
        }
    };
    Test.save_states = .init(testing.allocator);
    defer Test.save_states.deinit();
    Test.save_states.is_allowed = true;
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "shortcuts should do nothing for the slot with the pending request" {
    const Test = struct {
        var save_states: core.SaveStates(.{}) = undefined;

        fn guiFunction(_: sdk.ui.TestContext) !void {
            SaveStatesWindow.handleShortcuts(&save_states);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            save_states.request(.{ .slot = .slot_4, .action = .take_snapshot });
            ctx.keyPress(imgui.ImGuiKey_4, 1);
            try testing.expectEqual(
                core.SaveStateRequest{ .slot = .slot_4, .action = .take_snapshot },
                save_states.pending_request,
            );

            save_states.request(.{ .slot = .slot_4, .action = .restore });
            ctx.keyPress(imgui.ImGuiMod_Ctrl | imgui.ImGuiKey_4, 1);
            try testing.expectEqual(
                core.SaveStateRequest{ .slot = .slot_4, .action = .restore },
                save_states.pending_request,
            );
        }
    };
    Test.save_states = .init(testing.allocator);
    defer Test.save_states.deinit();
    Test.save_states.is_allowed = true;
    Test.save_states.states.set(.slot_4, .{ .snapshot = .{ .id = 0, .frame_pipeline = .{}, .previous_frame_pipeline = .{} } });
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "shortcuts should do nothing while a modal popup is open" {
    const Test = struct {
        var save_states: core.SaveStates(.{}) = undefined;
        var open_modal = false;

        fn guiFunction(_: sdk.ui.TestContext) !void {
            SaveStatesWindow.handleShortcuts(&save_states);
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
            ctx.keyPress(imgui.ImGuiKey_5, 1);
            ctx.keyPress(imgui.ImGuiMod_Ctrl | imgui.ImGuiKey_6, 1);
            try testing.expectEqual(null, save_states.pending_request);
            ctx.popupCloseAll();
        }
    };
    Test.save_states = .init(testing.allocator);
    defer Test.save_states.deinit();
    Test.save_states.is_allowed = true;
    Test.save_states.states.set(.slot_5, .{ .snapshot = .{ .id = 0, .frame_pipeline = .{}, .previous_frame_pipeline = .{} } });
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "restore and take snapshot should be disabled when save states are not allowed" {
    const Test = struct {
        var window: SaveStatesWindow = .{ .is_open = true };
        var save_states: core.SaveStates(.{}) = undefined;

        fn guiFunction(_: sdk.ui.TestContext) !void {
            window.draw(&save_states);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("//" ++ SaveStatesWindow.name ++ "/table");
            const disabled = imgui.ImGuiItemFlags_Disabled;
            try testing.expect(ctx.itemInfo("slot_1/###restore", 0).ItemFlags & disabled != 0);
            try testing.expect(ctx.itemInfo("slot_1/###take_snapshot", 0).ItemFlags & disabled != 0);
            try testing.expect(ctx.itemInfo("slot_1/###clear_slot", 0).ItemFlags & disabled == 0);
            try testing.expect(ctx.itemInfo("slot_2/###cancel_request", 0).ItemFlags & disabled == 0);
        }
    };
    Test.save_states = .init(testing.allocator);
    defer Test.save_states.deinit();
    Test.save_states.states.set(.slot_1, .{ .snapshot = .{ .id = 0, .frame_pipeline = .{}, .previous_frame_pipeline = .{} } });
    Test.save_states.request(.{ .slot = .slot_2, .action = .take_snapshot });
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "shortcuts should do nothing when save states are not allowed" {
    const Test = struct {
        var save_states: core.SaveStates(.{}) = undefined;

        fn guiFunction(_: sdk.ui.TestContext) !void {
            SaveStatesWindow.handleShortcuts(&save_states);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.keyPress(imgui.ImGuiKey_1, 1);
            ctx.keyPress(imgui.ImGuiMod_Ctrl | imgui.ImGuiKey_2, 1);
            try testing.expectEqual(null, save_states.pending_request);
        }
    };
    Test.save_states = .init(testing.allocator);
    defer Test.save_states.deinit();
    Test.save_states.states.set(.slot_1, .{ .snapshot = .{ .id = 0, .frame_pipeline = .{}, .previous_frame_pipeline = .{} } });
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}
