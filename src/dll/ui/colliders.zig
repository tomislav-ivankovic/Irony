const std = @import("std");
const imgui = @import("imgui");
const sdk = @import("../../sdk/root.zig");
const model = @import("../model/root.zig");
const ui = @import("../ui/root.zig");

pub fn drawColliders(
    shapes: *const ui.Shapes,
    settings: *const model.PlayerSettings(model.CollidersSettings),
    frame: *const model.Frame,
) void {
    for (model.PlayerId.all) |player_id| {
        const player_settings = settings.getById(frame, player_id);
        if (player_settings.enabled) {
            drawPlayerColliders(shapes, &player_settings.player_colliders, frame.getPlayerById(player_id));
        }
    }
    for (model.PlayerId.all) |player_id| {
        const player_settings = settings.getById(frame, player_id);
        if (player_settings.enabled) {
            drawWallColliders(shapes, &player_settings.wall_colliders, frame.getPlayerById(player_id));
        }
    }
}

fn drawPlayerColliders(
    shapes: *const ui.Shapes,
    settings: *const model.CollidersSettings.ColorAndThickness,
    player: *const model.Player,
) void {
    if (!settings.enabled) {
        return;
    }
    const colliders: *const model.PlayerColliders = if (player.player_colliders) |*c| c else return;
    for (colliders.values) |collider| {
        shapes.drawSphere(collider, settings.color, settings.thickness);
    }
}

fn drawWallColliders(
    shapes: *const ui.Shapes,
    settings: *const model.CollidersSettings.ColorAndThickness,
    player: *const model.Player,
) void {
    if (!settings.enabled) {
        return;
    }
    const colliders: *const model.WallColliders = if (player.wall_colliders) |*c| c else return;
    for (colliders.values) |collider| {
        const cylinder = sdk.math.Cylinder{ .center = collider.center, .radius = collider.radius, .half_height = 0 };
        shapes.drawCylinder(cylinder, settings.color, settings.thickness);
    }
}

const testing = std.testing;

