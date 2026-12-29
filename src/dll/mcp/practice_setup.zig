const std = @import("std");
const sdk = @import("../../sdk/root.zig");
const core = @import("../core/root.zig");
const game = @import("../game/root.zig");
const mcp = @import("root.zig");

pub const setup_practice = sdk.mcp.Tool(mcp.Context).from(core.PracticeSetupRequest, core.PracticeSetupRequest, .{
    .metadata = .{
        .name = "setup_practice",
        .title = "Set Up Practice",
        .description =
        \\Goes to practice mode with the character on the side and the opponent character on the other side
        \\in the stage, navigating the game's menus like a player would. Character and stage IDs come from
        \\list_characters and list_stages. Waits until practice mode is reached, which takes a few seconds.
        \\Fails when an ID is unknown, the game is in an online mode or another setup is in progress.
        \\Returns the setup.
        ,
        .annotations = .change,
    },
    .function = setupPractice,
});

fn setupPractice(
    context: *mcp.Context,
    arguments: *const core.PracticeSetupRequest,
) anyerror!core.PracticeSetupRequest {
    const operation_id = mcp.onMainThread(startSetup)(context, arguments) catch |err| {
        sdk.misc.error_context.append("Failed to set up practice.", .{});
        return err;
    };
    _ = mcp.waitForOperation(context, operation_id, .practice_setup, getNothing) catch |err| {
        sdk.misc.error_context.append("Failed to set up practice.", .{});
        return err;
    };
    return arguments.*;
}

fn startSetup(context: *mcp.GameContext, arguments: *const core.PracticeSetupRequest) anyerror!core.OperationId {
    const characters = context.catalog.characters orelse {
        sdk.misc.error_context.new("The game has not loaded its character list yet.", .{});
        return error.CatalogNotLoaded;
    };
    const stages = context.catalog.stages orelse {
        sdk.misc.error_context.new("The game has not loaded its stage list yet.", .{});
        return error.CatalogNotLoaded;
    };
    for ([_]u32{ arguments.character_id, arguments.opponent_character_id }) |character_id| {
        if (!containsId(&characters, character_id)) {
            sdk.misc.error_context.new("Character {} is not in list_characters.", .{character_id});
            return error.UnknownCharacter;
        }
    }
    if (!containsId(&stages, arguments.stage_id)) {
        sdk.misc.error_context.new("Stage {} is not in list_stages.", .{arguments.stage_id});
        return error.UnknownStage;
    }
    return context.core.practice_setup.request(arguments.*);
}

fn getNothing(_: *mcp.GameContext, _: *const sdk.mcp.NoArguments) anyerror!sdk.mcp.NoArguments {
    return .{};
}

fn containsId(entities: *const game.Catalog.Entities, id: u32) bool {
    for (entities.asSlice()) |*entity| {
        if (entity.id == id) {
            return true;
        }
    }
    return false;
}

const testing = std.testing;

test "startSetup should request the setup when the characters and the stage are in the catalog" {
    var testing_context = mcp.TestingContext.init(.{
        .characters = .fromArray(.{
            game.Catalog.Entity{ .id = 1, .name = .fromArray("CHARACTER 1".*), .kind = .regular },
            game.Catalog.Entity{ .id = 2, .name = .fromArray("CHARACTER 2".*), .kind = .special },
        }),
        .stages = .fromArray(.{game.Catalog.Entity{ .id = 3, .name = .fromArray("STAGE 3".*), .kind = .regular }}),
    });
    defer testing_context.deinit();
    var context = testing_context.getGameContext();

    try testing.expectEqual(0, try startSetup(&context, &.{
        .side = .player_2,
        .character_id = 2,
        .opponent_character_id = 1,
        .stage_id = 3,
    }));
    try testing.expectEqual(core.PracticeSetupRequest{
        .side = .player_2,
        .character_id = 2,
        .opponent_character_id = 1,
        .stage_id = 3,
    }, testing_context.core.practice_setup.getPendingRequest());
}

