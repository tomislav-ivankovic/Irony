const std = @import("std");
const builtin = @import("builtin");
const build_info = @import("build_info");
const sdk = @import("../../sdk/root.zig");
const game = @import("../game/root.zig");
const model = @import("../model/root.zig");
const core = @import("root.zig");

pub const PracticeSetupRequest = struct {
    side: model.PlayerId,
    character_id: u32,
    opponent_character_id: u32,
    stage_id: u32,
};

pub const PracticeSetup = struct {
    pending: ?Pending = null,
    is_cancel_requested: bool = false,
    running: ?Running = null,
    is_allowed: bool = false,
    recent_operations: core.RecentOperations(max_recent_operations) = .{},

    const Self = @This();
    const Pending = struct {
        request: PracticeSetupRequest,
        operation_id: core.OperationId,
    };
    const Running = struct {
        setup: game.PracticeSetup,
        operation_id: core.OperationId,
    };

    pub const max_recent_operations = 8;

    pub fn abort(self: *Self, game_memory_maybe: ?*const game.Memory(build_info.game)) void {
        self.cancelPending(error.Canceled, "The practice setup was aborted.");
        self.is_cancel_requested = false;
        const running = if (self.running) |*r| r else return;
        if (game_memory_maybe) |game_memory| {
            running.setup.finish(build_info.game, game_memory);
        }
        self.endRunning(error.Canceled, "The practice setup was aborted.");
        std.log.info("Practice setup aborted.", .{});
    }

    pub fn request(self: *Self, new_request: PracticeSetupRequest) core.OperationId {
        self.cancelPending(error.Replaced, "The request was replaced by a newer request.");
        const operation_id = self.recent_operations.start();
        self.pending = .{ .request = new_request, .operation_id = operation_id };
        return operation_id;
    }

    pub fn cancel(self: *Self) void {
        self.cancelPending(error.Canceled, "The practice setup was canceled.");
        self.is_cancel_requested = true;
    }

    pub fn isBusy(self: *const Self) bool {
        return self.pending != null or self.running != null;
    }

    pub fn getPendingRequest(self: *const Self) ?PracticeSetupRequest {
        const pending = self.pending orelse return null;
        return pending.request;
    }

    pub fn getOperationStatus(self: *const Self, id: core.OperationId) core.OperationStatus {
        return self.recent_operations.getStatus(id);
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
                running.setup.finish(build_info.game, game_memory);
                self.endRunning(error.Canceled, "The practice setup was canceled.");
                std.log.info("Practice setup cancelled.", .{});
            }
        }
        if (self.pending) |pending| {
            self.pending = null;
            self.start(game_memory, location, &pending.request, pending.operation_id) catch |err| {
                self.recent_operations.finish(pending.operation_id, .{ .failed = .{
                    .err = err,
                    .error_context = sdk.misc.error_context.save(),
                } });
            };
        }
        const running = if (self.running) |*r| r else return;
        const status = running.setup.update(build_info.game, game_memory) catch |err| {
            running.setup.finish(build_info.game, game_memory);
            sdk.misc.error_context.append("Failed to set up practice.", .{});
            if (!builtin.is_test) {
                sdk.misc.error_context.logError(err);
            }
            self.recent_operations.finish(running.operation_id, .{ .failed = .{
                .err = err,
                .error_context = sdk.misc.error_context.save(),
            } });
            self.running = null;
            return;
        };
        switch (status) {
            .in_progress => {},
            .done => {
                running.setup.finish(build_info.game, game_memory);
                self.recent_operations.finish(running.operation_id, .succeeded);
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
        operation_id: core.OperationId,
    ) !void {
        if (self.running != null) {
            sdk.misc.error_context.new("Practice setup is already in progress.", .{});
            if (!builtin.is_test) {
                sdk.misc.error_context.logWarning(error.Busy);
            }
            return error.Busy;
        }
        const location = location_maybe orelse {
            sdk.misc.error_context.new("Practice setup is not allowed in online modes.", .{});
            if (!builtin.is_test) {
                sdk.misc.error_context.logWarning(error.NotAllowed);
            }
            return error.NotAllowed;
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
        const setup = game.PracticeSetup.start(build_info.game, game_memory, &target, location) catch |err| {
            sdk.misc.error_context.append("Failed to start the practice setup.", .{});
            if (!builtin.is_test) {
                sdk.misc.error_context.logError(err);
            }
            return err;
        };
        self.running = .{ .setup = setup, .operation_id = operation_id };
    }

    fn cancelPending(self: *Self, err: anyerror, comptime message: []const u8) void {
        const pending = self.pending orelse return;
        self.pending = null;
        self.finishWithMessage(pending.operation_id, err, message);
    }

    fn endRunning(self: *Self, err: anyerror, comptime message: []const u8) void {
        const running = self.running orelse return;
        self.running = null;
        self.finishWithMessage(running.operation_id, err, message);
    }

    fn finishWithMessage(self: *Self, operation_id: core.OperationId, err: anyerror, comptime message: []const u8) void {
        var error_context = @TypeOf(sdk.misc.error_context){};
        error_context.new(message, .{});
        self.recent_operations.finish(operation_id, .{ .failed = .{ .err = err, .error_context = error_context } });
    }

    fn findLocation(
        game_memory: *const game.Memory(build_info.game),
        source_maybe: ?model.Source,
    ) ?game.PracticeSetupLocation {
        if (game.PracticeSetup.isAtMainMenu(build_info.game, game_memory)) {
            return .main_menu;
        }
        if (game.isOnline(build_info.game, game_memory) != false) {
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

    _ = setup.request(request);
    try testing.expect(setup.isBusy());
    setup.afterEngineTick(&memory, .practice);
    try testing.expectEqual(false, setup.is_allowed);
    try testing.expectEqual(null, setup.running);
    try testing.expect(!setup.isBusy());

    game_type = .offline;
    _ = setup.request(request);
    setup.afterEngineTick(&memory, .live_game);
    try testing.expectEqual(true, setup.is_allowed);
    const running = setup.running orelse return error.TestUnexpectedResult;
    try testing.expectEqual(.request_main_menu, std.meta.activeTag(running.setup.step));
    try testing.expectEqual(.player_2, running.setup.target.side);
    try testing.expectEqual(1, running.setup.target.character_id);
    try testing.expectEqual(2, running.setup.target.opponent_character_id);
    try testing.expectEqual(3, running.setup.target.stage_id);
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
    _ = setup.request(.{ .side = .player_1, .character_id = 1, .opponent_character_id = 2, .stage_id = 3 });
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
    _ = setup.request(.{ .side = .player_1, .character_id = 1, .opponent_character_id = 2, .stage_id = 3 });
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

    _ = setup.request(.{ .side = .player_1, .character_id = 1, .opponent_character_id = 2, .stage_id = 3 });
    setup.afterEngineTick(&memory, null);
    const running = setup.running orelse return error.TestUnexpectedResult;
    try testing.expectEqual(.choose_practice, std.meta.activeTag(running.setup.step));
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

    _ = setup.request(.{ .side = .player_1, .character_id = 1, .opponent_character_id = 2, .stage_id = 3 });
    setup.afterEngineTick(&memory, null);
    const running = setup.running orelse return error.TestUnexpectedResult;
    try testing.expectEqual(.request_main_menu, std.meta.activeTag(running.setup.step));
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
    _ = setup.request(.{ .side = .player_1, .character_id = 1, .opponent_character_id = 2, .stage_id = 3 });
    setup.afterEngineTick(&memory, .practice);
    try testing.expect(setup.running != null);

    setup.abort(&memory);
    try testing.expectEqual(null, setup.running);
    try testing.expect(!setup.isBusy());
    try testing.expectEqual(false, allow_all_characters);
}

test "getOperationStatus should return why a request did not start" {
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
    defer sdk.misc.error_context.clear();
    const request = PracticeSetupRequest{ .side = .player_1, .character_id = 1, .opponent_character_id = 2, .stage_id = 3 };

    const not_allowed_id = setup.request(request);
    try testing.expectEqual(.in_progress, setup.getOperationStatus(not_allowed_id));
    setup.afterEngineTick(&memory, .practice);
    const not_allowed_failure = switch (setup.getOperationStatus(not_allowed_id)) {
        .failed => |failure| failure,
        else => return error.TestUnexpectedResult,
    };
    try testing.expectEqual(error.NotAllowed, not_allowed_failure.err);
    const not_allowed_message = try testing.allocator.print("{f}", .{not_allowed_failure.error_context});
    defer testing.allocator.free(not_allowed_message);
    try testing.expectEqualStrings("1) Practice setup is not allowed in online modes.\n", not_allowed_message);

    game_type = .offline;
    const running_id = setup.request(request);
    setup.afterEngineTick(&memory, .practice);
    try testing.expectEqual(.in_progress, setup.getOperationStatus(running_id));
    const busy_id = setup.request(request);
    setup.afterEngineTick(&memory, .practice);
    const busy_failure = switch (setup.getOperationStatus(busy_id)) {
        .failed => |failure| failure,
        else => return error.TestUnexpectedResult,
    };
    try testing.expectEqual(error.Busy, busy_failure.err);
    const busy_message = try testing.allocator.print("{f}", .{busy_failure.error_context});
    defer testing.allocator.free(busy_message);
    try testing.expectEqualStrings("1) Practice setup is already in progress.\n", busy_message);
    try testing.expectEqual(.in_progress, setup.getOperationStatus(running_id));
}

test "getOperationStatus should return replaced, canceled and aborted for requests and setups that were stopped" {
    var game_type = game.GameType(build_info.game).offline;
    const memory = game.Memory(build_info.game).testingInit(.{
        .game_type = &game_type,
        .specific = switch (build_info.game) {
            .t7 => .{ .main_menu_deleter = 1, .side_select_deleter = 2, .character_select_vtable = 3 },
            .t8 => .{ .quick_select_vtable = 1 },
        },
    });
    var setup = PracticeSetup{};
    const request = PracticeSetupRequest{ .side = .player_1, .character_id = 1, .opponent_character_id = 2, .stage_id = 3 };

    const replaced_id = setup.request(request);
    const canceled_pending_id = setup.request(request);
    const replaced_failure = switch (setup.getOperationStatus(replaced_id)) {
        .failed => |failure| failure,
        else => return error.TestUnexpectedResult,
    };
    try testing.expectEqual(error.Replaced, replaced_failure.err);
    const replaced_message = try testing.allocator.print("{f}", .{replaced_failure.error_context});
    defer testing.allocator.free(replaced_message);
    try testing.expectEqualStrings("1) The request was replaced by a newer request.\n", replaced_message);
    setup.cancel();
    const canceled_pending_failure = switch (setup.getOperationStatus(canceled_pending_id)) {
        .failed => |failure| failure,
        else => return error.TestUnexpectedResult,
    };
    try testing.expectEqual(error.Canceled, canceled_pending_failure.err);
    const canceled_pending_message = try testing.allocator.print("{f}", .{canceled_pending_failure.error_context});
    defer testing.allocator.free(canceled_pending_message);
    try testing.expectEqualStrings("1) The practice setup was canceled.\n", canceled_pending_message);

    const canceled_running_id = setup.request(request);
    setup.afterEngineTick(&memory, .practice);
    setup.cancel();
    setup.afterEngineTick(&memory, .practice);
    const canceled_running_failure = switch (setup.getOperationStatus(canceled_running_id)) {
        .failed => |failure| failure,
        else => return error.TestUnexpectedResult,
    };
    try testing.expectEqual(error.Canceled, canceled_running_failure.err);
    const canceled_running_message = try testing.allocator.print("{f}", .{canceled_running_failure.error_context});
    defer testing.allocator.free(canceled_running_message);
    try testing.expectEqualStrings("1) The practice setup was canceled.\n", canceled_running_message);

    const aborted_id = setup.request(request);
    setup.afterEngineTick(&memory, .practice);
    setup.abort(&memory);
    const aborted_failure = switch (setup.getOperationStatus(aborted_id)) {
        .failed => |failure| failure,
        else => return error.TestUnexpectedResult,
    };
    try testing.expectEqual(error.Canceled, aborted_failure.err);
    const aborted_message = try testing.allocator.print("{f}", .{aborted_failure.error_context});
    defer testing.allocator.free(aborted_message);
    try testing.expectEqualStrings("1) The practice setup was aborted.\n", aborted_message);
}
