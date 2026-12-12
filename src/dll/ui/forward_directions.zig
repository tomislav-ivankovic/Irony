const std = @import("std");
const imgui = @import("imgui");
const sdk = @import("../../sdk/root.zig");
const model = @import("../model/root.zig");
const ui = @import("../ui/root.zig");

pub fn drawForwardDirections(
    shapes: *const ui.Shapes,
    settings: *const model.PlayerSettings(model.ForwardDirectionSettings),
    frame: *const model.Frame,
    previous_frame: ?*const model.Frame,
) void {
    if (shapes.* == ._2d and shapes._2d.direction != .top) {
        return;
    }
    for (model.PlayerId.all) |player_id| {
        const player_settings = settings.getById(frame, player_id);
        if (!player_settings.enabled) {
            continue;
        }
        const player = frame.getPlayerById(player_id);
        const opponent = frame.getPlayerById(player_id.getOther());
        const previous_player = if (previous_frame) |f| f.getPlayerById(player_id) else null;
        const rotation = if (previous_player) |p| player.predictBodyRotation(opponent, p) else null;
        drawDirection(shapes, &player_settings.predicted_body_direction, frame, player, rotation);
    }
    for (model.PlayerId.all) |player_id| {
        const player_settings = settings.getById(frame, player_id);
        if (!player_settings.enabled) {
            continue;
        }
        const player = frame.getPlayerById(player_id);
        drawDirection(shapes, &player_settings.movement_direction, frame, player, player.movement_rotation);
    }
    for (model.PlayerId.all) |player_id| {
        const player_settings = settings.getById(frame, player_id);
        if (!player_settings.enabled) {
            continue;
        }
        const player = frame.getPlayerById(player_id);
        drawDirection(shapes, &player_settings.body_direction, frame, player, player.body_rotation);
    }
}

fn drawDirection(
    shapes: *const ui.Shapes,
    settings: *const model.ForwardDirectionSettings.Direction,
    frame: *const model.Frame,
    player: *const model.Player,
    rotation: ?f32,
) void {
    if (!settings.enabled) {
        return;
    }
    const position = player.getPosition() orelse return;
    const angle = rotation orelse return;
    const floor_z = frame.floor_z orelse position.z();
    const floor_position = position.swizzle("xy").extend(floor_z + settings.height);
    const delta = sdk.math.Vec3.plus_x.scale(settings.length).rotateZ(angle);
    const line = sdk.math.LineSegment3{
        .point_1 = floor_position,
        .point_2 = floor_position.add(delta),
    };
    shapes.drawLine(line, settings.color, settings.thickness, 0);
}

const testing = std.testing;

test "should draw lines correctly when direction is top" {
    ui.testing_shapes.begin(testing.allocator);
    defer ui.testing_shapes.end();

    const shapes = ui.Shapes{ ._void = .{} };
    const settings = model.PlayerSettings(model.ForwardDirectionSettings){
        .mode = .id_separated,
        .players = .{
            .{
                .body_direction = .{
                    .enabled = true,
                    .color = .fromArray(.{ 0.1, 0.2, 0.3, 0.4 }),
                    .length = 1,
                    .thickness = 2,
                    .height = 10,
                },
                .movement_direction = .{
                    .enabled = true,
                    .color = .fromArray(.{ 0.9, 0.8, 0.7, 0.6 }),
                    .length = 5,
                    .thickness = 6,
                    .height = 15,
                },
            },
            .{
                .body_direction = .{
                    .enabled = true,
                    .color = .fromArray(.{ 0.5, 0.6, 0.7, 0.8 }),
                    .length = 3,
                    .thickness = 4,
                    .height = 20,
                },
                .movement_direction = .{
                    .enabled = true,
                    .color = .fromArray(.{ 0.4, 0.3, 0.2, 0.1 }),
                    .length = 7,
                    .thickness = 8,
                    .height = 25,
                },
            },
        },
    };
    const frame = model.Frame{
        .floor_z = 30,
        .players = .{
            .{
                .root_position = .fromArray(.{ 1, 2, 3 }),
                .body_rotation = 0,
                .movement_rotation = 0.5 * std.math.pi,
            },
            .{
                .root_position = .fromArray(.{ 4, 5, 6 }),
                .body_rotation = 0.5 * std.math.pi,
                .movement_rotation = std.math.pi,
            },
        },
    };
    drawForwardDirections(&shapes, &settings, &frame, null);

    try testing.expectEqual(4, ui.testing_shapes.getAll().len);
    const body_line_1 = ui.testing_shapes.findLineWithWorldPoints(
        .fromArray(.{ 1, 2, 40 }),
        .fromArray(.{ 2, 2, 40 }),
        0.0001,
    );
    const body_line_2 = ui.testing_shapes.findLineWithWorldPoints(
        .fromArray(.{ 4, 5, 50 }),
        .fromArray(.{ 4, 8, 50 }),
        0.0001,
    );
    const movement_line_1 = ui.testing_shapes.findLineWithWorldPoints(
        .fromArray(.{ 1, 2, 45 }),
        .fromArray(.{ 1, 7, 45 }),
        0.0001,
    );
    const movement_line_2 = ui.testing_shapes.findLineWithWorldPoints(
        .fromArray(.{ 4, 5, 55 }),
        .fromArray(.{ -3, 5, 55 }),
        0.0001,
    );
    try testing.expect(body_line_1 != null);
    try testing.expect(body_line_2 != null);
    try testing.expect(movement_line_1 != null);
    try testing.expect(movement_line_2 != null);
    try testing.expectEqual(.{ 0.1, 0.2, 0.3, 0.4 }, body_line_1.?.color.array);
    try testing.expectEqual(.{ 0.5, 0.6, 0.7, 0.8 }, body_line_2.?.color.array);
    try testing.expectEqual(.{ 0.9, 0.8, 0.7, 0.6 }, movement_line_1.?.color.array);
    try testing.expectEqual(.{ 0.4, 0.3, 0.2, 0.1 }, movement_line_2.?.color.array);
    try testing.expectEqual(2, body_line_1.?.thickness);
    try testing.expectEqual(4, body_line_2.?.thickness);
    try testing.expectEqual(6, movement_line_1.?.thickness);
    try testing.expectEqual(8, movement_line_2.?.thickness);
}

