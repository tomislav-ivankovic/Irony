const std = @import("std");
const build_info = @import("build_info");
const sdk = @import("../../sdk/root.zig");
const core = @import("../core/root.zig");
const game = @import("../game/root.zig");
const mcp = @import("root.zig");

pub const list_characters = sdk.mcp.Tool(mcp.Context).from(NoArguments, CharactersOutput, .{
    .metadata = .{
        .name = "list_characters",
        .title = "List Characters",
        .description =
        \\Lists the characters of the game with their IDs and names.
        \\Kind is regular for characters that can be selected normally and special for the rest.
        \\Fails until the game has loaded its character list.
        ,
        .annotations = .query,
    },
    .function = mcp.onMainThread(listCharacters),
});

pub const list_stages = sdk.mcp.Tool(mcp.Context).from(NoArguments, StagesOutput, .{
    .metadata = .{
        .name = "list_stages",
        .title = "List Stages",
        .description =
        \\Lists the stages of the game with their IDs and names.
        \\Kind is regular for stages that can be selected normally and special for the rest.
        \\Fails until the game has loaded its stage list.
        ,
        .annotations = .query,
    },
    .function = mcp.onMainThread(listStages),
});

const NoArguments = struct {};

const CharactersOutput = struct {
    characters: game.Catalog.Entities,
};

const StagesOutput = struct {
    stages: game.Catalog.Entities,
};

fn listCharacters(context: *mcp.GameContext, _: *const NoArguments) anyerror!CharactersOutput {
    const characters = context.game_memory.catalog.characters orelse {
        sdk.misc.error_context.new("The game has not loaded its character list yet.", .{});
        return error.CatalogNotLoaded;
    };
    return .{ .characters = characters };
}

fn listStages(context: *mcp.GameContext, _: *const NoArguments) anyerror!StagesOutput {
    const stages = context.game_memory.catalog.stages orelse {
        sdk.misc.error_context.new("The game has not loaded its stage list yet.", .{});
        return error.CatalogNotLoaded;
    };
    return .{ .stages = stages };
}

const testing = std.testing;

test "listCharacters should return the character list from game memory" {
    const characters = game.Catalog.Entities.fromArray(.{
        game.Catalog.Entity{ .id = 1, .name = .fromArray("CHARACTER 1".*), .kind = .regular },
        game.Catalog.Entity{ .id = 2, .name = .fromArray("CHARACTER 2".*), .kind = .special },
    });
    const game_memory = game.Memory(build_info.game).testingInit(.{ .catalog = .{ .characters = characters } });
    var core_instance = core.Core.init(testing.allocator);
    defer core_instance.deinit(null);
    var context = mcp.GameContext{
        .io = testing.io,
        .allocator = testing.allocator,
        .core = &core_instance,
        .game_memory = &game_memory,
    };
    const output = try listCharacters(&context, &.{});
    try testing.expectEqual(characters, output.characters);
}

test "listCharacters should fail when game memory has no character list" {
    const game_memory = game.Memory(build_info.game).testingInit(.{ .catalog = .{ .characters = null } });
    var core_instance = core.Core.init(testing.allocator);
    defer core_instance.deinit(null);
    var context = mcp.GameContext{
        .io = testing.io,
        .allocator = testing.allocator,
        .core = &core_instance,
        .game_memory = &game_memory,
    };
    defer sdk.misc.error_context.clear();
    try testing.expectError(error.CatalogNotLoaded, listCharacters(&context, &.{}));
    const message = try testing.allocator.print("{f}", .{sdk.misc.error_context});
    defer testing.allocator.free(message);
    try testing.expectEqualStrings("1) The game has not loaded its character list yet.\n", message);
}

test "listStages should return the stage list from game memory" {
    const stages = game.Catalog.Entities.fromArray(.{
        game.Catalog.Entity{ .id = 1, .name = .fromArray("STAGE 1".*), .kind = .regular },
        game.Catalog.Entity{ .id = 2, .name = .fromArray("STAGE 2".*), .kind = .special },
    });
    const game_memory = game.Memory(build_info.game).testingInit(.{ .catalog = .{ .stages = stages } });
    var core_instance = core.Core.init(testing.allocator);
    defer core_instance.deinit(null);
    var context = mcp.GameContext{
        .io = testing.io,
        .allocator = testing.allocator,
        .core = &core_instance,
        .game_memory = &game_memory,
    };
    const output = try listStages(&context, &.{});
    try testing.expectEqual(stages, output.stages);
}

test "listStages should fail when game memory has no stage list" {
    const game_memory = game.Memory(build_info.game).testingInit(.{ .catalog = .{ .stages = null } });
    var core_instance = core.Core.init(testing.allocator);
    defer core_instance.deinit(null);
    var context = mcp.GameContext{
        .io = testing.io,
        .allocator = testing.allocator,
        .core = &core_instance,
        .game_memory = &game_memory,
    };
    defer sdk.misc.error_context.clear();
    try testing.expectError(error.CatalogNotLoaded, listStages(&context, &.{}));
    const message = try testing.allocator.print("{f}", .{sdk.misc.error_context});
    defer testing.allocator.free(message);
    try testing.expectEqualStrings("1) The game has not loaded its stage list yet.\n", message);
}
