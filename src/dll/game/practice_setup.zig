const std = @import("std");
const builtin = @import("builtin");
const build_info = @import("build_info");
const sdk = @import("../../sdk/root.zig");
const game = @import("root.zig");

const placeholder_character_id: u32 = 0;
const placeholder_opponent_character_id: u32 = 1;
const main_menu_practice_cursor_column: u32 = 2;
const main_menu_practice_cursor_row: u32 = 4;
const quick_select_menu_page = 0;
const quick_select_menu_item = 9;

pub const PracticeSetupTarget = struct {
    side: Side,
    character_id: u32,
    opponent_character_id: u32,
    stage_id: u32,

    pub const Side = enum {
        player_1,
        player_2,

        pub fn getOther(self: @This()) @This() {
            return switch (self) {
                .player_1 => .player_2,
                .player_2 => .player_1,
            };
        }

        pub fn getIndex(self: @This()) usize {
            return switch (self) {
                .player_1 => 0,
                .player_2 => 1,
            };
        }

        pub fn toGame(self: @This(), comptime game_id: build_info.Game) game.SelectionSide(game_id) {
            return switch (self) {
                .player_1 => .player_1,
                .player_2 => .player_2,
            };
        }
    };
};

pub const PracticeSetupLocation = enum {
    practice,
    main_menu,
    elsewhere,
};

pub const PracticeSetupStatus = enum {
    in_progress,
    done,
};

pub const PracticeSetupRoute = enum {
    quick_select,
    main_menu,

    pub fn getName(self: @This()) [:0]const u8 {
        return switch (self) {
            .quick_select => "quick select",
            .main_menu => "main menu",
        };
    }
};

