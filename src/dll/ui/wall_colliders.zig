const std = @import("std");
const imgui = @import("imgui");
const sdk = @import("../../sdk/root.zig");
const model = @import("../model/root.zig");
const ui = @import("../ui/root.zig");

pub fn drawWallColliders(
    shapes: *const ui.Shapes,
    settings: *const model.PlayerSettings(model.WallCollidersSettings),
    frame: *const model.Frame,
) void {
    for (model.PlayerId.all) |player_id| {
        const player_settings = settings.getById(frame, player_id);
        if (!player_settings.enabled) {
            continue;
        }
        const player = frame.getPlayerById(player_id);
        const colliders: *const model.WallColliders = if (player.wall_colliders) |*c| c else continue;
        for (colliders.values) |collider| {
            const cylinder = sdk.math.Cylinder{ .center = collider.center, .radius = collider.radius, .half_height = 0 };
            shapes.drawCylinder(cylinder, player_settings.color, player_settings.thickness);
        }
    }
}

const testing = std.testing;

test "should draw zero height cylinders correctly" {
    ui.testing_shapes.begin(testing.allocator);
    defer ui.testing_shapes.end();

    const shapes = ui.Shapes{ ._void = .{} };
    const settings = model.PlayerSettings(model.WallCollidersSettings){
        .mode = .id_separated,
        .players = .{
            .{ .enabled = true, .color = .fromArray(.{ 0.1, 0.2, 0.3, 0.4 }), .thickness = 1 },
            .{ .enabled = true, .color = .fromArray(.{ 0.5, 0.6, 0.7, 0.8 }), .thickness = 2 },
        },
    };
    const frame = model.Frame{ .players = .{
        .{ .wall_colliders = .init(.{
            .lower_torso = .{ .center = .fromArray(.{ 1, 2, 3 }), .radius = 1 },
            .left_ankle = .{ .center = .fromArray(.{ 4, 5, 6 }), .radius = 2 },
            .right_ankle = .{ .center = .fromArray(.{ 7, 8, 9 }), .radius = 3 },
            .left_hand = .{ .center = .fromArray(.{ 10, 11, 12 }), .radius = 4 },
            .right_hand = .{ .center = .fromArray(.{ 13, 14, 15 }), .radius = 5 },
            .neck = .{ .center = .fromArray(.{ 16, 17, 18 }), .radius = 6 },
        }) },
        .{ .wall_colliders = .init(.{
            .lower_torso = .{ .center = .fromArray(.{ -1, -2, -3 }), .radius = 1 },
            .left_ankle = .{ .center = .fromArray(.{ -4, -5, -6 }), .radius = 2 },
            .right_ankle = .{ .center = .fromArray(.{ -7, -8, -9 }), .radius = 3 },
            .left_hand = .{ .center = .fromArray(.{ -10, -11, -12 }), .radius = 4 },
            .right_hand = .{ .center = .fromArray(.{ -13, -14, -15 }), .radius = 5 },
            .neck = .{ .center = .fromArray(.{ -16, -17, -18 }), .radius = 6 },
        }) },
    } };
    drawWallColliders(&shapes, &settings, &frame);

    try testing.expectEqual(12, ui.testing_shapes.getAll().len);
    const cylinders = [12]?*const ui.TestingShapes.Cylinder{
        ui.testing_shapes.findCylinderWithWorldCenter(.fromArray(.{ 1, 2, 3 }), 0.0001),
        ui.testing_shapes.findCylinderWithWorldCenter(.fromArray(.{ 4, 5, 6 }), 0.0001),
        ui.testing_shapes.findCylinderWithWorldCenter(.fromArray(.{ 7, 8, 9 }), 0.0001),
        ui.testing_shapes.findCylinderWithWorldCenter(.fromArray(.{ 10, 11, 12 }), 0.0001),
        ui.testing_shapes.findCylinderWithWorldCenter(.fromArray(.{ 13, 14, 15 }), 0.0001),
        ui.testing_shapes.findCylinderWithWorldCenter(.fromArray(.{ 16, 17, 18 }), 0.0001),
        ui.testing_shapes.findCylinderWithWorldCenter(.fromArray(.{ -1, -2, -3 }), 0.0001),
        ui.testing_shapes.findCylinderWithWorldCenter(.fromArray(.{ -4, -5, -6 }), 0.0001),
        ui.testing_shapes.findCylinderWithWorldCenter(.fromArray(.{ -7, -8, -9 }), 0.0001),
        ui.testing_shapes.findCylinderWithWorldCenter(.fromArray(.{ -10, -11, -12 }), 0.0001),
        ui.testing_shapes.findCylinderWithWorldCenter(.fromArray(.{ -13, -14, -15 }), 0.0001),
        ui.testing_shapes.findCylinderWithWorldCenter(.fromArray(.{ -16, -17, -18 }), 0.0001),
    };
    for (cylinders, 0..) |cylinder, index| {
        try testing.expect(cylinder != null);
        try testing.expectEqual(0, cylinder.?.world_cylinder.half_height);
        if (index < 6) {
            try testing.expectEqual(.{ 0.1, 0.2, 0.3, 0.4 }, cylinder.?.color.array);
            try testing.expectEqual(1, cylinder.?.thickness);
            const f_index: f32 = @floatFromInt(index);
            try testing.expectEqual(f_index + 1, cylinder.?.world_cylinder.radius);
        } else {
            try testing.expectEqual(.{ 0.5, 0.6, 0.7, 0.8 }, cylinder.?.color.array);
            try testing.expectEqual(2, cylinder.?.thickness);
            const f_index: f32 = @floatFromInt(index - 6);
            try testing.expectEqual(f_index + 1, cylinder.?.world_cylinder.radius);
        }
    }
}

