const std = @import("std");
const imgui = @import("imgui");
const sdk = @import("../../sdk/root.zig");
const model = @import("../model/root.zig");
const ui = @import("root.zig");

pub const DetailsWindow = struct {
    is_open: bool = false,

    const Self = @This();
    pub const name = "Details";

    pub fn draw(self: *Self, details: *const ui.Details, settings: *const model.DetailsSettings) void {
        if (!self.is_open) {
            return;
        }

        const display_size = imgui.igGetIO_Nil().*.DisplaySize;
        imgui.igSetNextWindowPos(
            .{ .x = 0.5 * display_size.x, .y = 0.5 * display_size.y },
            imgui.ImGuiCond_FirstUseEver,
            .{ .x = 0.5, .y = 0.5 },
        );
        imgui.igSetNextWindowSize(.{ .x = 400, .y = 600 }, imgui.ImGuiCond_FirstUseEver);

        const render_content = imgui.igBegin(name, &self.is_open, 0);
        defer imgui.igEnd();
        if (!render_content) {
            return;
        }

        details.draw(settings);
    }
};

const testing = std.testing;

test "should not draw anything when window is closed" {
    const Test = struct {
        var window: DetailsWindow = .{ .is_open = false };
        const details = ui.Details{};
        const settings = model.DetailsSettings{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            window.draw(&details, &settings);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            try ctx.expectItemNotExists("//" ++ DetailsWindow.name);
        }
    };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should draw details table when window is opened" {
    const Test = struct {
        var window: DetailsWindow = .{ .is_open = true };
        const details = ui.Details{};
        const settings = model.DetailsSettings{ .column_1 = .player_1, .column_2 = .player_2 };

        fn guiFunction(_: sdk.ui.TestContext) !void {
            window.draw(&details, &settings);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef(DetailsWindow.name ++ "/table");
            try ctx.expectItemExists("$$0/Property");
            try ctx.expectItemExists("$$1/Player 1");
            try ctx.expectItemExists("$$2/Player 2");
        }
    };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}
