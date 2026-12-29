const std = @import("std");
const imgui = @import("imgui");
const sdk = @import("../../sdk/root.zig");
const core = @import("../core/root.zig");
const game = @import("../game/root.zig");
const model = @import("../model/root.zig");

pub const PracticeSetup = struct {
    side: ?model.PlayerId = null,
    character_id: ?u32 = null,
    opponent_character_id: ?u32 = null,
    stage_id: ?u32 = null,

    const Self = @This();
    const string_buffer_size = 128;
    const error_string = "error";
    const special_entity_color = imgui.ImVec4{ .x = 1, .y = 1, .z = 0, .w = 1 };

    pub fn draw(
        self: *Self,
        practice_setup: *core.PracticeSetup,
        catalog: *const game.Catalog,
        frame: ?*const model.Frame,
    ) void {
        self.fillEmptyFromFrame(frame);
        const is_busy = practice_setup.isBusy();
        {
            imgui.igBeginDisabled(is_busy);
            defer imgui.igEndDisabled();
            self.drawSideSelection();
            drawEntitySelection("Character", &self.character_id, catalog.characters);
            drawEntitySelection("Opponent", &self.opponent_character_id, catalog.characters);
            drawEntitySelection("Stage", &self.stage_id, catalog.stages);
        }
        imgui.igSpacing();
        if (is_busy) {
            if (imgui.igButton("Cancel", .{})) {
                practice_setup.cancel();
            }
            imgui.igSameLine(0, -1);
            imgui.igTextUnformatted("Setting up practice...", null);
            return;
        }
        const request: ?core.PracticeSetupRequest = block: {
            break :block .{
                .side = self.side orelse break :block null,
                .character_id = self.character_id orelse break :block null,
                .opponent_character_id = self.opponent_character_id orelse break :block null,
                .stage_id = self.stage_id orelse break :block null,
            };
        };
        const disabled = request == null or !practice_setup.is_allowed;
        {
            imgui.igBeginDisabled(disabled);
            defer imgui.igEndDisabled();
            if (imgui.igButton("Confirm", .{})) {
                _ = practice_setup.request(request.?);
            }
        }
        if (!practice_setup.is_allowed) {
            imgui.igSameLine(0, -1);
            imgui.igTextDisabled("Not available in online modes.");
        }
    }

    fn fillEmptyFromFrame(self: *Self, frame_maybe: ?*const model.Frame) void {
        const frame = frame_maybe orelse return;
        if (self.side == null) {
            self.side = frame.main_player_id;
        }
        if (self.character_id == null) {
            self.character_id = frame.getPlayerByRole(.main).character_id;
        }
        if (self.opponent_character_id == null) {
            self.opponent_character_id = frame.getPlayerByRole(.secondary).character_id;
        }
        if (self.stage_id == null) {
            self.stage_id = frame.stage_id;
        }
    }

    fn drawSideSelection(self: *Self) void {
        const label = "Side";
        imgui.igPushID_Str(label); 
        defer imgui.igPopID();
        const spacing = imgui.igGetStyle().*.ItemInnerSpacing.x;
        const sides = model.PlayerId.all;
        const button_width = (imgui.igCalcItemWidth() - spacing * (sides.len - 1)) / sides.len;
        for (sides, 0..) |side, index| {
            if (index != 0) {
                imgui.igSameLine(0, spacing);
            }
            const selected = self.side == side;
            if (selected) {
                const color = imgui.ImVec4{ .x = 0, .y = 0.4, .z = 0, .w = 1 };
                imgui.igPushStyleColor_Vec4(imgui.ImGuiCol_Button, color);
                imgui.igPushStyleColor_Vec4(imgui.ImGuiCol_ButtonHovered, color);
                imgui.igPushStyleColor_Vec4(imgui.ImGuiCol_ButtonActive, color);
            }
            defer if (selected) imgui.igPopStyleColor(3);
            if (imgui.igButton(getSideName(side), .{ .x = button_width, .y = 0 })) {
                self.side = side;
            }
        }
        imgui.igSameLine(0, spacing);
        imgui.igTextUnformatted(label, null);
    }

    fn getSideName(side: model.PlayerId) [:0]const u8 {
        return switch (side) {
            .player_1 => "Player 1",
            .player_2 => "Player 2",
        };
    }

    fn drawEntitySelection(label: [:0]const u8, id: *?u32, entities_maybe: ?game.Catalog.Entities) void {
        imgui.igPushID_Str(label);
        defer imgui.igPopID();
        const spacing = imgui.igGetStyle().*.ItemInnerSpacing.x;
        const combo_width = imgui.igCalcItemWidth() - 2 * (imgui.igGetFrameHeight() + spacing);
        const neighbors = findNeighbors(entities_maybe, id.*);
        {
            imgui.igBeginDisabled(neighbors.previous == null);
            defer imgui.igEndDisabled();
            if (imgui.igArrowButton("previous", imgui.ImGuiDir_Left)) {
                id.* = neighbors.previous;
            }
        }
        imgui.igSameLine(0, spacing);
        {
            imgui.igBeginDisabled(neighbors.next == null);
            defer imgui.igEndDisabled();
            if (imgui.igArrowButton("next", imgui.ImGuiDir_Right)) {
                id.* = neighbors.next;
            }
        }
        imgui.igSameLine(0, spacing);
        imgui.igSetNextItemWidth(combo_width);
        var preview_buffer: [string_buffer_size]u8 = undefined;
        const preview = if (id.*) |selected_id| block: {
            break :block formatEntityName(&preview_buffer, entities_maybe, selected_id);
        } else "";
        const is_special = if (id.*) |selected_id| getEntityKind(entities_maybe, selected_id) == .special else false;
        if (imgui.igBeginCombo("##dropdown", null, imgui.ImGuiComboFlags_HeightLarge)) {
            defer imgui.igEndCombo();
            drawEntityItems(id, entities_maybe);
        }
        if (imgui.igBeginComboPreview()) {
            defer imgui.igEndComboPreview();
            if (is_special) imgui.igPushStyleColor_Vec4(imgui.ImGuiCol_Text, special_entity_color);
            defer if (is_special) imgui.igPopStyleColor(1);
            imgui.igTextUnformatted(preview, null);
        }
        imgui.igSameLine(0, spacing);
        imgui.igTextUnformatted(label, null);
    }

    fn drawEntityItems(id: *?u32, entities_maybe: ?game.Catalog.Entities) void {
        const entities = entities_maybe orelse return;
        for (entities.asSlice()) |*entity| {
            if (entity.kind != .regular) {
                continue;
            }
            drawEntityItem(id, entities, entity);
        }
        var is_separator_drawn = false;
        for (entities.asSlice()) |*entity| {
            if (entity.kind != .special) {
                continue;
            }
            if (!is_separator_drawn) {
                imgui.igSeparator();
                is_separator_drawn = true;
            }
            drawEntityItem(id, entities, entity);
        }
    }

    fn drawEntityItem(id: *?u32, entities: game.Catalog.Entities, entity: *const game.Catalog.Entity) void {
        var buffer: [string_buffer_size]u8 = undefined;
        const name = formatEntityName(&buffer, entities, entity.id);
        var label_buffer: [string_buffer_size]u8 = undefined;
        const item_label = std.mem.printSentinel(&label_buffer, "{s}###{}", .{ name, entity.id }, 0) catch error_string;
        const is_special = entity.kind == .special;
        if (is_special) {
            imgui.igPushStyleColor_Vec4(imgui.ImGuiCol_Text, special_entity_color);
        }
        defer if (is_special) imgui.igPopStyleColor(1);
        if (imgui.igSelectable_Bool(item_label, id.* == entity.id, 0, .{})) {
            id.* = entity.id;
        }
    }

    const Neighbors = struct {
        previous: ?u32 = null,
        next: ?u32 = null,
    };

    fn findNeighbors(entities_maybe: ?game.Catalog.Entities, id: ?u32) Neighbors {
        const entities = entities_maybe orelse return .{};
        var first: ?u32 = null;
        var before: ?u32 = null;
        var after: ?u32 = null;
        var is_found = false;
        for ([_]game.Catalog.Entity.Kind{ .regular, .special }) |kind| {
            for (entities.asSlice()) |*entity| {
                if (entity.kind != kind) {
                    continue;
                }
                if (first == null) {
                    first = entity.id;
                }
                if (is_found) {
                    if (after == null) {
                        after = entity.id;
                    }
                } else if (entity.id == id) {
                    is_found = true;
                } else {
                    before = entity.id;
                }
            }
        }
        if (!is_found) {
            return .{ .next = first };
        }
        return .{ .previous = before, .next = after };
    }

    fn findEntity(entities_maybe: ?game.Catalog.Entities, id: u32) ?game.Catalog.Entity {
        const entities = entities_maybe orelse return null;
        for (entities.asSlice()) |*entity| {
            if (entity.id == id) {
                return entity.*;
            }
        }
        return null;
    }

    fn getEntityKind(entities_maybe: ?game.Catalog.Entities, id: u32) game.Catalog.Entity.Kind {
        const entity = findEntity(entities_maybe, id) orelse return .special;
        return entity.kind;
    }

    fn formatEntityName(buffer: []u8, entities_maybe: ?game.Catalog.Entities, id: u32) [:0]const u8 {
        const entity = findEntity(entities_maybe, id);
        const name = if (entity) |*e| e.name.asSlice() else "";
        const kind = if (entity) |*e| e.kind else .special;
        if (name.len == 0) {
            return std.mem.printSentinel(buffer, "ID: {}", .{id}, 0) catch error_string;
        }
        return switch (kind) {
            .regular => std.mem.printSentinel(buffer, "{s}", .{name}, 0),
            .special => std.mem.printSentinel(buffer, "{s} (ID: {})", .{ name, id }, 0),
        } catch error_string;
    }
};