test "should draw player colliders correctly" {
    ui.testing_shapes.begin(testing.allocator);
    defer ui.testing_shapes.end();

    const shapes = ui.Shapes{ ._void = .{} };
    const settings = model.PlayerSettings(model.CollidersSettings){
        .mode = .id_separated,
        .players = .{
            .{ .enabled = true, .player_colliders = .{ .enabled = true, .color = .fromArray(.{ 0.1, 0.2, 0.3, 0.4 }), .thickness = 1 } },
            .{ .enabled = true, .player_colliders = .{ .enabled = true, .color = .fromArray(.{ 0.5, 0.6, 0.7, 0.8 }), .thickness = 2 } },
        },
    };
    const frame = model.Frame{ .players = .{
        .{ .player_colliders = .init(.{
            .neck = .{ .center = .fromArray(.{ 1, 2, 3 }), .radius = 1 },
            .left_elbow = .{ .center = .fromArray(.{ 4, 5, 6 }), .radius = 2 },
            .right_elbow = .{ .center = .fromArray(.{ 7, 8, 9 }), .radius = 3 },
            .lower_torso = .{ .center = .fromArray(.{ 10, 11, 12 }), .radius = 4 },
            .left_knee = .{ .center = .fromArray(.{ 13, 14, 15 }), .radius = 5 },
            .right_knee = .{ .center = .fromArray(.{ 16, 17, 18 }), .radius = 6 },
            .left_ankle = .{ .center = .fromArray(.{ 19, 20, 21 }), .radius = 7 },
            .right_ankle = .{ .center = .fromArray(.{ 22, 23, 24 }), .radius = 8 },
        }) },
        .{ .player_colliders = .init(.{
            .neck = .{ .center = .fromArray(.{ -1, -2, -3 }), .radius = 1 },
            .left_elbow = .{ .center = .fromArray(.{ -4, -5, -6 }), .radius = 2 },
            .right_elbow = .{ .center = .fromArray(.{ -7, -8, -9 }), .radius = 3 },
            .lower_torso = .{ .center = .fromArray(.{ -10, -11, -12 }), .radius = 4 },
            .left_knee = .{ .center = .fromArray(.{ -13, -14, -15 }), .radius = 5 },
            .right_knee = .{ .center = .fromArray(.{ -16, -17, -18 }), .radius = 6 },
            .left_ankle = .{ .center = .fromArray(.{ -19, -20, -21 }), .radius = 7 },
            .right_ankle = .{ .center = .fromArray(.{ -22, -23, -24 }), .radius = 8 },
        }) },
    } };
    drawColliders(&shapes, &settings, &frame);

    try testing.expectEqual(16, ui.testing_shapes.getAll().len);
    const spheres = [16]?*const ui.TestingShapes.Sphere{
        ui.testing_shapes.findSphereWithWorldCenter(.fromArray(.{ 1, 2, 3 }), 0.0001),
        ui.testing_shapes.findSphereWithWorldCenter(.fromArray(.{ 4, 5, 6 }), 0.0001),
        ui.testing_shapes.findSphereWithWorldCenter(.fromArray(.{ 7, 8, 9 }), 0.0001),
        ui.testing_shapes.findSphereWithWorldCenter(.fromArray(.{ 10, 11, 12 }), 0.0001),
        ui.testing_shapes.findSphereWithWorldCenter(.fromArray(.{ 13, 14, 15 }), 0.0001),
        ui.testing_shapes.findSphereWithWorldCenter(.fromArray(.{ 16, 17, 18 }), 0.0001),
        ui.testing_shapes.findSphereWithWorldCenter(.fromArray(.{ 19, 20, 21 }), 0.0001),
        ui.testing_shapes.findSphereWithWorldCenter(.fromArray(.{ 22, 23, 24 }), 0.0001),
        ui.testing_shapes.findSphereWithWorldCenter(.fromArray(.{ -1, -2, -3 }), 0.0001),
        ui.testing_shapes.findSphereWithWorldCenter(.fromArray(.{ -4, -5, -6 }), 0.0001),
        ui.testing_shapes.findSphereWithWorldCenter(.fromArray(.{ -7, -8, -9 }), 0.0001),
        ui.testing_shapes.findSphereWithWorldCenter(.fromArray(.{ -10, -11, -12 }), 0.0001),
        ui.testing_shapes.findSphereWithWorldCenter(.fromArray(.{ -13, -14, -15 }), 0.0001),
        ui.testing_shapes.findSphereWithWorldCenter(.fromArray(.{ -16, -17, -18 }), 0.0001),
        ui.testing_shapes.findSphereWithWorldCenter(.fromArray(.{ -19, -20, -21 }), 0.0001),
        ui.testing_shapes.findSphereWithWorldCenter(.fromArray(.{ -22, -23, -24 }), 0.0001),
    };
    for (spheres, 0..) |sphere, index| {
        try testing.expect(sphere != null);
        if (index < 8) {
            try testing.expectEqual(.{ 0.1, 0.2, 0.3, 0.4 }, sphere.?.color.array);
            try testing.expectEqual(1, sphere.?.thickness);
            const f_index: f32 = @floatFromInt(index);
            try testing.expectEqual(f_index + 1, sphere.?.world_sphere.radius);
        } else {
            try testing.expectEqual(.{ 0.5, 0.6, 0.7, 0.8 }, sphere.?.color.array);
            try testing.expectEqual(2, sphere.?.thickness);
            const f_index: f32 = @floatFromInt(index - 8);
            try testing.expectEqual(f_index + 1, sphere.?.world_sphere.radius);
        }
    }
}