pub const PracticeSetup = struct {
    target: PracticeSetupTarget,
    step: Step,
    step_ticks: u32 = 0,

    const Self = @This();
    pub const Step = union(enum) {
        request_main_menu,
        choose_practice: struct { previous_game_mode: usize },
        select_side,
        select_characters,
        select_stage,
        open_pause_menu,
        release_pause_request,
        open_quick_select,
        select_player,
        select_opponent,
        replace_characters,
        wait_for_practice: struct {
            saved_preferred_selection: ?game.PreferredSelection,
            has_left_match: bool = false,
        },
    };

    pub const retry_ticks = 60;
    pub const timeout_ticks = 3600;

    pub fn start(
        comptime game_id: build_info.Game,
        game_memory: *const game.Memory(game_id),
        target: *const PracticeSetupTarget,
        location: PracticeSetupLocation,
    ) !Self {
        const route = chooseRoute(game_id, game_memory, target, location);
        checkRequirements(game_id, game_memory, route) catch |err| {
            sdk.misc.error_context.append("The {s} route is not available.", .{route.getName()});
            return err;
        };
        std.log.info(
            "Setting up practice using the {s} route. (side: {t}, character: {}, opponent: {}, stage: {})",
            .{ route.getName(), target.side, target.character_id, target.opponent_character_id, target.stage_id },
        );
        const first_step: Step = switch (route) {
            .quick_select => .open_pause_menu,
            .main_menu => switch (location) {
                .main_menu => .{ .choose_practice = .{ .previous_game_mode = 0 } },
                .practice, .elsewhere => .request_main_menu,
            },
        };
        return .{ .target = target.*, .step = first_step };
    }

    fn chooseRoute(
        comptime game_id: build_info.Game,
        game_memory: *const game.Memory(game_id),
        target: *const PracticeSetupTarget,
        location: PracticeSetupLocation,
    ) PracticeSetupRoute {
        switch (location) {
            .practice => {},
            .main_menu, .elsewhere => return .main_menu,
        }
        if (!isInMatch(game_id, game_memory)) {
            return .main_menu;
        }
        switch (game_id) {
            .t8 => return .quick_select,
            .t7 => {
                const ruleset = game_memory.ruleset.toConstPointer() orelse return .main_menu;
                if (ruleset.stage_id != target.stage_id) {
                    return .main_menu;
                }
                return .quick_select;
            },
        }
    }

    fn isInMatch(comptime game_id: build_info.Game, game_memory: *const game.Memory(game_id)) bool {
        const specific = &game_memory.specific;
        switch (game_id) {
            .t7 => {
                const manager = specific.practice_manager.toConstPointer() orelse return false;
                const battle_manager = specific.battle_manager.toConstPointer() orelse return false;
                return manager.is_in_match == .true and battle_manager.is_battle_ready == .true;
            },
            .t8 => {
                const task = specific.practice_task.toConstPointer() orelse return false;
                return task.is_in_match == .true;
            },
        }
    }

    pub fn isOnline(comptime game_id: build_info.Game, game_memory: *const game.Memory(game_id)) bool {
        const game_type = game_memory.game_type.toConstPointer() orelse return true;
        return game_type.* != .offline;
    }

    pub fn isAtMainMenu(comptime game_id: build_info.Game, game_memory: *const game.Memory(game_id)) bool {
        const specific = &game_memory.specific;
        switch (game_id) {
            .t7 => {
                const game_mode = specific.game_mode.toConstPointer() orelse return false;
                const address = findOwnedObject(&game_mode.owned_objects, specific.main_menu_deleter orelse return false, null);
                const main_menu = objectAt(game.MainMenu, address orelse return false) orelse return false;
                return main_menu.is_decided != .true;
            },
            .t8 => {
                const controller = specific.main_menu_controller.toConstPointer() orelse return false;
                return controller.is_done != .true and controller.is_decided != .true;
            },
        }
    }

    fn checkRequirements(
        comptime game_id: build_info.Game,
        game_memory: *const game.Memory(game_id),
        route: PracticeSetupRoute,
    ) !void {
        switch (game_id) {
            .t7 => {
                const specific = &game_memory.specific;
                if (route == .main_menu and
                    (specific.side_select_deleter == null or specific.character_select_vtable == null))
                {
                    sdk.misc.error_context.new("The character select screens were not found in the game memory.", .{});
                    return error.Unavailable;
                }
                if (route == .main_menu and specific.main_menu_deleter == null) {
                    sdk.misc.error_context.new("The main menu was not found in the game memory.", .{});
                    return error.Unavailable;
                }
            },
            .t8 => {
                if (route == .quick_select and game_memory.specific.quick_select_vtable == null) {
                    sdk.misc.error_context.new("The quick select screen was not found in the game memory.", .{});
                    return error.Unavailable;
                }
            },
        }
    }

    pub fn finish(self: *Self, comptime game_id: build_info.Game, game_memory: *const game.Memory(game_id)) void {
        if (game_memory.allow_all_characters.toMutablePointer()) |allow| {
            allow.* = false;
        }
        switch (self.step) {
            .wait_for_practice => |*payload| switch (game_id) {
                .t7 => {},
                .t8 => {
                    const saved = payload.saved_preferred_selection orelse return;
                    payload.saved_preferred_selection = null;
                    const preferred = game_memory.specific.preferred_selection.toMutablePointer() orelse {
                        if (!builtin.is_test) {
                            sdk.misc.error_context.new("Failed to find the preferred practice selection.", .{});
                            sdk.misc.error_context.append("Failed to restore the preferred practice selection.", .{});
                            sdk.misc.error_context.logError(error.NotFound);
                        }
                        return;
                    };
                    preferred.* = saved;
                    std.log.debug("Preferred practice selection restored.", .{});
                },
            },
            .release_pause_request => switch (game_id) {
                .t7 => {
                    const handler = game_memory.specific.controller_disconnect_handler.toMutablePointer() orelse return;
                    handler.is_pause_requested = .false;
                },
                .t8 => {},
            },
            else => {},
        }
    }

    pub fn update(
        self: *Self,
        comptime game_id: build_info.Game,
        game_memory: *const game.Memory(game_id),
    ) !PracticeSetupStatus {
        if (self.step_ticks >= timeout_ticks) {
            sdk.misc.error_context.new("Timed out on step: {t}", .{std.meta.activeTag(self.step)});
            return error.Timeout;
        }
        self.step_ticks += 1;
        const next_step = self.performStep(game_id, game_memory) catch |err| {
            sdk.misc.error_context.append("Failed to perform step: {t}", .{std.meta.activeTag(self.step)});
            return err;
        } orelse return .in_progress;
        if (next_step == null) {
            self.warnAboutReplacedCharacters(game_id, game_memory);
            return .done;
        }
        std.log.info("Practice setup step: {t}", .{std.meta.activeTag(next_step.?)});
        self.step = next_step.?;
        self.step_ticks = 0;
        return .in_progress;
    }

    fn performStep(self: *Self, comptime game_id: build_info.Game, game_memory: *const game.Memory(game_id)) !??Step {
        return switch (game_id) {
            .t7 => self.performT7Step(game_memory),
            .t8 => self.performT8Step(game_memory),
        };
    }

    fn performT7Step(self: *Self, game_memory: *const game.Memory(.t7)) !??Step {
        const specific = &game_memory.specific;
        switch (self.step) {
            .request_main_menu => {
                const sequence = specific.game_sequence.toMutablePointer() orelse return null;
                const game_mode_address = specific.game_mode.findAddress() orelse 0;
                sequence.request = .main_menu;
                return .{ .choose_practice = .{ .previous_game_mode = game_mode_address } };
            },
            .choose_practice => |payload| {
                const game_mode_address = specific.game_mode.findAddress() orelse return null;
                if (game_mode_address == payload.previous_game_mode) {
                    return null;
                }
                const game_mode = specific.game_mode.toConstPointer() orelse return null;
                const address = findOwnedObject(&game_mode.owned_objects, specific.main_menu_deleter, null);
                const main_menu = objectAt(game.MainMenu, address orelse return null) orelse return null;
                if (main_menu.selection != .practice) {
                    main_menu.cursor_column = main_menu_practice_cursor_column;
                    main_menu.cursor_row = main_menu_practice_cursor_row;
                    return null;
                }
                main_menu.is_decided = .true;
                return .select_side;
            },
            .select_side => {
                const character_select = findT7CharacterSelect(game_memory) orelse return null;
                const address = findOwnedObject(&character_select.owned_objects, specific.side_select_deleter, null);
                const side_select = objectAt(game.SideSelect, address orelse return null) orelse return null;
                side_select.side = self.target.side.toGame(.t7);
                side_select.is_decided = .true;
                return .select_characters;
            },
            .select_characters => {
                const character_select = findT7CharacterSelect(game_memory) orelse return null;
                const screen = character_select.character_screen.toMutablePointer() orelse return null;
                if (screen.is_loaded != .true) {
                    return null;
                }
                const grid = specific.character_grid.toConstPointer() orelse return null;
                const cell = findCharacterGridCell(grid, placeholder_character_id) orelse {
                    sdk.misc.error_context.new(
                        "Character {} was not found on the character select screen.",
                        .{placeholder_character_id},
                    );
                    return error.NotFound;
                };
                const player_index = self.target.side.getIndex();
                const player_side = &screen.sides[player_index];
                if (player_side.character_id != placeholder_character_id) {
                    player_side.cursor_column = cell.column;
                    player_side.cursor_row = cell.row;
                    return null;
                }
                screen.sides[1 - player_index].character_id = placeholder_character_id;
                screen.is_decided = .true;
                return .select_stage;
            },
            .select_stage => {
                const character_select = findT7CharacterSelect(game_memory) orelse return null;
                if (character_select.character_screen.address != 0) {
                    return null;
                }
                const screen = character_select.stage_screen.toMutablePointer() orelse return null;
                const player = findPlayerSelection(.t7, game_memory, .human) orelse return null;
                const opponent = findPlayerSelection(.t7, game_memory, .cpu) orelse return null;
                setT7PlayerSelection(player, self.target.side, self.target.character_id);
                setT7PlayerSelection(opponent, self.target.side.getOther(), self.target.opponent_character_id);
                if (game_memory.allow_all_characters.toMutablePointer()) |allow| {
                    allow.* = true;
                }
                screen.is_random = .false;
                screen.stage_id = self.target.stage_id;
                screen.is_decided = .true;
                return .{ .wait_for_practice = .{ .saved_preferred_selection = null } };
            },
            .open_pause_menu => {
                if (!isInMatch(.t7, game_memory)) {
                    return null;
                }
                const handler = specific.controller_disconnect_handler.toMutablePointer() orelse return null;
                handler.is_pause_requested = .true;
                return .release_pause_request;
            },
            .release_pause_request => {
                const handler = specific.controller_disconnect_handler.toMutablePointer() orelse return null;
                handler.is_pause_requested = .false;
                return .open_quick_select;
            },
            .open_quick_select => {
                const battle_manager = specific.battle_manager.toConstPointer() orelse return null;
                if (battle_manager.quick_select.toConstPointer() != null) {
                    return .select_player;
                }
                const manager = specific.practice_manager.toConstPointer() orelse return null;
                const pause_menu = manager.pause_menu.toMutablePointer() orelse return null;
                if (pause_menu.is_open != .true or !self.shouldRetry()) {
                    return null;
                }
                const input_manager = specific.input_manager.toMutablePointer() orelse return null;
                pause_menu.page = quick_select_menu_page;
                pause_menu.item = quick_select_menu_item;
                input_manager.menu_extra_held_buttons.decide = true;
                return null;
            },
            .select_player => {
                const battle_manager = specific.battle_manager.toConstPointer() orelse return null;
                const screen = battle_manager.quick_select.toMutablePointer() orelse return null;
                if (screen.is_ready != .true) {
                    return null;
                }
                const player = findPlayerSelection(.t7, game_memory, .human) orelse return null;
                const opponent = findPlayerSelection(.t7, game_memory, .cpu) orelse return null;
                setT7PlayerSelection(player, self.target.side, self.target.character_id);
                setT7PlayerSelection(opponent, self.target.side.getOther(), self.target.opponent_character_id);
                if (game_memory.allow_all_characters.toMutablePointer()) |allow| {
                    allow.* = true;
                }
                screen.is_player_decided = .true;
                screen.is_opponent_decided = .true;
                return .{ .wait_for_practice = .{ .saved_preferred_selection = null } };
            },
            .select_opponent, .replace_characters => unreachable,
            .wait_for_practice => |*payload| {
                if (!isInMatch(.t7, game_memory)) {
                    payload.has_left_match = true;
                    return null;
                }
                if (!payload.has_left_match) {
                    return null;
                }
                return @as(?Step, null);
            },
        }
    }

    fn performT8Step(self: *Self, game_memory: *const game.Memory(.t8)) !??Step {
        const specific = &game_memory.specific;
        switch (self.step) {
            .request_main_menu => {
                const session_manager = specific.session_manager.toMutablePointer() orelse return null;
                session_manager.return_request = .main_menu;
                return .{ .choose_practice = .{ .previous_game_mode = 0 } };
            },
            .choose_practice => {
                const controller = specific.main_menu_controller.toMutablePointer() orelse return null;
                if (controller.is_done == .true or controller.is_decided == .true) {
                    return null;
                }
                const preferred = specific.preferred_selection.toMutablePointer() orelse return null;
                const saved = preferred.*;
                const opponent_placeholder = self.getOpponentPlaceholder(game_memory);
                preferred.* = .{
                    .is_enabled = .true,
                    .use_values = .true,
                    .player_character = @truncate(placeholder_character_id),
                    .player_costume = 0,
                    .player_preset = 0xFF,
                    .opponent_character = @truncate(opponent_placeholder),
                    .opponent_costume = 0,
                    .opponent_preset = 0xFF,
                    .stage = @truncate(self.target.stage_id),
                    .player_side = self.target.side.toGame(.t8),
                    .is_side_random = .false,
                };
                controller.selection = .practice;
                controller.sub_selection = 0;
                controller.is_decided = .true;
                if (game_memory.allow_all_characters.toMutablePointer()) |allow| {
                    allow.* = true;
                }
                return .{ .wait_for_practice = .{ .saved_preferred_selection = saved } };
            },
            .open_pause_menu => {
                if (!isInMatch(.t8, game_memory)) {
                    return null;
                }
                const task = specific.practice_task.toMutablePointer() orelse return null;
                task.is_pause_requested = .true;
                return .open_quick_select;
            },
            .open_quick_select => {
                const task = specific.practice_task.toConstPointer() orelse return null;
                const pause_menu = task.pause_menu.toMutablePointer() orelse return null;
                if (findOwnedObject(&pause_menu.owned_objects, null, specific.quick_select_vtable) != null) {
                    return .select_player;
                }
                if (!self.shouldRetry()) {
                    return null;
                }
                const page = findT8QuickSelectPage(game_memory) orelse {
                    std.log.info("The pause menu has no quick select page. Using the main menu route instead.", .{});
                    return .request_main_menu;
                };
                pause_menu.page_to_hover = page;
                pause_menu.page_to_click = page;
                return null;
            },
            .select_player => {
                const screen = findT8QuickSelect(game_memory) orelse return null;
                const side = &screen.sides[0];
                if (side.is_active != .true) {
                    return null;
                }
                const is_followed = followRosterIndex(screen, side, placeholder_character_id) catch |err| {
                    sdk.misc.error_context.append("Failed to select the player's placeholder character.", .{});
                    return err;
                };
                if (!is_followed) {
                    return null;
                }
                side.costume = 0;
                side.preset = -1;
                side.stage_id = self.target.stage_id;
                side.player_id = self.target.side.toGame(.t8);
                if (findPlayerSelection(.t8, game_memory, .human)) |player| {
                    player.is_side_random = .false;
                }
                side.is_decided = .true;
                return .select_opponent;
            },
            .select_opponent => {
                const screen = findT8QuickSelect(game_memory) orelse return null;
                const side = &screen.sides[1];
                side.is_active = .true;
                const is_followed = followRosterIndex(screen, side, self.getOpponentPlaceholder(game_memory)) catch |err| {
                    sdk.misc.error_context.append("Failed to select the opponent's placeholder character.", .{});
                    return err;
                };
                if (!is_followed) {
                    return null;
                }
                side.costume = 0;
                side.preset = -1;
                side.is_decided = .true;
                return .replace_characters;
            },
            .replace_characters => {
                const screen = findT8QuickSelect(game_memory) orelse {
                    sdk.misc.error_context.new("The quick select screen closed before the characters were replaced.", .{});
                    return error.MissedWindow;
                };
                if (screen.is_done != .true) {
                    return null;
                }
                const player = findPlayerSelection(.t8, game_memory, .human);
                const opponent = findPlayerSelection(.t8, game_memory, .cpu);
                if (player == null or opponent == null) {
                    sdk.misc.error_context.new("Failed to find the player selections.", .{});
                    return error.NotFound;
                }
                player.?.character_id = self.target.character_id;
                opponent.?.character_id = self.target.opponent_character_id;
                if (game_memory.allow_all_characters.toMutablePointer()) |allow| {
                    allow.* = true;
                }
                return .{ .wait_for_practice = .{ .saved_preferred_selection = null } };
            },
            .wait_for_practice => |*payload| {
                if (findT8PracticeBattleSettings(game_memory)) |settings| {
                    const player_index = self.target.side.getIndex();
                    settings.players[player_index].character_id = self.target.character_id;
                    settings.players[1 - player_index].character_id = self.target.opponent_character_id;
                }
                if (!isInMatch(.t8, game_memory)) {
                    payload.has_left_match = true;
                    return null;
                }
                if (!payload.has_left_match) {
                    return null;
                }
                return @as(?Step, null);
            },
            .select_side,
            .select_characters,
            .select_stage,
            .release_pause_request,
            => unreachable,
        }
    }

    fn warnAboutReplacedCharacters(
        self: *const Self,
        comptime game_id: build_info.Game,
        game_memory: *const game.Memory(game_id),
    ) void {
        const pairs = [_]struct { kind: PlayerKind, target: u32, name: []const u8 }{
            .{ .kind = .human, .target = self.target.character_id, .name = "your character" },
            .{ .kind = .cpu, .target = self.target.opponent_character_id, .name = "the opponent" },
        };
        for (pairs) |pair| {
            const selection = findPlayerSelection(game_id, game_memory, pair.kind) orelse continue;
            if (selection.character_id == pair.target) {
                continue;
            }
            std.log.warn(
                "The game replaced {s} ({}) with character {}.",
                .{ pair.name, pair.target, selection.character_id },
            );
        }
    }

    fn shouldRetry(self: *const Self) bool {
        return (self.step_ticks - 1) % retry_ticks == 0;
    }

    fn getOpponentPlaceholder(self: *const Self, game_memory: *const game.Memory(.t8)) u32 {
        if (self.target.character_id != self.target.opponent_character_id) {
            return placeholder_opponent_character_id;
        }
        const character = game_memory.catalog.findCharacter(self.target.character_id) orelse {
            return placeholder_opponent_character_id;
        };
        return switch (character.kind) {
            .regular => placeholder_character_id,
            .special => placeholder_opponent_character_id,
        };
    }

    const PlayerKind = enum { human, cpu };

    fn findPlayerSelection(
        comptime game_id: build_info.Game,
        game_memory: *const game.Memory(game_id),
        kind: PlayerKind,
    ) ?*game.PlayerSelection(game_id) {
        const vector = game_memory.player_selections.toConstPointer() orelse return null;
        const selections = vector.toConstSlice() orelse return null;
        if (selections.len > max_player_selections) {
            return null;
        }
        for (selections) |*pointer| {
            const selection = pointer.toMutablePointer() orelse continue;
            const is_human = selection.is_human == .true;
            if (is_human == (kind == .human)) {
                return selection;
            }
        }
        return null;
    }

    fn setT7PlayerSelection(
        selection: *game.PlayerSelection(.t7),
        side: PracticeSetupTarget.Side,
        character_id: u32,
    ) void {
        selection.player_id = side.toGame(.t7);
        selection.character_id = character_id;
        selection.previous_character_id = character_id;
        selection.customization_character_id = character_id;
        selection.outfit = 0;
    }

    fn findT7CharacterSelect(game_memory: *const game.Memory(.t7)) ?*game.CharacterSelect {
        const game_mode = game_memory.specific.game_mode.toConstPointer() orelse return null;
        const vtable = game_memory.specific.character_select_vtable orelse return null;
        const address = findOwnedObject(&game_mode.owned_objects, null, vtable) orelse return null;
        return objectAt(game.CharacterSelect, address);
    }

    fn followRosterIndex(screen: *const game.QuickSelect(.t8), side: *game.QuickSelectSide, character_id: u32) !bool {
        const roster_index = findRosterIndex(screen, character_id) orelse {
            sdk.misc.error_context.new("Character {} was not found on the quick select screen.", .{character_id});
            return error.NotFound;
        };
        if (side.roster_index == roster_index and side.character_id == character_id) {
            return true;
        }
        side.roster_index = roster_index;
        return false;
    }

    fn findT8QuickSelectPage(game_memory: *const game.Memory(.t8)) ?i32 {
        const pages = game_memory.specific.pause_menu_pages.toConstPointer() orelse return null;
        for (pages, 0..) |*page, index| {
            switch (page.action) {
                .end => return null,
                .quick_select => return @intCast(index),
                else => {},
            }
        }
        return null;
    }

    fn findT8PracticeBattleSettings(game_memory: *const game.Memory(.t8)) ?*game.BattleSettings {
        const manager = game_memory.specific.mode_manager.toConstPointer() orelse return null;
        if (manager.modes.len > max_modes) {
            return null;
        }
        var iterator = manager.modes.iterator();
        while (iterator.next()) |entry| {
            if (entry.mode_id != .practice) {
                continue;
            }
            const context = entry.context.toConstPointer() orelse return null;
            return context.battle_settings.toMutablePointer();
        }
        return null;
    }

    fn findT8QuickSelect(game_memory: *const game.Memory(.t8)) ?*game.QuickSelect(.t8) {
        const task = game_memory.specific.practice_task.toConstPointer() orelse return null;
        const pause_menu = task.pause_menu.toConstPointer() orelse return null;
        const vtable = game_memory.specific.quick_select_vtable orelse return null;
        const address = findOwnedObject(&pause_menu.owned_objects, null, vtable) orelse return null;
        return objectAt(game.QuickSelect(.t8), address);
    }
};