const testing = std.testing;

test "should request the practice setup with the selected values when confirm is clicked" {
    const Test = struct {
        var ui_setup = PracticeSetup{};
        var practice_setup = core.PracticeSetup{ .is_allowed = true };
        var catalog = game.Catalog{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            ui_setup.draw(&practice_setup, &catalog, null);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("Window");
            ctx.itemClick("Side/Player 2", imgui.ImGuiMouseButton_Left, 0);
            ctx.itemClick("Character/##dropdown", imgui.ImGuiMouseButton_Left, 0);
            ctx.itemClick("//$FOCUSED/###2", imgui.ImGuiMouseButton_Left, 0);
            ctx.itemClick("Opponent/##dropdown", imgui.ImGuiMouseButton_Left, 0);
            ctx.itemClick("//$FOCUSED/###1", imgui.ImGuiMouseButton_Left, 0);
            ctx.itemClick("Stage/##dropdown", imgui.ImGuiMouseButton_Left, 0);
            ctx.itemClick("//$FOCUSED/###3", imgui.ImGuiMouseButton_Left, 0);
            ctx.itemClick("Confirm", imgui.ImGuiMouseButton_Left, 0);

            const request = practice_setup.getPendingRequest() orelse return error.TestUnexpectedResult;
            try testing.expectEqual(model.PlayerId.player_2, request.side);
            try testing.expectEqual(2, request.character_id);
            try testing.expectEqual(1, request.opponent_character_id);
            try testing.expectEqual(3, request.stage_id);
        }
    };
    var characters = game.Catalog.Entities.empty;
    try characters.append(.{ .id = 1, .name = .fromSliceTrimmed("CHARACTER 1"), .kind = .regular });
    try characters.append(.{ .id = 2, .name = .fromSliceTrimmed("CHARACTER 2"), .kind = .regular });
    var stages = game.Catalog.Entities.empty;
    try stages.append(.{ .id = 3, .name = .fromSliceTrimmed("STAGE 3"), .kind = .regular });
    Test.catalog = .{ .characters = characters, .stages = stages };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should fill the selection from the current frame" {
    const Test = struct {
        var ui_setup = PracticeSetup{};
        var practice_setup = core.PracticeSetup{ .is_allowed = true };
        const catalog = game.Catalog{};
        const frame = model.Frame{
            .stage_id = 5,
            .main_player_id = .player_2,
            .players = .{ .{ .character_id = 7 }, .{ .character_id = 8 } },
        };

        fn guiFunction(_: sdk.ui.TestContext) !void {
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            ui_setup.draw(&practice_setup, &catalog, &frame);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("Window");
            ctx.itemClick("Confirm", imgui.ImGuiMouseButton_Left, 0);

            const request = practice_setup.getPendingRequest() orelse return error.TestUnexpectedResult;
            try testing.expectEqual(model.PlayerId.player_2, request.side);
            try testing.expectEqual(8, request.character_id);
            try testing.expectEqual(7, request.opponent_character_id);
            try testing.expectEqual(5, request.stage_id);
        }
    };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should not request the practice setup when it is not allowed" {
    const Test = struct {
        var ui_setup = PracticeSetup{
            .side = .player_1,
            .character_id = 1,
            .opponent_character_id = 2,
            .stage_id = 3,
        };
        var practice_setup = core.PracticeSetup{ .is_allowed = false };
        const catalog = game.Catalog{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            ui_setup.draw(&practice_setup, &catalog, null);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("Window");
            ctx.itemClick("Confirm", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(null, practice_setup.getPendingRequest());
        }
    };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "side buttons should select the side" {
    const Test = struct {
        var ui_setup = PracticeSetup{ .side = .player_1 };
        var practice_setup = core.PracticeSetup{ .is_allowed = true };
        const catalog = game.Catalog{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            ui_setup.draw(&practice_setup, &catalog, null);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("Window");
            ctx.itemClick("Side/Player 2", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(.player_2, ui_setup.side);
            ctx.itemClick("Side/Player 1", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(.player_1, ui_setup.side);
        }
    };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "character arrows should select the previous and next character with regular characters before special ones" {
    const Test = struct {
        var ui_setup = PracticeSetup{ .character_id = 1 };
        var practice_setup = core.PracticeSetup{ .is_allowed = true };
        var catalog = game.Catalog{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            ui_setup.draw(&practice_setup, &catalog, null);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("Window");
            const disabled = imgui.ImGuiItemFlags_Disabled;
            try testing.expect(ctx.itemInfo("Character/previous", 0).ItemFlags & disabled != 0);
            try testing.expect(ctx.itemInfo("Character/next", 0).ItemFlags & disabled == 0);

            ctx.itemClick("Character/next", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(3, ui_setup.character_id);
            ctx.itemClick("Character/next", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(2, ui_setup.character_id);
            ctx.yield(1);
            try testing.expect(ctx.itemInfo("Character/previous", 0).ItemFlags & disabled == 0);
            try testing.expect(ctx.itemInfo("Character/next", 0).ItemFlags & disabled != 0);

            ctx.itemClick("Character/previous", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(3, ui_setup.character_id);
            ctx.itemClick("Character/previous", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(1, ui_setup.character_id);
        }
    };
    var characters = game.Catalog.Entities.empty;
    try characters.append(.{ .id = 1, .name = .fromSliceTrimmed("CHARACTER 1"), .kind = .regular });
    try characters.append(.{ .id = 2, .name = .fromSliceTrimmed("CHARACTER 2"), .kind = .special });
    try characters.append(.{ .id = 3, .name = .fromSliceTrimmed("CHARACTER 3"), .kind = .regular });
    Test.catalog = .{ .characters = characters };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "opponent and stage arrows should select the next and previous entity" {
    const Test = struct {
        var ui_setup = PracticeSetup{ .opponent_character_id = 1, .stage_id = 4 };
        var practice_setup = core.PracticeSetup{ .is_allowed = true };
        var catalog = game.Catalog{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            ui_setup.draw(&practice_setup, &catalog, null);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("Window");
            ctx.itemClick("Opponent/next", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(2, ui_setup.opponent_character_id);
            ctx.itemClick("Stage/previous", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(3, ui_setup.stage_id);
        }
    };
    var characters = game.Catalog.Entities.empty;
    try characters.append(.{ .id = 1, .name = .fromSliceTrimmed("CHARACTER 1"), .kind = .regular });
    try characters.append(.{ .id = 2, .name = .fromSliceTrimmed("CHARACTER 2"), .kind = .regular });
    var stages = game.Catalog.Entities.empty;
    try stages.append(.{ .id = 3, .name = .fromSliceTrimmed("STAGE 3"), .kind = .regular });
    try stages.append(.{ .id = 4, .name = .fromSliceTrimmed("STAGE 4"), .kind = .regular });
    Test.catalog = .{ .characters = characters, .stages = stages };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "only next arrow should be enabled and select the first character when the selection is empty or not in the list" {
    const Test = struct {
        var ui_setup = PracticeSetup{};
        var practice_setup = core.PracticeSetup{ .is_allowed = true };
        var catalog = game.Catalog{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            ui_setup.draw(&practice_setup, &catalog, null);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("Window");
            const disabled = imgui.ImGuiItemFlags_Disabled;
            try testing.expect(ctx.itemInfo("Character/previous", 0).ItemFlags & disabled != 0);
            ctx.itemClick("Character/next", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(1, ui_setup.character_id);

            ui_setup.character_id = 4;
            ctx.yield(1);
            try testing.expect(ctx.itemInfo("Character/previous", 0).ItemFlags & disabled != 0);
            ctx.itemClick("Character/next", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(1, ui_setup.character_id);
        }
    };
    var characters = game.Catalog.Entities.empty;
    try characters.append(.{ .id = 1, .name = .fromSliceTrimmed("CHARACTER 1"), .kind = .regular });
    try characters.append(.{ .id = 2, .name = .fromSliceTrimmed("CHARACTER 2"), .kind = .special });
    try characters.append(.{ .id = 3, .name = .fromSliceTrimmed("CHARACTER 3"), .kind = .regular });
    Test.catalog = .{ .characters = characters };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should cancel the practice setup when cancel is clicked while busy" {
    const Test = struct {
        var ui_setup = PracticeSetup{};
        var practice_setup = core.PracticeSetup{ .is_allowed = true };
        const catalog = game.Catalog{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            ui_setup.draw(&practice_setup, &catalog, null);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("Window");
            ctx.itemClick("Cancel", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(null, practice_setup.getPendingRequest());
            try testing.expectEqual(true, practice_setup.is_cancel_requested);
        }
    };
    _ = Test.practice_setup.request(.{ .side = .player_1, .character_id = 1, .opponent_character_id = 2, .stage_id = 3 });
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}