test "should draw predicted body direction when previous frame is available" {
    ui.testing_shapes.begin(testing.allocator);
    defer ui.testing_shapes.end();

    const shapes = ui.Shapes{ ._void = .{} };
    const direction = model.ForwardDirectionSettings.Direction{
        .enabled = false,
        .color = .fromArray(.{ 0, 0, 0, 0 }),
        .length = 1,
        .thickness = 1,
        .height = 0,
    };
    const settings = model.PlayerSettings(model.ForwardDirectionSettings){
        .mode = .same,
        .players = .{
            .{
                .body_direction = direction,
                .movement_direction = direction,
                .predicted_body_direction = .{
                    .enabled = true,
                    .color = .fromArray(.{ 0.1, 0.2, 0.3, 0.4 }),
                    .length = 2,
                    .thickness = 3,
                    .height = 10,
                },
            },
            .{},
        },
    };
    const frame = model.Frame{
        .floor_z = 20,
        .players = .{
            .{
                .root_position = .fromArray(.{ 1, 2, 3 }),
                .body_rotation = 0,
                .movement_rotation = 0,
                .realignment = .none,
                .fixed_turn = .{ .ongoing = .{ .speed = 0.05 * std.math.pi, .remaining_frames = 10 } },
                .posture = .standing,
                .animation_frame = 1,
                .animation_active_start = 0,
                .animation_total_frames = 40,
                .animation_length = 40,
            },
            .{
                .root_position = .fromArray(.{ 4, 5, 6 }),
                .body_rotation = 0.5 * std.math.pi,
                .movement_rotation = 0,
                .realignment = .face_movement,
                .fixed_turn = .none,
                .posture = .standing,
                .animation_frame = 1,
                .animation_active_start = 0,
                .animation_total_frames = 40,
                .animation_length = 40,
            },
        },
    };
    const previous_frame = model.Frame{
        .players = .{
            .{ .root_position = .fromArray(.{ 1, 2, 3 }) },
            .{ .root_position = .fromArray(.{ 4, 5, 6 }) },
        },
    };

    drawForwardDirections(&shapes, &settings, &frame, &previous_frame);

    try testing.expectEqual(2, ui.testing_shapes.getAll().len);
    const line_1 = ui.testing_shapes.findLineWithWorldPoints(
        .fromArray(.{ 1, 2, 30 }),
        .fromArray(.{ 1, 4, 30 }),
        0.0001,
    );
    const line_2 = ui.testing_shapes.findLineWithWorldPoints(
        .fromArray(.{ 4, 5, 30 }),
        .fromArray(.{ 6, 5, 30 }),
        0.0001,
    );
    try testing.expect(line_1 != null);
    try testing.expect(line_2 != null);
    try testing.expectEqual(.{ 0.1, 0.2, 0.3, 0.4 }, line_1.?.color.array);
    try testing.expectEqual(3, line_1.?.thickness);

    ui.testing_shapes.clear();
    drawForwardDirections(&shapes, &settings, &frame, null);

    try testing.expectEqual(0, ui.testing_shapes.getAll().len);
}