fn objectAt(comptime Type: type, address: usize) ?*Type {
    const pointer = sdk.memory.Pointer(Type){ .address = address };
    return pointer.toMutablePointer();
}

const max_player_selections = 8;
const max_modes = 64;
const max_owned_objects = 256;

fn findOwnedObject(owned_objects: *const game.OwnedObjects, deleter: ?usize, vtable: ?usize) ?usize {
    const entries = owned_objects.toConstSlice() orelse return null;
    if (entries.len > max_owned_objects) {
        return null;
    }
    for (entries) |*entry| {
        if (entry.object == 0) {
            continue;
        }
        if (deleter) |d| {
            if (entry.deleter != d) {
                continue;
            }
        }
        if (vtable) |v| {
            const object_vtable = sdk.memory.dereferenceMisaligned(usize, entry.object) catch continue;
            if (object_vtable != v) {
                continue;
            }
        }
        return entry.object;
    }
    return null;
}

const CharacterGridCell = struct {
    column: u32,
    row: u32,
};

const max_character_grid_rows = 16;
const character_grid_columns = 19;

fn findCharacterGridCell(grid: *const game.CharacterGrid, character_id: u32) ?CharacterGridCell {
    const rows = grid.rows.toConstSlice() orelse return null;
    if (rows.len > max_character_grid_rows) {
        return null;
    }
    for (rows, 0..) |*row, row_index| {
        const cells = row.toConstSlice() orelse continue;
        const columns: usize = @min(cells.len, character_grid_columns);
        for (cells[0..columns], 0..) |cell, column_index| {
            if (cell == character_id) {
                return .{ .column = @intCast(column_index), .row = @intCast(row_index) };
            }
        }
    }
    return null;
}

