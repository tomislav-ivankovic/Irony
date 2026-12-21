const std = @import("std");
const builtin = @import("builtin");
const build_info = @import("build_info");
const sdk = @import("../../sdk/root.zig");
const game = @import("../game/root.zig");
const model = @import("../model/root.zig");

pub const PracticeSetupRequest = struct {
    side: model.PlayerId,
    character_id: u32,
    opponent_character_id: u32,
    stage_id: u32,
};

pub const PracticeSetup = struct {
    pending_request: ?PracticeSetupRequest = null,
    is_cancel_requested: bool = false,
    running: ?game.PracticeSetup = null,
    is_allowed: bool = false,

    const Self = @This();

    pub fn abort(self: *Self, game_memory_maybe: ?*const game.Memory(build_info.game)) void {
        self.pending_request = null;
        self.is_cancel_requested = false;
        const running = if (self.running) |*r| r else return;
        if (game_memory_maybe) |game_memory| {
            running.finish(build_info.game, game_memory);
        }
        self.running = null;
        std.log.info("Practice setup aborted.", .{});
    }

    pub fn request(self: *Self, new_request: PracticeSetupRequest) void {
        self.pending_request = new_request;
    }

    pub fn cancel(self: *Self) void {
        self.pending_request = null;
        self.is_cancel_requested = true;
    }

    pub fn isBusy(self: *const Self) bool {
        return self.pending_request != null or self.running != null;
    }

    pub fn update(
        self: *Self,
        game_memory_maybe: ?*const game.Memory(build_info.game),
        source: ?model.Source,
    ) void {
        const game_memory = game_memory_maybe orelse {
            self.is_allowed = false;
            return;
        };
        self.is_allowed = findLocation(game_memory, source) != null;
    }

    pub fn afterEngineTick(
        self: *Self,
        game_memory: *const game.Memory(build_info.game),
        source: ?model.Source,
    ) void {
        const location = findLocation(game_memory, source);
        self.is_allowed = location != null;
        if (self.is_cancel_requested) {
            self.is_cancel_requested = false;
            if (self.running) |*running| {
                running.finish(build_info.game, game_memory);
                self.running = null;
                std.log.info("Practice setup cancelled.", .{});
            }
        }
        if (self.pending_request) |pending_request| {
            self.pending_request = null;
            self.start(game_memory, location, &pending_request);
        }
        const running = if (self.running) |*r| r else return;
        const status = running.update(build_info.game, game_memory) catch |err| {
            running.finish(build_info.game, game_memory);
            self.running = null;
            if (!builtin.is_test) {
                sdk.misc.error_context.append("Failed to set up practice.", .{});
                sdk.misc.error_context.logError(err);
            }
            return;
        };
        switch (status) {
            .in_progress => {},
            .done => {
                running.finish(build_info.game, game_memory);
                self.running = null;
                std.log.info("Practice setup finished.", .{});
            },
        }
    }

    fn start(
        self: *Self,
        game_memory: *const game.Memory(build_info.game),
        location_maybe: ?game.PracticeSetupLocation,
        new_request: *const PracticeSetupRequest,
    ) void {
        if (self.running != null) {
            if (!builtin.is_test) {
                sdk.misc.error_context.new("Practice setup is already in progress.", .{});
                sdk.misc.error_context.logWarning(error.Busy);
            }
            return;
        }
        const location = location_maybe orelse {
            if (!builtin.is_test) {
                sdk.misc.error_context.new(
                    "Practice setup is not allowed in online modes.",
                    .{},
                );
                sdk.misc.error_context.logWarning(error.NotAllowed);
            }
            return;
        };
        const target = game.PracticeSetupTarget{
            .side = switch (new_request.side) {
                .player_1 => .player_1,
                .player_2 => .player_2,
            },
            .character_id = new_request.character_id,
            .opponent_character_id = new_request.opponent_character_id,
            .stage_id = new_request.stage_id,
        };
        self.running = game.PracticeSetup.start(build_info.game, game_memory, &target, location) catch |err| {
            if (!builtin.is_test) {
                sdk.misc.error_context.append("Failed to start the practice setup.", .{});
                sdk.misc.error_context.logError(err);
            }
            return;
        };
    }

    fn findLocation(
        game_memory: *const game.Memory(build_info.game),
        source_maybe: ?model.Source,
    ) ?game.PracticeSetupLocation {
        if (game.PracticeSetup.isAtMainMenu(build_info.game, game_memory)) {
            return .main_menu;
        }
        if (game.PracticeSetup.isOnline(build_info.game, game_memory)) {
            return null;
        }
        const source = source_maybe orelse return .elsewhere;
        return switch (source) {
            .practice => .practice,
            .live_game, .replay_loading, .replay_playback => .elsewhere,
        };
    }
};