test "should not draw anything when shapes are 2D and direction is not top" {
    ui.testing_shapes.begin(testing.allocator);
    defer ui.testing_shapes.end();

    const front_shapes = ui.Shapes{ ._2d = .{
        .direction = .front,
        .matrix = .identity,
        .inverse_matrix = .identity,
    } };
    const side_shapes = ui.Shapes{ ._2d = .{
        .direction = .side,
        .matrix = .identity,
        .inverse_matrix = .identity,
    } };
    const settings = model.PlayerSettings(model.ForwardDirectionSettings){
        .mode = .id_separated,
        .players = .{ .{}, .{} },
    };
    const frame = model.Frame{
        .floor_z = -1,
        .players = .{
            .{
                .root_position = .fromArray(.{ 1, 2, 3 }),
                .body_rotation = 0,
                .movement_rotation = 0,
            },
            .{
                .root_position = .fromArray(.{ 4, 5, 6 }),
                .body_rotation = 0,
                .movement_rotation = 0,
            },
        },
    };
    drawForwardDirections(&front_shapes, &settings, &frame, null);
    drawForwardDirections(&side_shapes, &settings, &frame, null);

    try testing.expectEqual(0, ui.testing_shapes.getAll().len);
}

test "should not draw the directions disabled in settings" {
    ui.testing_shapes.begin(testing.allocator);
    defer ui.testing_shapes.end();

    const shapes = ui.Shapes{ ._void = .{} };
    const settings = model.PlayerSettings(model.ForwardDirectionSettings){
        .mode = .id_separated,
        .players = .{
            .{
                .body_direction = .{
                    .enabled = true,
                    .color = .fromArray(.{ 1, 1, 1, 1 }),
                    .length = 1,
                    .thickness = 1,
                    .height = 0,
                },
                .movement_direction = .{
                    .enabled = false,
                    .color = .fromArray(.{ 1, 1, 1, 1 }),
                    .length = 1,
                    .thickness = 1,
                    .height = 0,
                },
            },
            .{
                .body_direction = .{
                    .enabled = false,
                    .color = .fromArray(.{ 1, 1, 1, 1 }),
                    .length = 1,
                    .thickness = 1,
                    .height = 0,
                },
                .movement_direction = .{
                    .enabled = true,
                    .color = .fromArray(.{ 1, 1, 1, 1 }),
                    .length = 1,
                    .thickness = 1,
                    .height = 0,
                },
            },
        },
    };
    const frame = model.Frame{
        .floor_z = 0,
        .players = .{
            .{
                .root_position = .fromArray(.{ 1, 2, 3 }),
                .body_rotation = 0,
                .movement_rotation = 0.5 * std.math.pi,
            },
            .{
                .root_position = .fromArray(.{ 4, 5, 6 }),
                .body_rotation = 0,
                .movement_rotation = 0.5 * std.math.pi,
            },
        },
    };
    drawForwardDirections(&shapes, &settings, &frame, null);

    try testing.expectEqual(2, ui.testing_shapes.getAll().len);
    const body_line_1 = ui.testing_shapes.findLineWithWorldPoints(
        .fromArray(.{ 1, 2, 0 }),
        .fromArray(.{ 2, 2, 0 }),
        0.0001,
    );
    const movement_line_2 = ui.testing_shapes.findLineWithWorldPoints(
        .fromArray(.{ 4, 5, 0 }),
        .fromArray(.{ 4, 6, 0 }),
        0.0001,
    );
    try testing.expect(body_line_1 != null);
    try testing.expect(movement_line_2 != null);
}

test "should not draw anything for the player disabled in settings" {
    ui.testing_shapes.begin(testing.allocator);
    defer ui.testing_shapes.end();

    const shapes = ui.Shapes{ ._void = .{} };
    const settings = model.PlayerSettings(model.ForwardDirectionSettings){
        .mode = .id_separated,
        .players = .{
            .{
                .enabled = true,
                .body_direction = .{
                    .enabled = true,
                    .color = .fromArray(.{ 1, 1, 1, 1 }),
                    .length = 1,
                    .thickness = 1,
                    .height = 0,
                },
                .movement_direction = .{
                    .enabled = false,
                    .color = .fromArray(.{ 1, 1, 1, 1 }),
                    .length = 1,
                    .thickness = 1,
                    .height = 0,
                },
            },
            .{
                .enabled = false,
                .body_direction = .{
                    .enabled = true,
                    .color = .fromArray(.{ 1, 1, 1, 1 }),
                    .length = 1,
                    .thickness = 1,
                    .height = 0,
                },
                .movement_direction = .{
                    .enabled = true,
                    .color = .fromArray(.{ 1, 1, 1, 1 }),
                    .length = 1,
                    .thickness = 1,
                    .height = 0,
                },
            },
        },
    };
    const frame = model.Frame{
        .floor_z = 0,
        .players = .{
            .{
                .root_position = .fromArray(.{ 1, 2, 3 }),
                .body_rotation = 0,
                .movement_rotation = 0,
            },
            .{
                .root_position = .fromArray(.{ 4, 5, 6 }),
                .body_rotation = 0,
                .movement_rotation = 0,
            },
        },
    };
    drawForwardDirections(&shapes, &settings, &frame, null);

    try testing.expectEqual(1, ui.testing_shapes.getAll().len);
    const line_1 = ui.testing_shapes.findLineWithWorldPoints(
        .fromArray(.{ 1, 2, 0 }),
        .fromArray(.{ 2, 2, 0 }),
        0.0001,
    );
    try testing.expect(line_1 != null);
}