const max_roster_len = 256;

fn findRosterIndex(screen: *const game.QuickSelect(.t8), character_id: u32) ?i32 {
    const roster = screen.character_roster.toConstSlice() orelse return null;
    if (roster.len > max_roster_len) {
        return null;
    }
    for (roster, 0..) |id, index| {
        if (id == @as(i32, @bitCast(character_id))) {
            return @intCast(index);
        }
    }
    return null;
}

const testing = std.testing;

test "start should use quick select only in a running practice match" {
    const task = game.PracticeTask{ .is_in_match = .true };
    const memory = game.Memory(.t8).testingInit(.{ .specific = .{ .practice_task = &task, .quick_select_vtable = 0x40 } });
    const target = PracticeSetupTarget{ .side = .player_1, .character_id = 1, .opponent_character_id = 2, .stage_id = 3 };
    const from_replay = try PracticeSetup.start(.t8, &memory, &target, .elsewhere);
    try testing.expectEqual(.request_main_menu, std.meta.activeTag(from_replay.step));
    const from_main_menu = try PracticeSetup.start(.t8, &memory, &target, .main_menu);
    try testing.expectEqual(.choose_practice, std.meta.activeTag(from_main_menu.step));
    const from_practice = try PracticeSetup.start(.t8, &memory, &target, .practice);
    try testing.expectEqual(.open_pause_menu, std.meta.activeTag(from_practice.step));
}

test "isOnline should detect the online modes and count unknown as online" {
    var t7_game_type = game.GameType(.t7).offline;
    var t7_memory = game.Memory(.t7).testingInit(.{});
    try testing.expectEqual(true, PracticeSetup.isOnline(.t7, &t7_memory));
    t7_memory.game_type = .fromPointer(&t7_game_type);
    try testing.expectEqual(false, PracticeSetup.isOnline(.t7, &t7_memory));
    t7_game_type = @fromBackingInt(0);
    try testing.expectEqual(true, PracticeSetup.isOnline(.t7, &t7_memory));

    var game_type = game.GameType(.t8).offline;
    var t8_memory = game.Memory(.t8).testingInit(.{});
    try testing.expectEqual(true, PracticeSetup.isOnline(.t8, &t8_memory));
    t8_memory.game_type = .fromPointer(&game_type);
    try testing.expectEqual(false, PracticeSetup.isOnline(.t8, &t8_memory));
    game_type = @fromBackingInt(2);
    try testing.expectEqual(true, PracticeSetup.isOnline(.t8, &t8_memory));
}

test "start should go through the main menu when paused in practice" {
    const t7_manager = game.PracticeManager{ .is_in_match = .false };
    const t7_battle_manager = game.BattleManager{ .is_battle_ready = .true };
    const t7_memory = game.Memory(.t7).testingInit(.{
        .specific = .{
            .practice_manager = &t7_manager,
            .battle_manager = &t7_battle_manager,
            .main_menu_deleter = 0x10,
            .side_select_deleter = 0x20,
            .character_select_vtable = 0x30,
        },
    });
    const t8_task = game.PracticeTask{ .is_in_match = .false };
    const t8_memory = game.Memory(.t8).testingInit(.{ .specific = .{ .practice_task = &t8_task } });
    const target = PracticeSetupTarget{ .side = .player_1, .character_id = 1, .opponent_character_id = 2, .stage_id = 3 };
    const t7_setup = try PracticeSetup.start(.t7, &t7_memory, &target, .practice);
    try testing.expectEqual(.request_main_menu, std.meta.activeTag(t7_setup.step));
    const t8_setup = try PracticeSetup.start(.t8, &t8_memory, &target, .practice);
    try testing.expectEqual(.request_main_menu, std.meta.activeTag(t8_setup.step));
}

test "start should skip returning to the main menu when already there" {
    const memory = game.Memory(.t8).testingInit(.{});
    const target = PracticeSetupTarget{ .side = .player_1, .character_id = 1, .opponent_character_id = 2, .stage_id = 3 };
    const from_main_menu = try PracticeSetup.start(.t8, &memory, &target, .main_menu);
    try testing.expectEqual(.choose_practice, std.meta.activeTag(from_main_menu.step));
    const from_replay = try PracticeSetup.start(.t8, &memory, &target, .elsewhere);
    try testing.expectEqual(.request_main_menu, std.meta.activeTag(from_replay.step));
}

test "isAtMainMenu should detect the main menu waiting for a selection" {
    var controller = game.MainMenuController{};
    var memory = game.Memory(.t8).testingInit(.{});
    try testing.expectEqual(false, PracticeSetup.isAtMainMenu(.t8, &memory));
    memory.specific.main_menu_controller = .fromPointer(&controller);
    try testing.expectEqual(true, PracticeSetup.isAtMainMenu(.t8, &memory));
    controller.is_decided = .true;
    try testing.expectEqual(false, PracticeSetup.isAtMainMenu(.t8, &memory));
}

test "isAtMainMenu should find the T7 main menu in the game mode objects" {
    var main_menu = game.MainMenu{};
    const entries = [_]game.OwnedObject{.{ .deleter = 0x10, .object = @intFromPtr(&main_menu) }};
    const game_mode = game.GameMode{ .owned_objects = .fromSlice(&entries) };
    var memory = game.Memory(.t7).testingInit(.{ .specific = .{ .game_mode = &game_mode, .main_menu_deleter = 0x20 } });
    try testing.expectEqual(false, PracticeSetup.isAtMainMenu(.t7, &memory));
    memory.specific.main_menu_deleter = 0x10;
    try testing.expectEqual(true, PracticeSetup.isAtMainMenu(.t7, &memory));
    main_menu.is_decided = .true;
    try testing.expectEqual(false, PracticeSetup.isAtMainMenu(.t7, &memory));
}

test "start should use quick select in T7 only when the stage stays the same" {
    var selection = game.PlayerSelection(.t7){ .is_human = .true, .player_id = .player_2 };
    const selections = [_]game.PlayerSelections(.t7).Child{.fromPointer(&selection)};
    const list = game.PlayerSelections(.t7).fromSlice(&selections);
    const ruleset = game.Ruleset(.t7){ .stage_id = 3 };
    const manager = game.PracticeManager{ .is_in_match = .true };
    const battle_manager = game.BattleManager{ .is_battle_ready = .true };
    const memory = game.Memory(.t7).testingInit(.{
        .player_selections = &list,
        .ruleset = &ruleset,
        .specific = .{
            .practice_manager = &manager,
            .battle_manager = &battle_manager,
            .main_menu_deleter = 0x10,
            .side_select_deleter = 0x20,
            .character_select_vtable = 0x30,
        },
    });
    const same = PracticeSetupTarget{ .side = .player_2, .character_id = 1, .opponent_character_id = 2, .stage_id = 3 };
    try testing.expectEqual(.open_pause_menu, std.meta.activeTag((try PracticeSetup.start(.t7, &memory, &same, .practice)).step));

    const other_stage = PracticeSetupTarget{ .side = .player_2, .character_id = 1, .opponent_character_id = 2, .stage_id = 4 };
    try testing.expectEqual(.request_main_menu, std.meta.activeTag((try PracticeSetup.start(.t7, &memory, &other_stage, .practice)).step));

    const other_side = PracticeSetupTarget{ .side = .player_1, .character_id = 1, .opponent_character_id = 2, .stage_id = 3 };
    try testing.expectEqual(.open_pause_menu, std.meta.activeTag((try PracticeSetup.start(.t7, &memory, &other_side, .practice)).step));

    try testing.expectEqual(.request_main_menu, std.meta.activeTag((try PracticeSetup.start(.t7, &memory, &same, .elsewhere)).step));
}