test "should not draw player colliders for the player disabled in settings" {
    ui.testing_shapes.begin(testing.allocator);
    defer ui.testing_shapes.end();

    const shapes = ui.Shapes{ ._void = .{} };
    const settings = model.PlayerSettings(model.CollidersSettings){
        .mode = .id_separated,
        .players = .{
            .{ .enabled = true, .player_colliders = .{ .enabled = true, .color = .fromArray(.{ 0.1, 0.2, 0.3, 0.4 }), .thickness = 1 } },
            .{ .enabled = true, .player_colliders = .{ .enabled = false, .color = .fromArray(.{ 0.5, 0.6, 0.7, 0.8 }), .thickness = 2 } },
        },
    };
    const frame = model.Frame{ .players = .{
        .{ .player_colliders = .init(.{
            .neck = .{ .center = .fromArray(.{ 1, 2, 3 }), .radius = 1 },
            .left_elbow = .{ .center = .fromArray(.{ 4, 5, 6 }), .radius = 2 },
            .right_elbow = .{ .center = .fromArray(.{ 7, 8, 9 }), .radius = 3 },
            .lower_torso = .{ .center = .fromArray(.{ 10, 11, 12 }), .radius = 4 },
            .left_knee = .{ .center = .fromArray(.{ 13, 14, 15 }), .radius = 5 },
            .right_knee = .{ .center = .fromArray(.{ 16, 17, 18 }), .radius = 6 },
            .left_ankle = .{ .center = .fromArray(.{ 19, 20, 21 }), .radius = 7 },
            .right_ankle = .{ .center = .fromArray(.{ 22, 23, 24 }), .radius = 8 },
        }) },
        .{ .player_colliders = .init(.{
            .neck = .{ .center = .fromArray(.{ -1, -2, -3 }), .radius = 1 },
            .left_elbow = .{ .center = .fromArray(.{ -4, -5, -6 }), .radius = 2 },
            .right_elbow = .{ .center = .fromArray(.{ -7, -8, -9 }), .radius = 3 },
            .lower_torso = .{ .center = .fromArray(.{ -10, -11, -12 }), .radius = 4 },
            .left_knee = .{ .center = .fromArray(.{ -13, -14, -15 }), .radius = 5 },
            .right_knee = .{ .center = .fromArray(.{ -16, -17, -18 }), .radius = 6 },
            .left_ankle = .{ .center = .fromArray(.{ -19, -20, -21 }), .radius = 7 },
            .right_ankle = .{ .center = .fromArray(.{ -22, -23, -24 }), .radius = 8 },
        }) },
    } };
    drawColliders(&shapes, &settings, &frame);

    try testing.expectEqual(8, ui.testing_shapes.getAll().len);
    const enabled_spheres = [8]?*const ui.TestingShapes.Sphere{
        ui.testing_shapes.findSphereWithWorldCenter(.fromArray(.{ 1, 2, 3 }), 0.0001),
        ui.testing_shapes.findSphereWithWorldCenter(.fromArray(.{ 4, 5, 6 }), 0.0001),
        ui.testing_shapes.findSphereWithWorldCenter(.fromArray(.{ 7, 8, 9 }), 0.0001),
        ui.testing_shapes.findSphereWithWorldCenter(.fromArray(.{ 10, 11, 12 }), 0.0001),
        ui.testing_shapes.findSphereWithWorldCenter(.fromArray(.{ 13, 14, 15 }), 0.0001),
        ui.testing_shapes.findSphereWithWorldCenter(.fromArray(.{ 16, 17, 18 }), 0.0001),
        ui.testing_shapes.findSphereWithWorldCenter(.fromArray(.{ 19, 20, 21 }), 0.0001),
        ui.testing_shapes.findSphereWithWorldCenter(.fromArray(.{ 22, 23, 24 }), 0.0001),
    };
    const disabled_spheres = [8]?*const ui.TestingShapes.Sphere{
        ui.testing_shapes.findSphereWithWorldCenter(.fromArray(.{ -1, -2, -3 }), 0.0001),
        ui.testing_shapes.findSphereWithWorldCenter(.fromArray(.{ -4, -5, -6 }), 0.0001),
        ui.testing_shapes.findSphereWithWorldCenter(.fromArray(.{ -7, -8, -9 }), 0.0001),
        ui.testing_shapes.findSphereWithWorldCenter(.fromArray(.{ -10, -11, -12 }), 0.0001),
        ui.testing_shapes.findSphereWithWorldCenter(.fromArray(.{ -13, -14, -15 }), 0.0001),
        ui.testing_shapes.findSphereWithWorldCenter(.fromArray(.{ -16, -17, -18 }), 0.0001),
        ui.testing_shapes.findSphereWithWorldCenter(.fromArray(.{ -19, -20, -21 }), 0.0001),
        ui.testing_shapes.findSphereWithWorldCenter(.fromArray(.{ -22, -23, -24 }), 0.0001),
    };
    for (enabled_spheres) |sphere| {
        try testing.expect(sphere != null);
    }
    for (disabled_spheres) |sphere| {
        try testing.expectEqual(null, sphere);
    }
}

test "should draw wall colliders correctly" {
    ui.testing_shapes.begin(testing.allocator);
    defer ui.testing_shapes.end();

    const shapes = ui.Shapes{ ._void = .{} };
    const settings = model.PlayerSettings(model.CollidersSettings){
        .mode = .id_separated,
        .players = .{
            .{ .enabled = true, .wall_colliders = .{ .enabled = true, .color = .fromArray(.{ 0.1, 0.2, 0.3, 0.4 }), .thickness = 1 } },
            .{ .enabled = true, .wall_colliders = .{ .enabled = true, .color = .fromArray(.{ 0.5, 0.6, 0.7, 0.8 }), .thickness = 2 } },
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
    drawColliders(&shapes, &settings, &frame);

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

test "should not draw wall colliders for the player disabled in settings" {
    ui.testing_shapes.begin(testing.allocator);
    defer ui.testing_shapes.end();

    const shapes = ui.Shapes{ ._void = .{} };
    const settings = model.PlayerSettings(model.CollidersSettings){
        .mode = .id_separated,
        .players = .{
            .{ .enabled = true, .wall_colliders = .{ .enabled = true, .color = .fromArray(.{ 0.1, 0.2, 0.3, 0.4 }), .thickness = 1 } },
            .{ .enabled = true, .wall_colliders = .{ .enabled = false, .color = .fromArray(.{ 0.5, 0.6, 0.7, 0.8 }), .thickness = 2 } },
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
    drawColliders(&shapes, &settings, &frame);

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
