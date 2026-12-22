const std = @import("std");
const build_info = @import("build_info");
const game = @import("root.zig");

pub fn isOnline(comptime game_id: build_info.Game, game_memory: *const game.Memory(game_id)) ?bool {
    const game_type = game_memory.game_type.toConstPointer() orelse return null;
    return game_type.* != .offline;
}

const testing = std.testing;

test "isOnline should detect the online modes and return null when unknown" {
    var t7_game_type = game.GameType(.t7).offline;
    var t7_memory = game.Memory(.t7).testingInit(.{});
    try testing.expectEqual(null, isOnline(.t7, &t7_memory));
    t7_memory.game_type = .fromPointer(&t7_game_type);
    try testing.expectEqual(false, isOnline(.t7, &t7_memory));
    t7_game_type = @fromBackingInt(0);
    try testing.expectEqual(true, isOnline(.t7, &t7_memory));

    var game_type = game.GameType(.t8).offline;
    var t8_memory = game.Memory(.t8).testingInit(.{});
    try testing.expectEqual(null, isOnline(.t8, &t8_memory));
    t8_memory.game_type = .fromPointer(&game_type);
    try testing.expectEqual(false, isOnline(.t8, &t8_memory));
    game_type = @fromBackingInt(2);
    try testing.expectEqual(true, isOnline(.t8, &t8_memory));
}