const testing = std.testing;

test "should start the setup only when not in an online mode" {
    var game_type: game.GameType(build_info.game) = switch (build_info.game) {
        .t7 => @fromBackingInt(0),
        .t8 => @fromBackingInt(2),
    };
    const memory = game.Memory(build_info.game).testingInit(.{
        .game_type = &game_type,
        .specific = switch (build_info.game) {
            .t7 => .{ .main_menu_deleter = 1, .side_select_deleter = 2, .character_select_vtable = 3 },
            .t8 => .{ .quick_select_vtable = 1 },
        },
    });
    var setup = PracticeSetup{};
    const request = PracticeSetupRequest{
        .side = .player_2,
        .character_id = 1,
        .opponent_character_id = 2,
        .stage_id = 3,
    };

    setup.request(request);
    try testing.expect(setup.isBusy());
    setup.afterEngineTick(&memory, .practice);
    try testing.expectEqual(false, setup.is_allowed);
    try testing.expectEqual(null, setup.running);
    try testing.expect(!setup.isBusy());

    game_type = .offline;
    setup.request(request);
    setup.afterEngineTick(&memory, .live_game);
    try testing.expectEqual(true, setup.is_allowed);
    const running = setup.running orelse return error.TestUnexpectedResult;
    try testing.expectEqual(.request_main_menu, std.meta.activeTag(running.step));
    try testing.expectEqual(game.PlayerId.player_2, running.target.side);
    try testing.expectEqual(1, running.target.character_id);
    try testing.expectEqual(2, running.target.opponent_character_id);
    try testing.expectEqual(3, running.target.stage_id);
    try testing.expect(setup.isBusy());
}

test "should keep running when not allowed anymore after starting" {
    var game_type = game.GameType(build_info.game).offline;
    const memory = game.Memory(build_info.game).testingInit(.{
        .game_type = &game_type,
        .specific = switch (build_info.game) {
            .t7 => .{ .main_menu_deleter = 1, .side_select_deleter = 2, .character_select_vtable = 3 },
            .t8 => .{ .quick_select_vtable = 1 },
        },
    });
    var setup = PracticeSetup{};
    setup.request(.{ .side = .player_1, .character_id = 1, .opponent_character_id = 2, .stage_id = 3 });
    setup.afterEngineTick(&memory, .replay_playback);
    try testing.expect(setup.running != null);

    game_type = switch (build_info.game) {
        .t7 => @fromBackingInt(0),
        .t8 => @fromBackingInt(2),
    };
    setup.afterEngineTick(&memory, .replay_playback);
    try testing.expectEqual(false, setup.is_allowed);
    try testing.expect(setup.running != null);
}

test "cancel should stop the running setup" {
    var game_type = game.GameType(build_info.game).offline;
    const memory = game.Memory(build_info.game).testingInit(.{
        .game_type = &game_type,
        .specific = switch (build_info.game) {
            .t7 => .{ .main_menu_deleter = 1, .side_select_deleter = 2, .character_select_vtable = 3 },
            .t8 => .{ .quick_select_vtable = 1 },
        },
    });
    var setup = PracticeSetup{};
    setup.request(.{ .side = .player_1, .character_id = 1, .opponent_character_id = 2, .stage_id = 3 });
    setup.afterEngineTick(&memory, .practice);
    try testing.expect(setup.running != null);

    setup.cancel();
    setup.afterEngineTick(&memory, .practice);
    try testing.expectEqual(null, setup.running);
    try testing.expect(!setup.isBusy());
}