test "update should time out when a step never finishes" {
    const memory = game.Memory(.t8).testingInit(.{});
    var setup = PracticeSetup{
        .target = .{ .side = .player_1, .character_id = 1, .opponent_character_id = 2, .stage_id = 3 },
        .step = .open_pause_menu,
    };
    for (0..PracticeSetup.timeout_ticks) |_| {
        try testing.expectEqual(.in_progress, try setup.update(.t8, &memory));
    }
    try testing.expectError(error.Timeout, setup.update(.t8, &memory));
}

test "finish should release the T7 pause request when the setup ends right after requesting the pause" {
    const manager = game.PracticeManager{ .is_in_match = .true };
    const battle_manager = game.BattleManager{ .is_battle_ready = .true };
    var handler = game.ControllerDisconnectHandler{};
    const memory = game.Memory(.t7).testingInit(.{
        .specific = .{
            .practice_manager = &manager,
            .battle_manager = &battle_manager,
            .controller_disconnect_handler = &handler,
        },
    });
    var setup = PracticeSetup{
        .target = .{ .side = .player_1, .character_id = 1, .opponent_character_id = 2, .stage_id = 3 },
        .step = .open_pause_menu,
    };

    try testing.expectEqual(.in_progress, try setup.update(.t7, &memory));
    try testing.expectEqual(.true, handler.is_pause_requested);
    setup.finish(.t7, &memory);
    try testing.expectEqual(.false, handler.is_pause_requested);
}

test "T7 wait for practice should finish only after the match flag changed from false to true" {
    var manager = game.PracticeManager{ .is_in_match = .true };
    const battle_manager = game.BattleManager{ .is_battle_ready = .true };
    const memory = game.Memory(.t7).testingInit(.{
        .specific = .{ .practice_manager = &manager, .battle_manager = &battle_manager },
    });
    var setup = PracticeSetup{
        .target = .{ .side = .player_1, .character_id = 1, .opponent_character_id = 2, .stage_id = 3 },
        .step = .{ .wait_for_practice = .{ .saved_preferred_selection = null } },
    };

    try testing.expectEqual(.in_progress, try setup.update(.t7, &memory));
    manager.is_in_match = .false;
    try testing.expectEqual(.in_progress, try setup.update(.t7, &memory));
    manager.is_in_match = .true;
    try testing.expectEqual(.done, try setup.update(.t7, &memory));
}

test "T7 wait for practice should finish after the battle was reloaded while the match flag stayed set" {
    const manager = game.PracticeManager{ .is_in_match = .true };
    var battle_manager = game.BattleManager{ .is_battle_ready = .true };
    const memory = game.Memory(.t7).testingInit(.{
        .specific = .{ .practice_manager = &manager, .battle_manager = &battle_manager },
    });
    var setup = PracticeSetup{
        .target = .{ .side = .player_1, .character_id = 1, .opponent_character_id = 2, .stage_id = 3 },
        .step = .{ .wait_for_practice = .{ .saved_preferred_selection = null } },
    };

    try testing.expectEqual(.in_progress, try setup.update(.t7, &memory));
    battle_manager.is_battle_ready = .false;
    try testing.expectEqual(.in_progress, try setup.update(.t7, &memory));
    battle_manager.is_battle_ready = .true;
    try testing.expectEqual(.done, try setup.update(.t7, &memory));
}

test "T8 wait for practice should finish when the match flag is set after the practice task was missing" {
    var task = game.PracticeTask{ .is_in_match = .true };
    var memory = game.Memory(.t8).testingInit(.{});
    var setup = PracticeSetup{
        .target = .{ .side = .player_1, .character_id = 1, .opponent_character_id = 2, .stage_id = 3 },
        .step = .{ .wait_for_practice = .{ .saved_preferred_selection = null } },
    };

    try testing.expectEqual(.in_progress, try setup.update(.t8, &memory));
    memory.specific.practice_task = .fromPointer(&task);
    try testing.expectEqual(.done, try setup.update(.t8, &memory));
}

test "T7 main menu should only be decided after the selection followed the cursor" {
    var main_menu = game.MainMenu{};
    const entries = [_]game.OwnedObject{.{ .deleter = 0x10, .object = @intFromPtr(&main_menu) }};
    const game_mode = game.GameMode{ .owned_objects = .fromSlice(&entries) };
    const memory = game.Memory(.t7).testingInit(.{ .specific = .{ .game_mode = &game_mode, .main_menu_deleter = 0x10 } });
    var setup = PracticeSetup{
        .target = .{ .side = .player_1, .character_id = 1, .opponent_character_id = 2, .stage_id = 3 },
        .step = .{ .choose_practice = .{ .previous_game_mode = 0 } },
    };

    try testing.expectEqual(.in_progress, try setup.update(.t7, &memory));
    try testing.expectEqual(2, main_menu.cursor_column);
    try testing.expectEqual(4, main_menu.cursor_row);
    try testing.expectEqual(.false, main_menu.is_decided);

    main_menu.selection = .practice;
    try testing.expectEqual(.in_progress, try setup.update(.t7, &memory));
    try testing.expectEqual(.true, main_menu.is_decided);
    try testing.expectEqual(.select_side, std.meta.activeTag(setup.step));
}

test "T7 main menu step should wait while the main menu is not among the game mode objects" {
    var other = game.MainMenu{};
    const entries = [_]game.OwnedObject{.{ .deleter = 0x20, .object = @intFromPtr(&other) }};
    var game_mode = game.GameMode{ .owned_objects = .fromSlice(&entries) };
    const memory = game.Memory(.t7).testingInit(.{ .specific = .{ .game_mode = &game_mode, .main_menu_deleter = 0x10 } });
    var setup = PracticeSetup{
        .target = .{ .side = .player_1, .character_id = 1, .opponent_character_id = 2, .stage_id = 3 },
        .step = .{ .choose_practice = .{ .previous_game_mode = 0 } },
    };

    try testing.expectEqual(.in_progress, try setup.update(.t7, &memory));
    try testing.expectEqual(0, other.cursor_column);

    game_mode.owned_objects = .{ .begin = 0x20, .end = 0x10, .capacity_end = 0x20 };
    try testing.expectEqual(.in_progress, try setup.update(.t7, &memory));
    try testing.expectEqual(.choose_practice, std.meta.activeTag(setup.step));
}

test "T7 character screen should find the placeholder in the last column of a full row" {
    var screen = game.CharacterScreen{ .is_loaded = .true };
    screen.sides[0].character_id = 0xFF;
    var character_select = game.CharacterSelect{ .character_screen = .fromPointer(&screen) };
    const vtable: *usize = @ptrCast(@alignCast(&character_select));
    vtable.* = 0x30;
    const entries = [_]game.OwnedObject{.{ .deleter = 0x10, .object = @intFromPtr(&character_select) }};
    const game_mode = game.GameMode{ .owned_objects = .fromSlice(&entries) };
    var row_0: [19]u32 = @splat(0xFF);
    row_0[18] = 0;
    const row_1 = [_]u32{ 5, 6 };
    const rows = [_]sdk.memory.CppVector(u32){ .fromSlice(&row_1), .fromSlice(&row_0) };
    const grid = game.CharacterGrid{ .rows = .fromSlice(&rows) };
    const memory = game.Memory(.t7).testingInit(.{ .specific = .{
        .game_mode = &game_mode,
        .character_grid = &grid,
        .character_select_vtable = 0x30,
    } });
    var setup = PracticeSetup{
        .target = .{ .side = .player_1, .character_id = 5, .opponent_character_id = 7, .stage_id = 3 },
        .step = .select_characters,
    };

    try testing.expectEqual(.in_progress, try setup.update(.t7, &memory));
    try testing.expectEqual(18, screen.sides[0].cursor_column);
    try testing.expectEqual(1, screen.sides[0].cursor_row);
}

test "T7 character screen should decide the placeholder only after it followed the cursor" {
    var screen = game.CharacterScreen{ .is_loaded = .true };
    screen.sides[1].character_id = 0xFF;
    var character_select = game.CharacterSelect{ .character_screen = .fromPointer(&screen) };
    const vtable: *usize = @ptrCast(@alignCast(&character_select));
    vtable.* = 0x30;
    const entries = [_]game.OwnedObject{.{ .deleter = 0x10, .object = @intFromPtr(&character_select) }};
    const game_mode = game.GameMode{ .owned_objects = .fromSlice(&entries) };
    const row_0 = [_]u32{ 0xFF, 5, 0 };
    const rows = [_]sdk.memory.CppVector(u32){.fromSlice(&row_0)};
    const grid = game.CharacterGrid{ .rows = .fromSlice(&rows) };
    const memory = game.Memory(.t7).testingInit(.{ .specific = .{
        .game_mode = &game_mode,
        .character_grid = &grid,
        .character_select_vtable = 0x30,
    } });
    var setup = PracticeSetup{
        .target = .{ .side = .player_2, .character_id = 5, .opponent_character_id = 7, .stage_id = 3 },
        .step = .select_characters,
    };

    try testing.expectEqual(.in_progress, try setup.update(.t7, &memory));
    try testing.expectEqual(2, screen.sides[1].cursor_column);
    try testing.expectEqual(0, screen.sides[1].cursor_row);
    try testing.expectEqual(.false, screen.is_decided);

    screen.sides[1].character_id = 0;
    screen.sides[0].character_id = 0xFF;
    try testing.expectEqual(.in_progress, try setup.update(.t7, &memory));
    try testing.expectEqual(0, screen.sides[0].character_id);
    try testing.expectEqual(.true, screen.is_decided);
    try testing.expectEqual(.select_stage, std.meta.activeTag(setup.step));
}