test "should not draw zero height cylinders for the player disabled in settings" {
    ui.testing_shapes.begin(testing.allocator);
    defer ui.testing_shapes.end();

    const shapes = ui.Shapes{ ._void = .{} };
    const settings = model.PlayerSettings(model.WallCollidersSettings){
        .mode = .id_separated,
        .players = .{ .{ .enabled = true }, .{ .enabled = false } },
    };
    const frame = model.Frame{ .players = .{
        .{ .wall_colliders = .init(.{
            .lower_torso = .{ .center = .fromArray(.{ 1, 2, 3 }), .radius = 1 },
            .left_ankle = .{ .center = .fromArray(.{ 4, 5, 6 }), .radius = 2 },
            .right_ankle = .{ .center = .fromArray(.{ 7, 8, 9 }), .radius = 3 },
            .left_hand = .{ .center = .fromArray(.{ 10, 11, 12 }), .radius = 4 },
            .right_hand = .{ .center = .fromArray(.{ 13, 14, 15 }), .radius = 5 },
            .neck = .{ .center = .fromArray(.{ 16, 17, 18 }), .radius = 6 },
        }) },
        .{ .wall_colliders = .init(.{
            .lower_torso = .{ .center = .fromArray(.{ -1, -2, -3 }), .radius = 1 },
            .left_ankle = .{ .center = .fromArray(.{ -4, -5, -6 }), .radius = 2 },
            .right_ankle = .{ .center = .fromArray(.{ -7, -8, -9 }), .radius = 3 },
            .left_hand = .{ .center = .fromArray(.{ -10, -11, -12 }), .radius = 4 },
            .right_hand = .{ .center = .fromArray(.{ -13, -14, -15 }), .radius = 5 },
            .neck = .{ .center = .fromArray(.{ -16, -17, -18 }), .radius = 6 },
        }) },
    } };
    drawWallColliders(&shapes, &settings, &frame);

    try testing.expectEqual(6, ui.testing_shapes.getAll().len);
    const enabled_cylinders = [6]?*const ui.TestingShapes.Cylinder{
        ui.testing_shapes.findCylinderWithWorldCenter(.fromArray(.{ 1, 2, 3 }), 0.0001),
        ui.testing_shapes.findCylinderWithWorldCenter(.fromArray(.{ 4, 5, 6 }), 0.0001),
        ui.testing_shapes.findCylinderWithWorldCenter(.fromArray(.{ 7, 8, 9 }), 0.0001),
        ui.testing_shapes.findCylinderWithWorldCenter(.fromArray(.{ 10, 11, 12 }), 0.0001),
        ui.testing_shapes.findCylinderWithWorldCenter(.fromArray(.{ 13, 14, 15 }), 0.0001),
        ui.testing_shapes.findCylinderWithWorldCenter(.fromArray(.{ 16, 17, 18 }), 0.0001),
    };
    const disabled_cylinders = [6]?*const ui.TestingShapes.Cylinder{
        ui.testing_shapes.findCylinderWithWorldCenter(.fromArray(.{ -1, -2, -3 }), 0.0001),
        ui.testing_shapes.findCylinderWithWorldCenter(.fromArray(.{ -4, -5, -6 }), 0.0001),
        ui.testing_shapes.findCylinderWithWorldCenter(.fromArray(.{ -7, -8, -9 }), 0.0001),
        ui.testing_shapes.findCylinderWithWorldCenter(.fromArray(.{ -10, -11, -12 }), 0.0001),
        ui.testing_shapes.findCylinderWithWorldCenter(.fromArray(.{ -13, -14, -15 }), 0.0001),
        ui.testing_shapes.findCylinderWithWorldCenter(.fromArray(.{ -16, -17, -18 }), 0.0001),
    };
    for (enabled_cylinders) |cylinder| {
        try testing.expect(cylinder != null);
    }
    for (disabled_cylinders) |cylinder| {
        try testing.expectEqual(null, cylinder);
    }
}
