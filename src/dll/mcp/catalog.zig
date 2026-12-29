const std = @import("std");
const sdk = @import("../../sdk/root.zig");
const game = @import("../game/root.zig");
const mcp = @import("root.zig");

pub const list_characters = sdk.mcp.Tool(mcp.Context).from(sdk.mcp.NoArguments, CharactersOutput, .{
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

pub const list_stages = sdk.mcp.Tool(mcp.Context).from(sdk.mcp.NoArguments, StagesOutput, .{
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

const CharactersOutput = struct {
    characters: game.Catalog.Entities,
};

const StagesOutput = struct {
    stages: game.Catalog.Entities,
};

fn listCharacters(context: *mcp.GameContext, _: *const sdk.mcp.NoArguments) anyerror!CharactersOutput {
    const characters = context.catalog.characters orelse {
        sdk.misc.error_context.new("The game has not loaded its character list yet.", .{});
        return error.CatalogNotLoaded;
    };
    return .{ .characters = characters };
}

fn listStages(context: *mcp.GameContext, _: *const sdk.mcp.NoArguments) anyerror!StagesOutput {
    const stages = context.catalog.stages orelse {
        sdk.misc.error_context.new("The game has not loaded its stage list yet.", .{});
        return error.CatalogNotLoaded;
    };
    return .{ .stages = stages };
}

const testing = std.testing;

test "listCharacters should return the character list from the catalog" {
    const characters = game.Catalog.Entities.fromArray(.{
        game.Catalog.Entity{ .id = 1, .name = .fromArray("CHARACTER 1".*), .kind = .regular },
        game.Catalog.Entity{ .id = 2, .name = .fromArray("CHARACTER 2".*), .kind = .special },
    });
    var testing_context = mcp.TestingContext.init(.{ .characters = characters });
    defer testing_context.deinit();
    var context = testing_context.getGameContext();
    const output = try listCharacters(&context, &.{});
    try testing.expectEqual(characters, output.characters);
}

test "listCharacters should fail when the catalog has no character list" {
    var testing_context = mcp.TestingContext.init(.{ .characters = null });
    defer testing_context.deinit();
    var context = testing_context.getGameContext();
    defer sdk.misc.error_context.clear();
    try testing.expectError(error.CatalogNotLoaded, listCharacters(&context, &.{}));
    const message = try testing.allocator.print("{f}", .{sdk.misc.error_context});
    defer testing.allocator.free(message);
    try testing.expectEqualStrings("1) The game has not loaded its character list yet.\n", message);
}

test "listStages should return the stage list from the catalog" {
    const stages = game.Catalog.Entities.fromArray(.{
        game.Catalog.Entity{ .id = 1, .name = .fromArray("STAGE 1".*), .kind = .regular },
        game.Catalog.Entity{ .id = 2, .name = .fromArray("STAGE 2".*), .kind = .special },
    });
    var testing_context = mcp.TestingContext.init(.{ .stages = stages });
    defer testing_context.deinit();
    var context = testing_context.getGameContext();
    const output = try listStages(&context, &.{});
    try testing.expectEqual(stages, output.stages);
}

test "listStages should fail when the catalog has no stage list" {
    var testing_context = mcp.TestingContext.init(.{ .stages = null });
    defer testing_context.deinit();
    var context = testing_context.getGameContext();
    defer sdk.misc.error_context.clear();
    try testing.expectError(error.CatalogNotLoaded, listStages(&context, &.{}));
    const message = try testing.allocator.print("{f}", .{sdk.misc.error_context});
    defer testing.allocator.free(message);
    try testing.expectEqualStrings("1) The game has not loaded its stage list yet.\n", message);
}
