const std = @import("std");
const build_info = @import("build_info");
const imgui = @import("imgui");
const sdk = @import("../../sdk/root.zig");
const game = @import("../game/root.zig");

pub fn drawGameMemory(comptime game_id: build_info.Game, game_memory: *const game.Memory(game_id)) void {
    inline for (@typeInfo(game.Memory(game_id)).@"struct".field_names) |field_name| {
        sdk.ui.drawData(field_name, &@field(game_memory, field_name));
    }
    // if (game_memory.player_1.findAddress()) |address| {
    //     const array: *const [3000]u32 = @ptrFromInt(address);
    //     sdk.ui.drawData("player_1_array", array);
    // }
    // if (game_memory.player_2.findAddress()) |address| {
    //     const array: *const [3000]u32 = @ptrFromInt(address);
    //     sdk.ui.drawData("player_2_array", array);
    // }
}

const testing = std.testing;

test "should draw game memory struct fields in T7" {
    const Test = struct {
        const memory = std.mem.zeroes(game.Memory(.t7));

        fn guiFunction(_: sdk.ui.TestContext) !void {
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            drawGameMemory(.t7, &memory);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("Window");
            for (@typeInfo(game.Memory(.t7)).@"struct".field_names) |field_name| {
                try ctx.expectItemExists(field_name);
            }
        }
    };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should draw game memory struct fields in T8" {
    const Test = struct {
        const memory = std.mem.zeroes(game.Memory(.t8));

        fn guiFunction(_: sdk.ui.TestContext) !void {
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            drawGameMemory(.t8, &memory);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("Window");
            for (@typeInfo(game.Memory(.t8)).@"struct".field_names) |field_name| {
                try ctx.expectItemExists(field_name);
            }
        }
    };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}