test "T7 stage step should replace the placeholder characters after the character screen is gone" {
    var character_screen = game.CharacterScreen{};
    var stage_screen = game.StageScreen{ .is_random = .true };
    var character_select = game.CharacterSelect{
        .character_screen = .fromPointer(&character_screen),
        .stage_screen = .fromPointer(&stage_screen),
    };
    const vtable: *usize = @ptrCast(@alignCast(&character_select));
    vtable.* = 0x30;
    const entries = [_]game.OwnedObject{.{ .deleter = 0x10, .object = @intFromPtr(&character_select) }};
    const game_mode = game.GameMode{ .owned_objects = .fromSlice(&entries) };
    var player = game.PlayerSelection(.t7){ .is_human = .true, .player_id = .player_2, .character_id = 0 };
    var opponent = game.PlayerSelection(.t7){ .is_human = .false, .player_id = .player_1, .character_id = 0 };
    const selections = [_]game.PlayerSelections(.t7).Child{ .fromPointer(&player), .fromPointer(&opponent) };
    const list = game.PlayerSelections(.t7).fromSlice(&selections);
    var allow_all_characters = false;
    const memory = game.Memory(.t7).testingInit(.{
        .allow_all_characters = &allow_all_characters,
        .player_selections = &list,
        .specific = .{ .game_mode = &game_mode, .character_select_vtable = 0x30 },
    });
    var setup = PracticeSetup{
        .target = .{ .side = .player_2, .character_id = 5, .opponent_character_id = 7, .stage_id = 3 },
        .step = .select_stage,
    };

    try testing.expectEqual(.in_progress, try setup.update(.t7, &memory));
    try testing.expectEqual(0, player.character_id);
    try testing.expectEqual(.false, stage_screen.is_decided);

    character_select.character_screen = .fromPointer(null);
    try testing.expectEqual(.in_progress, try setup.update(.t7, &memory));
    try testing.expectEqual(5, player.character_id);
    try testing.expectEqual(.player_2, player.player_id);
    try testing.expectEqual(5, player.customization_character_id);
    try testing.expectEqual(7, opponent.character_id);
    try testing.expectEqual(.player_1, opponent.player_id);
    try testing.expectEqual(7, opponent.customization_character_id);
    try testing.expectEqual(.false, stage_screen.is_random);
    try testing.expectEqual(3, stage_screen.stage_id);
    try testing.expectEqual(.true, stage_screen.is_decided);
    try testing.expectEqual(true, allow_all_characters);

    setup.finish(.t7, &memory);
    try testing.expectEqual(false, allow_all_characters);
}

test "T7 quick select should write the characters and sides into the player selections" {
    var screen = game.QuickSelect(.t7){ .is_ready = .true };
    const battle_manager = game.BattleManager{ .quick_select = .fromPointer(&screen) };
    var player = game.PlayerSelection(.t7){ .is_human = .true, .player_id = .player_2, .character_id = 10 };
    var opponent = game.PlayerSelection(.t7){ .is_human = .false, .player_id = .player_1, .character_id = 11 };
    const selections = [_]game.PlayerSelections(.t7).Child{ .fromPointer(&opponent), .fromPointer(&player) };
    const list = game.PlayerSelections(.t7).fromSlice(&selections);
    const memory = game.Memory(.t7).testingInit(.{
        .player_selections = &list,
        .specific = .{ .battle_manager = &battle_manager },
    });
    var setup = PracticeSetup{
        .target = .{ .side = .player_1, .character_id = 5, .opponent_character_id = 7, .stage_id = 3 },
        .step = .select_player,
    };

    try testing.expectEqual(.in_progress, try setup.update(.t7, &memory));
    try testing.expectEqual(.player_1, player.player_id);
    try testing.expectEqual(5, player.character_id);
    try testing.expectEqual(5, player.customization_character_id);
    try testing.expectEqual(0, player.outfit);
    try testing.expectEqual(.player_2, opponent.player_id);
    try testing.expectEqual(7, opponent.character_id);
    try testing.expectEqual(.true, screen.is_player_decided);
    try testing.expectEqual(.true, screen.is_opponent_decided);
}

test "T8 quick select should decide the placeholders on both sides only after they followed the roster index" {
    const roster = [_]i32{ 12, 0, 21, 1 };
    var screen = game.QuickSelect(.t8){};
    screen.character_roster = .fromSlice(&roster);
    screen.sides[0].is_active = .true;
    screen.sides[0].character_id = 12;
    const vtable: *usize = @ptrCast(@alignCast(&screen));
    vtable.* = 0x40;
    const entries = [_]game.OwnedObject{.{ .deleter = 0x10, .object = @intFromPtr(&screen) }};
    const pause_menu = game.PauseMenu(.t8){ .owned_objects = .fromSlice(&entries) };
    const task = game.PracticeTask{ .pause_menu = .fromPointer(&pause_menu) };
    const memory = game.Memory(.t8).testingInit(.{
        .specific = .{ .practice_task = &task, .quick_select_vtable = 0x40 },
    });
    var setup = PracticeSetup{
        .target = .{ .side = .player_2, .character_id = 30, .opponent_character_id = 31, .stage_id = 3 },
        .step = .select_player,
    };

    try testing.expectEqual(.in_progress, try setup.update(.t8, &memory));
    try testing.expectEqual(1, screen.sides[0].roster_index);
    try testing.expectEqual(.false, screen.sides[0].is_decided);

    screen.sides[0].character_id = 0;
    try testing.expectEqual(.in_progress, try setup.update(.t8, &memory));
    try testing.expectEqual(3, screen.sides[0].stage_id);
    try testing.expectEqual(.player_2, screen.sides[0].player_id);
    try testing.expectEqual(.true, screen.sides[0].is_decided);
    try testing.expectEqual(.select_opponent, std.meta.activeTag(setup.step));

    try testing.expectEqual(.in_progress, try setup.update(.t8, &memory));
    try testing.expectEqual(.true, screen.sides[1].is_active);
    try testing.expectEqual(3, screen.sides[1].roster_index);
    try testing.expectEqual(.false, screen.sides[1].is_decided);

    screen.sides[1].character_id = 1;
    try testing.expectEqual(.in_progress, try setup.update(.t8, &memory));
    try testing.expectEqual(.true, screen.sides[1].is_decided);
    try testing.expectEqual(.replace_characters, std.meta.activeTag(setup.step));
}

test "T8 quick select should keep the previous side so the screen notices the side change" {
    const roster = [_]i32{ 12, 0, 21, 1 };
    var screen = game.QuickSelect(.t8){};
    screen.character_roster = .fromSlice(&roster);
    screen.sides[0].is_active = .true;
    screen.sides[0].roster_index = 1;
    screen.sides[0].character_id = 0;
    screen.sides[0].player_id = .player_2;
    screen.sides[0].previous_player_id = .player_2;
    const vtable: *usize = @ptrCast(@alignCast(&screen));
    vtable.* = 0x40;
    const entries = [_]game.OwnedObject{.{ .deleter = 0x10, .object = @intFromPtr(&screen) }};
    const pause_menu = game.PauseMenu(.t8){ .owned_objects = .fromSlice(&entries) };
    const task = game.PracticeTask{ .pause_menu = .fromPointer(&pause_menu) };
    const memory = game.Memory(.t8).testingInit(.{
        .specific = .{ .practice_task = &task, .quick_select_vtable = 0x40 },
    });
    var setup = PracticeSetup{
        .target = .{ .side = .player_1, .character_id = 30, .opponent_character_id = 31, .stage_id = 3 },
        .step = .select_player,
    };

    try testing.expectEqual(.in_progress, try setup.update(.t8, &memory));
    try testing.expectEqual(.player_1, screen.sides[0].player_id);
    try testing.expectEqual(.player_2, screen.sides[0].previous_player_id);
}