test "startSetup should fail without a request when an ID is not in the catalog or the catalog is not loaded" {
    var testing_context = mcp.TestingContext.init(.{
        .characters = .fromArray(.{game.Catalog.Entity{ .id = 1, .name = .fromArray("CHARACTER 1".*), .kind = .regular }}),
        .stages = .fromArray(.{game.Catalog.Entity{ .id = 3, .name = .fromArray("STAGE 3".*), .kind = .regular }}),
    });
    defer testing_context.deinit();
    var context = testing_context.getGameContext();
    defer sdk.misc.error_context.clear();

    try testing.expectError(error.UnknownCharacter, startSetup(&context, &.{
        .side = .player_1,
        .character_id = 1,
        .opponent_character_id = 9,
        .stage_id = 3,
    }));
    const character_message = try testing.allocator.print("{f}", .{sdk.misc.error_context});
    defer testing.allocator.free(character_message);
    try testing.expectEqualStrings("1) Character 9 is not in list_characters.\n", character_message);

    try testing.expectError(error.UnknownStage, startSetup(&context, &.{
        .side = .player_1,
        .character_id = 1,
        .opponent_character_id = 1,
        .stage_id = 9,
    }));
    const stage_message = try testing.allocator.print("{f}", .{sdk.misc.error_context});
    defer testing.allocator.free(stage_message);
    try testing.expectEqualStrings("1) Stage 9 is not in list_stages.\n", stage_message);

    testing_context.catalog.characters = null;
    try testing.expectError(error.CatalogNotLoaded, startSetup(&context, &.{
        .side = .player_1,
        .character_id = 1,
        .opponent_character_id = 1,
        .stage_id = 3,
    }));
    try testing.expectEqual(null, testing_context.core.practice_setup.getPendingRequest());
}

test "setupPractice should wait until the setup finishes and return it" {
    const Functions = struct {
        // Simulates the game finishing the setup, because the game's menus are not available in tests.
        fn finishSetup(_: void, testing_context: *mcp.TestingContext) !void {
            const practice_setup = &testing_context.core.practice_setup;
            if (practice_setup.getPendingRequest() == null) {
                return;
            }
            practice_setup.pending = null;
            practice_setup.recent_operations.finish(0, .succeeded);
        }
    };
    var testing_context = mcp.TestingContext.init(.{
        .characters = .fromArray(.{game.Catalog.Entity{ .id = 1, .name = .fromArray("CHARACTER 1".*), .kind = .regular }}),
        .stages = .fromArray(.{game.Catalog.Entity{ .id = 3, .name = .fromArray("STAGE 3".*), .kind = .regular }}),
    });
    defer testing_context.deinit();
    const setup = core.PracticeSetupRequest{ .side = .player_1, .character_id = 1, .opponent_character_id = 1, .stage_id = 3 };

    const run = try testing_context.runOnServerThread(setupPractice, &setup, {}, Functions.finishSetup);
    try testing.expectEqual(setup, try run.result);
}

test "setupPractice should fail with the reason when the setup is not allowed" {
    const Functions = struct {
        fn processSetup(game_memory: *const game.Memory(.t8), testing_context: *mcp.TestingContext) !void {
            testing_context.core.practice_setup.afterEngineTick(game_memory, .practice);
        }
    };
    var game_type: game.GameType(.t8) = @fromBackingInt(2);
    const game_memory = game.Memory(.t8).testingInit(.{ .game_type = &game_type });
    var testing_context = mcp.TestingContext.init(.{
        .characters = .fromArray(.{game.Catalog.Entity{ .id = 1, .name = .fromArray("CHARACTER 1".*), .kind = .regular }}),
        .stages = .fromArray(.{game.Catalog.Entity{ .id = 3, .name = .fromArray("STAGE 3".*), .kind = .regular }}),
    });
    defer testing_context.deinit();

    const run = try testing_context.runOnServerThread(setupPractice, &.{
        .side = .player_1,
        .character_id = 1,
        .opponent_character_id = 1,
        .stage_id = 3,
    }, &game_memory, Functions.processSetup);
    try testing.expectError(error.NotAllowed, run.result);
    const message = try testing.allocator.print("{f}", .{run.error_context});
    defer testing.allocator.free(message);
    try testing.expectEqualStrings(
        \\1) Failed to set up practice.
        \\2) Failed to complete the operation.
        \\3) Practice setup is not allowed in online modes.
        \\
    , message);
}