test "update should only update is allowed" {
    var game_type = game.GameType(build_info.game).offline;
    const memory = game.Memory(build_info.game).testingInit(.{ .game_type = &game_type });
    var setup = PracticeSetup{};
    setup.update(&memory, .practice);
    try testing.expectEqual(true, setup.is_allowed);
    game_type = switch (build_info.game) {
        .t7 => @fromBackingInt(0),
        .t8 => @fromBackingInt(2),
    };
    setup.update(&memory, .practice);
    try testing.expectEqual(false, setup.is_allowed);
    setup.update(null, .practice);
    try testing.expectEqual(false, setup.is_allowed);
}

test "should not be allowed when the online mode is unknown" {
    const memory = game.Memory(build_info.game).testingInit(.{});
    var setup = PracticeSetup{};
    setup.update(&memory, .practice);
    try testing.expectEqual(false, setup.is_allowed);
}

test "should be allowed at the main menu also with an online mode" {
    const main_menu = switch (build_info.game) {
        .t7 => struct {
            var value = game.MainMenu{};
        },
        .t8 => struct {
            var value = game.MainMenuController{};
        },
    };
    const entries = [_]game.OwnedObject{.{ .deleter = 1, .object = @intFromPtr(&main_menu.value) }};
    const game_mode = game.GameMode{ .owned_objects = .fromSlice(&entries) };
    var game_type: game.GameType(build_info.game) = switch (build_info.game) {
        .t7 => @fromBackingInt(0),
        .t8 => @fromBackingInt(2),
    };
    const memory = game.Memory(build_info.game).testingInit(.{
        .game_type = &game_type,
        .specific = switch (build_info.game) {
            .t7 => .{ .game_mode = &game_mode, .main_menu_deleter = 1, .side_select_deleter = 2, .character_select_vtable = 3 },
            .t8 => .{ .main_menu_controller = &main_menu.value },
        },
    });
    var setup = PracticeSetup{};
    setup.update(&memory, null);
    try testing.expectEqual(true, setup.is_allowed);

    setup.request(.{ .side = .player_1, .character_id = 1, .opponent_character_id = 2, .stage_id = 3 });
    setup.afterEngineTick(&memory, null);
    const running = setup.running orelse return error.TestUnexpectedResult;
    try testing.expectEqual(.choose_practice, std.meta.activeTag(running.step));
}

test "should request the main menu when outside of a match and the main menu" {
    var game_type = game.GameType(build_info.game).offline;
    const memory = game.Memory(build_info.game).testingInit(.{
        .game_type = &game_type,
        .specific = switch (build_info.game) {
            .t7 => .{ .main_menu_deleter = 1, .side_select_deleter = 2, .character_select_vtable = 3 },
            .t8 => .{ .quick_select_vtable = 1 },
        },
    });
    var setup = PracticeSetup{};
    setup.update(&memory, null);
    try testing.expectEqual(true, setup.is_allowed);

    setup.request(.{ .side = .player_1, .character_id = 1, .opponent_character_id = 2, .stage_id = 3 });
    setup.afterEngineTick(&memory, null);
    const running = setup.running orelse return error.TestUnexpectedResult;
    try testing.expectEqual(.request_main_menu, std.meta.activeTag(running.step));
}

test "abort should finish the running setup" {
    var allow_all_characters = true;
    var game_type = game.GameType(build_info.game).offline;
    const memory = game.Memory(build_info.game).testingInit(.{
        .allow_all_characters = &allow_all_characters,
        .game_type = &game_type,
        .specific = switch (build_info.game) {
            .t7 => .{ .main_menu_deleter = 1, .side_select_deleter = 2, .character_select_vtable = 3 },
            .t8 => .{ .quick_select_vtable = 1 },
        },
    });
    var setup = PracticeSetup{};
    setup.request(.{ .side = .player_1, .character_id = 1, .opponent_character_id = 2, .stage_id = 3 });
    setup.afterEngineTick(&memory, .practice);
    try testing.expect(setup.running != null);

    setup.abort(&memory);
    try testing.expectEqual(null, setup.running);
    try testing.expect(!setup.isBusy());
    try testing.expectEqual(false, allow_all_characters);
}