test "T8 quick select should use the same placeholder on both sides for a mirror match of a regular character" {
    const roster = [_]i32{ 12, 0, 21, 1 };
    var screen = game.QuickSelect(.t8){};
    screen.character_roster = .fromSlice(&roster);
    const vtable: *usize = @ptrCast(@alignCast(&screen));
    vtable.* = 0x40;
    const entries = [_]game.OwnedObject{.{ .deleter = 0x10, .object = @intFromPtr(&screen) }};
    const pause_menu = game.PauseMenu(.t8){ .owned_objects = .fromSlice(&entries) };
    const task = game.PracticeTask{ .pause_menu = .fromPointer(&pause_menu) };
    var characters = game.Catalog.Entities.empty;
    try characters.append(.{ .id = 30, .name = .fromSliceTrimmed("CHARACTER 1"), .kind = .regular });
    const memory = game.Memory(.t8).testingInit(.{
        .specific = .{ .practice_task = &task, .quick_select_vtable = 0x40 },
        .catalog = .{ .characters = characters },
    });
    var setup = PracticeSetup{
        .target = .{ .side = .player_1, .character_id = 30, .opponent_character_id = 30, .stage_id = 3 },
        .step = .select_opponent,
    };

    try testing.expectEqual(.in_progress, try setup.update(.t8, &memory));
    try testing.expectEqual(1, screen.sides[1].roster_index);
}

test "T8 quick select should use different placeholders for a mirror match of a special or unknown character" {
    const roster = [_]i32{ 12, 0, 21, 1 };
    var screen = game.QuickSelect(.t8){};
    screen.character_roster = .fromSlice(&roster);
    const vtable: *usize = @ptrCast(@alignCast(&screen));
    vtable.* = 0x40;
    const entries = [_]game.OwnedObject{.{ .deleter = 0x10, .object = @intFromPtr(&screen) }};
    const pause_menu = game.PauseMenu(.t8){ .owned_objects = .fromSlice(&entries) };
    const task = game.PracticeTask{ .pause_menu = .fromPointer(&pause_menu) };
    var characters = game.Catalog.Entities.empty;
    try characters.append(.{ .id = 30, .name = .fromSliceTrimmed("CHARACTER 1"), .kind = .special });
    const memory = game.Memory(.t8).testingInit(.{
        .specific = .{ .practice_task = &task, .quick_select_vtable = 0x40 },
        .catalog = .{ .characters = characters },
    });
    var special_setup = PracticeSetup{
        .target = .{ .side = .player_1, .character_id = 30, .opponent_character_id = 30, .stage_id = 3 },
        .step = .select_opponent,
    };
    var unknown_setup = PracticeSetup{
        .target = .{ .side = .player_1, .character_id = 31, .opponent_character_id = 31, .stage_id = 3 },
        .step = .select_opponent,
    };

    try testing.expectEqual(.in_progress, try special_setup.update(.t8, &memory));
    try testing.expectEqual(3, screen.sides[1].roster_index);

    screen.sides[1].roster_index = 0;
    try testing.expectEqual(.in_progress, try unknown_setup.update(.t8, &memory));
    try testing.expectEqual(3, screen.sides[1].roster_index);
}

test "T8 quick select should fail when the placeholder is not on the roster" {
    const roster = [_]i32{ 12, 21 };
    var screen = game.QuickSelect(.t8){};
    screen.character_roster = .fromSlice(&roster);
    screen.sides[0].is_active = .true;
    const vtable: *usize = @ptrCast(@alignCast(&screen));
    vtable.* = 0x40;
    const entries = [_]game.OwnedObject{.{ .deleter = 0x10, .object = @intFromPtr(&screen) }};
    const pause_menu = game.PauseMenu(.t8){ .owned_objects = .fromSlice(&entries) };
    const task = game.PracticeTask{ .pause_menu = .fromPointer(&pause_menu) };
    const memory = game.Memory(.t8).testingInit(.{
        .specific = .{ .practice_task = &task, .quick_select_vtable = 0x40 },
    });
    var setup = PracticeSetup{
        .target = .{ .side = .player_2, .character_id = 30, .opponent_character_id = 31, .stage_id = 3 },
        .step = .select_player,
    };

    try testing.expectError(error.NotFound, setup.update(.t8, &memory));
    try testing.expectEqual(.false, screen.sides[0].is_decided);
}

test "quick select route should request the pause only while the match runs" {
    var task = game.PracticeTask{};
    const memory = game.Memory(.t8).testingInit(.{ .specific = .{ .practice_task = &task } });
    var setup = PracticeSetup{
        .target = .{ .side = .player_1, .character_id = 1, .opponent_character_id = 2, .stage_id = 3 },
        .step = .open_pause_menu,
    };

    try testing.expectEqual(.in_progress, try setup.update(.t8, &memory));
    try testing.expectEqual(.false, task.is_pause_requested);

    task.is_in_match = .true;
    try testing.expectEqual(.in_progress, try setup.update(.t8, &memory));
    try testing.expectEqual(.true, task.is_pause_requested);
    try testing.expectEqual(.open_quick_select, std.meta.activeTag(setup.step));
}

test "T8 quick select route should click the pause menu page with the quick select action" {
    var pages: game.PauseMenuPages = @splat(.{});
    pages[0].action = @fromBackingInt(5);
    pages[1].action = @fromBackingInt(0x30);
    pages[2].action = .quick_select;
    var pause_menu = game.PauseMenu(.t8){};
    const task = game.PracticeTask{ .pause_menu = .fromPointer(&pause_menu) };
    const memory = game.Memory(.t8).testingInit(.{
        .specific = .{ .practice_task = &task, .pause_menu_pages = &pages },
    });
    var setup = PracticeSetup{
        .target = .{ .side = .player_1, .character_id = 1, .opponent_character_id = 2, .stage_id = 3 },
        .step = .open_quick_select,
    };

    try testing.expectEqual(.in_progress, try setup.update(.t8, &memory));
    try testing.expectEqual(2, pause_menu.page_to_hover);
    try testing.expectEqual(2, pause_menu.page_to_click);
}

test "T8 quick select route should fall back to the main menu route when the pause menu has no quick select page" {
    var pages: game.PauseMenuPages = @splat(.{});
    pages[0].action = @fromBackingInt(5);
    pages[2].action = .quick_select;
    var pause_menu = game.PauseMenu(.t8){};
    const task = game.PracticeTask{ .pause_menu = .fromPointer(&pause_menu) };
    const memory = game.Memory(.t8).testingInit(.{
        .specific = .{ .practice_task = &task, .pause_menu_pages = &pages },
    });
    var setup = PracticeSetup{
        .target = .{ .side = .player_1, .character_id = 1, .opponent_character_id = 2, .stage_id = 3 },
        .step = .open_quick_select,
    };

    try testing.expectEqual(.in_progress, try setup.update(.t8, &memory));
    try testing.expectEqual(-1, pause_menu.page_to_click);
    try testing.expectEqual(.request_main_menu, std.meta.activeTag(setup.step));
}

test "T8 quick select should replace the placeholders on the tick the screen is done" {
    var screen = game.QuickSelect(.t8){};
    const vtable: *usize = @ptrCast(@alignCast(&screen));
    vtable.* = 0x40;
    const entries = [_]game.OwnedObject{.{ .deleter = 0x10, .object = @intFromPtr(&screen) }};
    const pause_menu = game.PauseMenu(.t8){ .owned_objects = .fromSlice(&entries) };
    const task = game.PracticeTask{ .pause_menu = .fromPointer(&pause_menu) };
    var player = game.PlayerSelection(.t8){ .is_human = .true, .character_id = 0 };
    var opponent = game.PlayerSelection(.t8){ .is_human = .false, .character_id = 0 };
    const selections = [_]game.PlayerSelections(.t8).Child{ .fromPointer(&player), .fromPointer(&opponent) };
    const list = game.PlayerSelections(.t8).fromSlice(&selections);
    var allow_all_characters = false;
    const memory = game.Memory(.t8).testingInit(.{
        .allow_all_characters = &allow_all_characters,
        .player_selections = &list,
        .specific = .{ .practice_task = &task, .quick_select_vtable = 0x40 },
    });
    var setup = PracticeSetup{
        .target = .{ .side = .player_2, .character_id = 30, .opponent_character_id = 31, .stage_id = 3 },
        .step = .replace_characters,
    };

    try testing.expectEqual(.in_progress, try setup.update(.t8, &memory));
    try testing.expectEqual(0, player.character_id);
    try testing.expectEqual(false, allow_all_characters);
    try testing.expectEqual(.replace_characters, std.meta.activeTag(setup.step));

    screen.is_done = .true;
    try testing.expectEqual(.in_progress, try setup.update(.t8, &memory));
    try testing.expectEqual(30, player.character_id);
    try testing.expectEqual(31, opponent.character_id);
    try testing.expectEqual(true, allow_all_characters);
    try testing.expectEqual(.wait_for_practice, std.meta.activeTag(setup.step));

    setup.finish(.t8, &memory);
    try testing.expectEqual(false, allow_all_characters);
}

test "T8 quick select should fail when the screen closed before the placeholders were replaced" {
    const pause_menu = game.PauseMenu(.t8){ .owned_objects = .empty };
    const task = game.PracticeTask{ .pause_menu = .fromPointer(&pause_menu) };
    const memory = game.Memory(.t8).testingInit(.{
        .specific = .{ .practice_task = &task, .quick_select_vtable = 0x40 },
    });
    var setup = PracticeSetup{
        .target = .{ .side = .player_2, .character_id = 30, .opponent_character_id = 31, .stage_id = 3 },
        .step = .replace_characters,
    };
    try testing.expectError(error.MissedWindow, setup.update(.t8, &memory));
}

test "T8 setup should write the real characters into the practice battle settings while waiting" {
    var settings = game.BattleSettings{};
    settings.players[0].character_id = 6;
    settings.players[1].character_id = 7;
    var context = game.ModeContext{ .battle_settings = .fromPointer(&settings) };
    var head = game.Modes.Node{ .next = 0, .previous = 0, .value = .{ .mode_id = @fromBackingInt(0), .context = .fromPointer(null) } };
    var other = game.Modes.Node{ .next = 0, .previous = 0, .value = .{ .mode_id = @fromBackingInt(1), .context = .fromPointer(null) } };
    var practice = game.Modes.Node{
        .next = 0,
        .previous = 0,
        .value = .{ .mode_id = .practice, .context = .fromPointer(&context) },
    };
    head.next = @intFromPtr(&other);
    other.next = @intFromPtr(&practice);
    practice.next = @intFromPtr(&head);
    const manager = game.ModeManager{ .modes = .{ .head = @intFromPtr(&head), .len = 2 } };
    const memory = game.Memory(.t8).testingInit(.{ .specific = .{ .mode_manager = &manager } });
    var setup = PracticeSetup{
        .target = .{ .side = .player_2, .character_id = 40, .opponent_character_id = 41, .stage_id = 3 },
        .step = .{ .wait_for_practice = .{ .saved_preferred_selection = std.mem.zeroes(game.PreferredSelection) } },
    };

    try testing.expectEqual(.in_progress, try setup.update(.t8, &memory));
    try testing.expectEqual(41, settings.players[0].character_id);
    try testing.expectEqual(40, settings.players[1].character_id);

    settings.players[1].character_id = 7;
    try testing.expectEqual(.in_progress, try setup.update(.t8, &memory));
    try testing.expectEqual(40, settings.players[1].character_id);
}

test "T8 main menu route should allow all characters from choosing practice until finish" {
    var controller = game.MainMenuController{};
    var preferred = std.mem.zeroes(game.PreferredSelection);
    var allow_all_characters = false;
    const memory = game.Memory(.t8).testingInit(.{
        .allow_all_characters = &allow_all_characters,
        .specific = .{ .main_menu_controller = &controller, .preferred_selection = &preferred },
    });
    var setup = PracticeSetup{
        .target = .{ .side = .player_2, .character_id = 40, .opponent_character_id = 41, .stage_id = 3 },
        .step = .{ .choose_practice = .{ .previous_game_mode = 0 } },
    };

    try testing.expectEqual(.in_progress, try setup.update(.t8, &memory));
    try testing.expectEqual(true, allow_all_characters);

    setup.finish(.t8, &memory);
    try testing.expectEqual(false, allow_all_characters);
}

test "T8 main menu route should use the same placeholder on both sides for a mirror match of a regular character" {
    var controller = game.MainMenuController{};
    var preferred = std.mem.zeroes(game.PreferredSelection);
    var characters = game.Catalog.Entities.empty;
    try characters.append(.{ .id = 40, .name = .fromSliceTrimmed("CHARACTER 1"), .kind = .regular });
    const memory = game.Memory(.t8).testingInit(.{
        .specific = .{ .main_menu_controller = &controller, .preferred_selection = &preferred },
        .catalog = .{ .characters = characters },
    });
    var setup = PracticeSetup{
        .target = .{ .side = .player_1, .character_id = 40, .opponent_character_id = 40, .stage_id = 3 },
        .step = .{ .choose_practice = .{ .previous_game_mode = 0 } },
    };

    try testing.expectEqual(.in_progress, try setup.update(.t8, &memory));
    try testing.expectEqual(0, preferred.player_character);
    try testing.expectEqual(0, preferred.opponent_character);
}

test "T8 main menu route should use different placeholders for a mirror match of a special character" {
    var controller = game.MainMenuController{};
    var preferred = std.mem.zeroes(game.PreferredSelection);
    var characters = game.Catalog.Entities.empty;
    try characters.append(.{ .id = 40, .name = .fromSliceTrimmed("CHARACTER 1"), .kind = .special });
    const memory = game.Memory(.t8).testingInit(.{
        .specific = .{ .main_menu_controller = &controller, .preferred_selection = &preferred },
        .catalog = .{ .characters = characters },
    });
    var setup = PracticeSetup{
        .target = .{ .side = .player_1, .character_id = 40, .opponent_character_id = 40, .stage_id = 3 },
        .step = .{ .choose_practice = .{ .previous_game_mode = 0 } },
    };

    try testing.expectEqual(.in_progress, try setup.update(.t8, &memory));
    try testing.expectEqual(0, preferred.player_character);
    try testing.expectEqual(1, preferred.opponent_character);
}

test "T8 setup should restore the preferred selection after entering practice from the main menu" {
    var controller = game.MainMenuController{};
    var preferred = game.PreferredSelection{
        .is_enabled = .false,
        .use_values = .false,
        .player_character = 11,
        .player_costume = 1,
        .player_preset = 2,
        .opponent_character = 12,
        .opponent_costume = 3,
        .opponent_preset = 4,
        .stage = 13,
        .player_side = .player_2,
        .is_side_random = .true,
    };
    var session_manager = game.SessionManager{};
    var task = game.PracticeTask{};
    var memory = game.Memory(.t8).testingInit(.{
        .specific = .{ .session_manager = &session_manager, .preferred_selection = &preferred },
    });
    const target = PracticeSetupTarget{ .side = .player_2, .character_id = 1, .opponent_character_id = 2, .stage_id = 3 };
    var setup = try PracticeSetup.start(.t8, &memory, &target, .elsewhere);

    try testing.expectEqual(.in_progress, try setup.update(.t8, &memory));
    try testing.expectEqual(.main_menu, session_manager.return_request);

    task.is_in_match = .true;
    memory.specific.practice_task = .fromPointer(&task);
    memory.specific.main_menu_controller = .fromPointer(&controller);
    try testing.expectEqual(.in_progress, try setup.update(.t8, &memory));
    try testing.expectEqual(.true, controller.is_decided);
    try testing.expectEqual(.practice, controller.selection);
    try testing.expectEqual(game.PreferredSelection{
        .is_enabled = .true,
        .use_values = .true,
        .player_character = 0,
        .player_costume = 0,
        .player_preset = 0xFF,
        .opponent_character = 1,
        .opponent_costume = 0,
        .opponent_preset = 0xFF,
        .stage = 3,
        .player_side = .player_2,
        .is_side_random = .false,
    }, preferred);

    task.is_in_match = .false;
    try testing.expectEqual(.in_progress, try setup.update(.t8, &memory));
    task.is_in_match = .true;
    try testing.expectEqual(.done, try setup.update(.t8, &memory));
    setup.finish(.t8, &memory);
    try testing.expectEqual(game.PreferredSelection{
        .is_enabled = .false,
        .use_values = .false,
        .player_character = 11,
        .player_costume = 1,
        .player_preset = 2,
        .opponent_character = 12,
        .opponent_costume = 3,
        .opponent_preset = 4,
        .stage = 13,
        .player_side = .player_2,
        .is_side_random = .true,
    }, preferred);
}
