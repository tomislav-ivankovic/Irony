const std = @import("std");
const sdk = @import("../../sdk/root.zig");
const model = @import("root.zig");

pub const PlayerId = enum(u1) {
    player_1 = 0,
    player_2 = 1,

    const Self = @This();
    pub const all = [2]Self{ .player_1, .player_2 };

    pub fn getOther(self: Self) Self {
        switch (self) {
            .player_1 => return .player_2,
            .player_2 => return .player_1,
        }
    }
};

pub const PlayerSide = enum(u1) {
    left = 0,
    right = 1,

    const Self = @This();
    pub const all = [2]Self{ .left, .right };

    pub fn getOther(self: Self) Self {
        switch (self) {
            .left => return .right,
            .right => return .left,
        }
    }
};

pub const PlayerRole = enum(u1) {
    main = 0,
    secondary = 1,

    const Self = @This();
    pub const all = [2]Self{ .main, .secondary };

    pub fn getOther(self: Self) Self {
        switch (self) {
            .main => return .secondary,
            .secondary => return .main,
        }
    }
};

pub const PlayerName = sdk.misc.BoundedArray(31, u8, 0, true);

pub const Player = struct {
    name: model.PlayerName = .empty,
    rounds_won: ?u32 = null,
    character_id: ?u32 = null,
    animation_id: ?u32 = null,
    animation_frame: ?u32 = null,
    animation_active_start: ?u32 = null,
    animation_active_end: ?u32 = null,
    animation_total_frames: ?u32 = null,
    animation_length: ?u32 = null,
    move_phase: ?model.MovePhase = null,
    animation_to_move_delta: ?u32 = null,
    move_active_start: ?u32 = null,
    move_active_end: ?u32 = null,
    move_connected_frame: ?u32 = null,
    attack_type: ?model.AttackType = null,
    min_attack_z: ?f32 = null,
    max_attack_z: ?f32 = null,
    attack_range: ?f32 = null,
    recovery_range: ?f32 = null,
    hit_outcome: ?model.HitOutcome = null,
    combo_hits: ?u32 = null,
    combo_damage: ?u32 = null,
    posture: ?model.Posture = null,
    blocking: ?model.Blocking = null,
    crushing: ?model.Crushing = null,
    can_interact: ?bool = null,
    can_move: ?bool = null,
    starting_side_movement_frames_left: ?u32 = null,
    starting_side_movement_cooldown: ?u32 = null,
    throw_escape: ?model.ThrowEscape = null,
    input: ?model.Input = null,
    effective_input: ?model.Input = null,
    in_special_style: ?bool = null,
    health: ?u32 = null,
    health_recover_limit: ?u32 = null,
    max_health: ?u32 = null,
    rage: ?model.Rage = null,
    heat: ?model.Heat = null,
    root_position: ?sdk.math.Vec3 = null,
    body_rotation: ?f32 = null,
    movement_rotation: ?f32 = null,
    realignment: ?model.Realignment = null,
    realignment_budget: ?model.RealignmentBudget = null,
    fixed_turn: ?model.FixedTurn = null,
    hurt_cylinders: ?model.HurtCylinders = null,
    player_colliders: ?model.PlayerColliders = null,
    wall_colliders: ?model.WallColliders = null,
    hit_lines: model.HitLines = .empty,
    projectiles: model.Projectiles = .empty,

    const Self = @This();
    pub const field_aliases: sdk.misc.FieldAliases(Self) = .{
        .move_active_start = &.{"first_active_frame"},
        .move_active_end = &.{"last_active_frame"},
        .move_connected_frame = &.{"connected_frame"},
        .body_rotation = &.{"rotation"},
        .player_colliders = &.{"collision_spheres"},
    };

    pub fn getPosition(self: *const Self) ?sdk.math.Vec3 {
        if (self.root_position) |position| {
            return position;
        }
        if (self.player_colliders) |*colliders| {
            return colliders.get(.lower_torso).center;
        }
        if (self.hurt_cylinders) |*cylinders| {
            return cylinders.get(.upper_torso).cylinder.center;
        }
        return null;
    }

    pub fn getSkeleton(self: *const Self) ?model.Skeleton {
        const cylinders: *const model.HurtCylinders = if (self.hurt_cylinders) |*c| c else return null;
        const colliders: *const model.PlayerColliders = if (self.player_colliders) |*s| s else return null;
        return .init(.{
            .head = cylinders.getPtrConst(.head).cylinder.center,
            .neck = colliders.getPtrConst(.neck).center,
            .upper_torso = cylinders.getPtrConst(.upper_torso).cylinder.center,
            .left_shoulder = cylinders.getPtrConst(.left_shoulder).cylinder.center,
            .right_shoulder = cylinders.getPtrConst(.right_shoulder).cylinder.center,
            .left_elbow = cylinders.getPtrConst(.left_elbow).cylinder.center,
            .right_elbow = cylinders.getPtrConst(.right_elbow).cylinder.center,
            .left_hand = cylinders.getPtrConst(.left_hand).cylinder.center,
            .right_hand = cylinders.getPtrConst(.right_hand).cylinder.center,
            .lower_torso = colliders.getPtrConst(.lower_torso).center,
            .left_pelvis = cylinders.getPtrConst(.left_pelvis).cylinder.center,
            .right_pelvis = cylinders.getPtrConst(.right_pelvis).cylinder.center,
            .left_knee = cylinders.getPtrConst(.left_knee).cylinder.center,
            .right_knee = cylinders.getPtrConst(.right_knee).cylinder.center,
            .left_ankle = cylinders.getPtrConst(.left_ankle).cylinder.center,
            .right_ankle = cylinders.getPtrConst(.right_ankle).cylinder.center,
        });
    }

    pub fn getRecoverableHealth(self: *const Self) ?u32 {
        const health = self.health orelse return null;
        const limit = self.health_recover_limit orelse return null;
        return limit -| health;
    }

    pub fn getMoveFrame(self: *const Self) ?u32 {
        if (self.animation_frame != null and self.animation_to_move_delta != null) {
            return self.animation_frame.? -| self.animation_to_move_delta.?;
        } else {
            return null;
        }
    }

    pub fn getStartupFrames(self: *const Self) model.U32ActualMinMax {
        return .{
            .actual = self.move_connected_frame,
            .min = self.move_active_start,
            .max = self.move_active_end,
        };
    }

    pub fn getActiveFrames(self: *const Self) model.U32ActualMax {
        const move_active_start = self.move_active_start orelse return .{
            .actual = null,
            .max = null,
        };
        const connected_or_whiffed_frame = self.move_connected_frame orelse self.move_active_end;
        return .{
            .actual = if (connected_or_whiffed_frame) |frame| 1 + frame -| move_active_start else null,
            .max = if (self.move_active_end) |frame| 1 + frame -| move_active_start else null,
        };
    }

    pub fn getRecoveryFrames(self: *const Self) model.U32ActualMinMax {
        const total = self.getTotalFrames() orelse return .{
            .actual = null,
            .min = null,
            .max = null,
        };
        if (self.move_phase == .recovery and self.attack_type == .not_attack) {
            return .{
                .actual = total,
                .min = total,
                .max = total,
            };
        }
        const connected_or_whiffed_frame = self.move_connected_frame orelse self.move_active_end;
        return .{
            .actual = if (connected_or_whiffed_frame) |frame| total -| frame else null,
            .min = if (self.move_active_end) |frame| total -| frame else null,
            .max = if (self.move_active_start) |frame| total -| frame else null,
        };
    }

    pub fn getTotalFrames(self: *const Self) ?u32 {
        if (self.animation_total_frames != null and self.animation_to_move_delta != null) {
            return self.animation_total_frames.? -| self.animation_to_move_delta.?;
        } else {
            return null;
        }
    }

    pub fn getFrameAdvantage(self: *const Self, other: *const Self) model.I32ActualMinMax {
        if (self.move_phase != .recovery or other.move_phase != .recovery) {
            return .{
                .actual = null,
                .min = null,
                .max = null,
            };
        }
        const self_current = self.animation_frame orelse return .{
            .actual = null,
            .min = null,
            .max = null,
        };
        const self_total = self.animation_total_frames orelse return .{
            .actual = null,
            .min = null,
            .max = null,
        };
        const other_current = other.animation_frame orelse return .{
            .actual = null,
            .min = null,
            .max = null,
        };
        const other_total = other.animation_total_frames orelse return .{
            .actual = null,
            .min = null,
            .max = null,
        };
        const self_remaining = self_total -| self_current;
        const other_remaining = other_total -| other_current;
        const actual_advantage = @as(i32, @intCast(other_remaining)) -% @as(i32, @intCast(self_remaining));
        const self_recovery = self.getRecoveryFrames();
        const other_recovery = other.getRecoveryFrames();
        const recovery_advantage = model.I32ActualMinMax{
            .actual = if (other_recovery.actual != null and self_recovery.actual != null) block: {
                break :block @as(i32, @intCast(other_recovery.actual.?)) -% @as(i32, @intCast(self_recovery.actual.?));
            } else null,
            .min = if (other_recovery.min != null and self_recovery.max != null) block: {
                break :block @as(i32, @intCast(other_recovery.min.?)) -% @as(i32, @intCast(self_recovery.max.?));
            } else null,
            .max = if (other_recovery.max != null and self_recovery.min != null) block: {
                break :block @as(i32, @intCast(other_recovery.max.?)) -% @as(i32, @intCast(self_recovery.min.?));
            } else null,
        };
        return .{
            .actual = actual_advantage,
            .min = if (recovery_advantage.min != null and recovery_advantage.actual != null) block: {
                break :block recovery_advantage.min.? -% recovery_advantage.actual.? +% actual_advantage;
            } else null,
            .max = if (recovery_advantage.max != null and recovery_advantage.actual != null) block: {
                break :block recovery_advantage.max.? -% recovery_advantage.actual.? +% actual_advantage;
            } else null,
        };
    }

    pub fn getDistanceTo(self: *const Self, other: *const Self) ?f32 {
        const self_position = if (self.getPosition()) |p| p.swizzle("xy") else return null;
        const other_position = if (other.getPosition()) |p| p.swizzle("xy") else return null;
        const self_cylinders = self.hurt_cylinders orelse return null;
        const other_cylinders = other.hurt_cylinders orelse return null;

        const position_difference = other_position.subtract(self_position);
        const self_to_other_direction = if (!position_difference.isZero(0.0001)) block: {
            break :block position_difference.normalize();
        } else block: {
            break :block sdk.math.Vec2.plus_x;
        };
        const other_to_self_direction = self_to_other_direction.negate();

        var max_self_projection = -std.math.inf(f32);
        for (&self_cylinders.values) |*hurt_cylinder| {
            const cylinder = &hurt_cylinder.cylinder;
            const center = cylinder.center.swizzle("xy");
            const center_projection = center.subtract(self_position).dot(self_to_other_direction);
            const edge_projection = center_projection + cylinder.radius;
            max_self_projection = @max(max_self_projection, edge_projection);
        }

        var max_other_projection = -std.math.inf(f32);
        for (&other_cylinders.values) |*hurt_cylinder| {
            const cylinder = &hurt_cylinder.cylinder;
            const center = cylinder.center.swizzle("xy");
            const center_projection = center.subtract(other_position).dot(other_to_self_direction);
            const edge_projection = center_projection + cylinder.radius;
            max_other_projection = @max(max_other_projection, edge_projection);
        }

        return other_position.distanceTo(self_position) - max_self_projection - max_other_projection;
    }

    pub fn getCentroidDistanceTo(self: *const Self, other: *const Self) ?f32 {
        const self_position = if (self.getPosition()) |p| p.swizzle("xy") else return null;
        const other_position = if (other.getPosition()) |p| p.swizzle("xy") else return null;
        return self_position.distanceTo(other_position);
    }

    pub fn getFixedTurnTarget(self: *const Self) ?f32 {
        const fixed_turn = self.fixed_turn orelse return null;
        const body_rotation = self.body_rotation orelse return null;
        return switch (fixed_turn) {
            .none => null,
            .ongoing => |ongoing| std.math.wrap(body_rotation + ongoing.speed * ongoing.remaining_frames, std.math.pi),
        };
    }

    pub fn getFixedTurnEffect(self: *const Self, other: *const Self) ?model.FixedTurnEffect {
        const fixed_turn = self.fixed_turn orelse return null;
        return .from(fixed_turn, self.realignment, self.getCentroidDistanceTo(other));
    }

    pub fn predictBodyRotation(self: *const Self, other: *const Self, previous_self: *const Self) ?f32 {
        return model.predictBodyRotation(self, other, previous_self);
    }

    pub fn getAngleToBody(self: *const Self, other: *const Self) ?f32 {
        const self_position = self.getPosition() orelse return null;
        const other_position = other.getPosition() orelse return null;
        const other_body_rotation = other.body_rotation orelse return null;
        const difference_2d = self_position.swizzle("xy").subtract(other_position.swizzle("xy"));
        const difference_rotation = std.math.atan2(difference_2d.y(), difference_2d.x());
        return std.math.wrap(other_body_rotation - difference_rotation, std.math.pi);
    }

    pub fn getAngleToMovement(self: *const Self, other: *const Self) ?f32 {
        const self_position = self.getPosition() orelse return null;
        const other_position = other.getPosition() orelse return null;
        const other_movement_rotation = other.movement_rotation orelse return null;
        const difference_2d = self_position.swizzle("xy").subtract(other_position.swizzle("xy"));
        const difference_rotation = std.math.atan2(difference_2d.y(), difference_2d.x());
        return std.math.wrap(other_movement_rotation - difference_rotation, std.math.pi);
    }

    pub fn getSpeedTo(
        self: *const Self,
        other: *const Self,
        previous_self: *const Self,
        previous_other: *const Self,
    ) ?f32 {
        const distance = self.getDistanceTo(other) orelse return null;
        const previous_distance = previous_self.getDistanceTo(previous_other) orelse return null;
        return previous_distance - distance;
    }

    pub fn getSidewaysSpeedTo(self: *const Self, other: *const Self, previous_self: *const Self) ?f32 {
        const self_position = if (self.getPosition()) |p| p.swizzle("xy") else return null;
        const other_position = if (other.getPosition()) |p| p.swizzle("xy") else return null;
        const previous_position = if (previous_self.getPosition()) |p| p.swizzle("xy") else return null;
        const difference = other_position.subtract(self_position);
        if (difference.isZero(0.0001)) {
            return null;
        }
        const direction = difference.normalize();
        const velocity = self_position.subtract(previous_position);
        return direction.cross(velocity);
    }

    pub fn getBodyRotationSpeed(self: *const Self, previous_self: *const Self) ?f32 {
        const body_rotation = self.body_rotation orelse return null;
        const previous_body_rotation = previous_self.body_rotation orelse return null;
        return std.math.wrap(body_rotation - previous_body_rotation, std.math.pi);
    }

    pub fn getMovementRotationSpeed(self: *const Self, previous_self: *const Self) ?f32 {
        const movement_rotation = self.movement_rotation orelse return null;
        const previous_movement_rotation = previous_self.movement_rotation orelse return null;
        return std.math.wrap(movement_rotation - previous_movement_rotation, std.math.pi);
    }

    pub fn getDistanceToWall(self: *const Self, other: *const Self, walls: []const model.Wall) ?f32 {
        const self_pos = if (self.getPosition()) |pos| pos.swizzle("xy") else return null;
        const other_pos = if (other.getPosition()) |pos| pos.swizzle("xy") else return null;
        const difference = self_pos.subtract(other_pos);
        if (difference.isZero(0.0001)) {
            return null;
        }
        const direction = difference.normalize();
        const colliders: *const model.WallColliders = if (self.wall_colliders) |*c| c else return null;
        var min_distance: ?f32 = null;
        for (&colliders.values) |*collider| {
            const circle = sdk.math.Circle{ .center = collider.center.swizzle("xy"), .radius = collider.radius };
            for (walls) |*wall| {
                if (wall.properties.flags.broken) {
                    continue;
                }
                if (wall.edge_2_index >= walls.len) {
                    continue;
                }
                const line = sdk.math.LineSegment2{
                    .point_1 = wall.edge_1,
                    .point_2 = walls[wall.edge_2_index].edge_1,
                };
                const distance = sdk.math.sweepCircleToLineSegment(circle, direction, line) orelse continue;
                if (min_distance == null or distance < min_distance.?) {
                    min_distance = distance;
                }
            }
        }
        return min_distance;
    }

    pub fn getCentroidDistanceToWall(self: *const Self, other: *const Self, walls: []const model.Wall) ?f32 {
        const self_pos = if (self.getPosition()) |pos| pos.swizzle("xy") else return null;
        const other_pos = if (other.getPosition()) |pos| pos.swizzle("xy") else return null;
        const difference = self_pos.subtract(other_pos);
        if (difference.isZero(0.0001)) {
            return null;
        }
        const direction = difference.normalize();
        const hit = raycastWalls(.{ .origin = self_pos, .direction = direction }, walls) orelse return null;
        return hit.t;
    }

    pub fn getAngleToWall(self: *const Self, other: *const Self, walls: []const model.Wall) ?f32 {
        const self_pos = if (self.getPosition()) |pos| pos.swizzle("xy") else return null;
        const other_pos = if (other.getPosition()) |pos| pos.swizzle("xy") else return null;
        const difference = self_pos.subtract(other_pos);
        if (difference.isZero(0.0001)) {
            return null;
        }
        const direction = difference.normalize();
        const hit = raycastWalls(.{ .origin = self_pos, .direction = direction }, walls) orelse return null;
        const wall_direction = hit.normal.negate();
        const players_angle = std.math.atan2(direction.y(), direction.x());
        const wall_angle = std.math.atan2(wall_direction.y(), wall_direction.x());
        return std.math.wrap(players_angle - wall_angle, std.math.pi);
    }

    pub fn getHurtCylindersHeight(self: *const Self, floor_z: ?f32) model.F32MinMax {
        const cylinders: *const model.HurtCylinders = if (self.hurt_cylinders) |*c| c else {
            return .{ .min = null, .max = null };
        };
        const floor_height = floor_z orelse return .{ .min = null, .max = null };
        var min = std.math.inf(f32);
        var max = -std.math.inf(f32);
        for (&cylinders.values) |*hurt_cylinder| {
            const cylinder = &hurt_cylinder.cylinder;
            min = @min(min, cylinder.center.z() - cylinder.half_height);
            max = @max(max, cylinder.center.z() + cylinder.half_height);
        }
        return .{ .min = @max(min - floor_height, 0), .max = @max(max - floor_height, 0) };
    }

    pub fn getHitLinesHeight(self: *const Self, floor_z: ?f32) model.F32MinMax {
        const lines: []const model.HitLine = self.hit_lines.asSlice();
        if (lines.len == 0) {
            return .{ .min = null, .max = null };
        }
        const floor_height = floor_z orelse return .{ .min = null, .max = null };
        var min = std.math.inf(f32);
        var max = -std.math.inf(f32);
        for (lines) |*hit_line| {
            const line = &hit_line.line;
            const half_height = hit_line.half_height;
            min = @min(min, line.point_1.z() - half_height);
            max = @max(max, line.point_1.z() + half_height);
            min = @min(min, line.point_2.z() - half_height);
            max = @max(max, line.point_2.z() + half_height);
        }
        return .{ .min = @max(min - floor_height, 0), .max = @max(max - floor_height, 0) };
    }

    pub fn getProjectilesHeight(self: *const Self, floor_z: ?f32) model.F32MinMax {
        const projectiles: []const model.Projectile = self.projectiles.asSlice();
        if (projectiles.len == 0) {
            return .{ .min = null, .max = null };
        }
        const floor_height = floor_z orelse return .{ .min = null, .max = null };
        var min = std.math.inf(f32);
        var max = -std.math.inf(f32);
        for (projectiles) |*projectile| {
            const bottom: f32, const top: f32 = switch (projectile.shape) {
                .line => |*swept| .{
                    @min(swept.line.point_1.z(), swept.line.point_2.z()) - swept.half_height,
                    @max(swept.line.point_1.z(), swept.line.point_2.z()) + swept.half_height,
                },
                .sphere => |*sphere| .{ sphere.center.z() - sphere.radius, sphere.center.z() + sphere.radius },
                .cylinder => |*cylinder| .{
                    cylinder.center.z() - cylinder.half_height,
                    cylinder.center.z() + cylinder.half_height,
                },
                .box => |*box| .{ box.center.z() - box.half_size.z(), box.center.z() + box.half_size.z() },
            };
            min = @min(min, bottom);
            max = @max(max, top);
        }
        return .{ .min = @max(min - floor_height, 0), .max = @max(max - floor_height, 0) };
    }

    pub fn getAttackHeight(self: *const Self, floor_z: ?f32) model.F32MinMax {
        const floor_height = floor_z orelse return .{ .min = null, .max = null };
        if (self.move_phase == .active or self.move_phase == .active_recovery) {
            return .{ .min = null, .max = null };
        }
        return .{
            .min = if (self.min_attack_z) |z| @max(z - floor_height, 0) else null,
            .max = if (self.max_attack_z) |z| @max(z - floor_height, 0) else null,
        };
    }

    fn raycastWalls(ray: sdk.math.Ray2, walls: []const model.Wall) ?sdk.math.RaycastLineSegmentResult.Hit {
        var min_hit: ?sdk.math.RaycastLineSegmentResult.Hit = null;
        for (walls) |*wall| {
            if (wall.properties.flags.broken) {
                continue;
            }
            if (wall.edge_2_index >= walls.len) {
                continue;
            }
            const line = sdk.math.LineSegment2{
                .point_1 = wall.edge_1,
                .point_2 = walls[wall.edge_2_index].edge_1,
            };
            const hit = switch (sdk.math.raycastLineSegment(ray, line)) {
                .hit => |hit| hit,
                .overlap, .miss => continue,
            };
            if (hit.t < 0) {
                continue;
            }
            if (min_hit == null or hit.t < min_hit.?.t) {
                min_hit = hit;
            }
        }
        return min_hit;
    }
};

const testing = std.testing;

test "PlayerId.getOther should return correct value" {
    try testing.expectEqual(PlayerId.player_2, PlayerId.player_1.getOther());
    try testing.expectEqual(PlayerId.player_1, PlayerId.player_2.getOther());
}

test "PlayerSide.getOther should return correct value" {
    try testing.expectEqual(PlayerSide.right, PlayerSide.left.getOther());
    try testing.expectEqual(PlayerSide.left, PlayerSide.right.getOther());
}

test "PlayerRole.getOther should return correct value" {
    try testing.expectEqual(PlayerRole.secondary, PlayerRole.main.getOther());
    try testing.expectEqual(PlayerRole.main, PlayerRole.secondary.getOther());
}

test "Player.getPosition should return correct value" {
    const zero_cylinder = model.HurtCylinder{ .cylinder = .{ .center = .zero, .half_height = 0.0, .radius = 0.0 } };
    const zero_sphere = model.PlayerCollider{ .center = .zero, .radius = 0.0 };
    const cylinders = model.HurtCylinders.init(.{
        .left_ankle = zero_cylinder,
        .right_ankle = zero_cylinder,
        .left_hand = zero_cylinder,
        .right_hand = zero_cylinder,
        .left_knee = zero_cylinder,
        .right_knee = zero_cylinder,
        .left_elbow = zero_cylinder,
        .right_elbow = zero_cylinder,
        .head = zero_cylinder,
        .left_shoulder = zero_cylinder,
        .right_shoulder = zero_cylinder,
        .upper_torso = .{ .cylinder = .{
            .center = .fromArray(.{ 7, 8, 9 }),
            .radius = 0.0,
            .half_height = 0.0,
        } },
        .left_pelvis = zero_cylinder,
        .right_pelvis = zero_cylinder,
    });
    const colliders = model.PlayerColliders.init(.{
        .neck = zero_sphere,
        .left_elbow = zero_sphere,
        .right_elbow = zero_sphere,
        .lower_torso = .{
            .center = .fromArray(.{ 4, 5, 6 }),
            .radius = 0.0,
        },
        .left_knee = zero_sphere,
        .right_knee = zero_sphere,
        .left_ankle = zero_sphere,
        .right_ankle = zero_sphere,
    });
    const player_1 = model.Player{
        .root_position = .fromArray(.{ 1, 2, 3 }),
        .hurt_cylinders = cylinders,
        .player_colliders = colliders,
    };
    const player_2 = model.Player{
        .root_position = null,
        .hurt_cylinders = cylinders,
        .player_colliders = colliders,
    };
    const player_3 = model.Player{
        .root_position = null,
        .hurt_cylinders = cylinders,
        .player_colliders = null,
    };
    const player_4 = model.Player{
        .root_position = null,
        .hurt_cylinders = null,
        .player_colliders = null,
    };
    try testing.expect(player_1.getPosition() != null);
    try testing.expectEqual(.{ 1, 2, 3 }, player_1.getPosition().?.array);
    try testing.expect(player_2.getPosition() != null);
    try testing.expectEqual(.{ 4, 5, 6 }, player_2.getPosition().?.array);
    try testing.expect(player_3.getPosition() != null);
    try testing.expectEqual(.{ 7, 8, 9 }, player_3.getPosition().?.array);
    try testing.expectEqual(null, player_4.getPosition());
}

test "Player.getSkeleton should return correct value" {
    const cylinder = struct {
        fn call(x: f32, y: f32, z: f32) model.HurtCylinder {
            return .{ .cylinder = .{
                .center = .fromArray(.{ x, y, z }),
                .radius = 0.0,
                .half_height = 0.0,
            } };
        }
    }.call;
    const sphere = struct {
        fn call(x: f32, y: f32, z: f32) model.PlayerCollider {
            return .{
                .center = .fromArray(.{ x, y, z }),
                .radius = 0.0,
            };
        }
    }.call;
    const player = Player{
        .hurt_cylinders = .init(.{
            .left_ankle = cylinder(43, 44, 45),
            .right_ankle = cylinder(46, 47, 48),
            .left_hand = cylinder(22, 23, 24),
            .right_hand = cylinder(25, 26, 27),
            .left_knee = cylinder(37, 38, 39),
            .right_knee = cylinder(40, 41, 42),
            .left_elbow = cylinder(16, 17, 18),
            .right_elbow = cylinder(19, 20, 21),
            .head = cylinder(1, 2, 3),
            .left_shoulder = cylinder(10, 11, 12),
            .right_shoulder = cylinder(13, 14, 15),
            .upper_torso = cylinder(7, 8, 9),
            .left_pelvis = cylinder(31, 32, 33),
            .right_pelvis = cylinder(34, 35, 36),
        }),
        .player_colliders = .init(.{
            .neck = sphere(4, 5, 6),
            .left_elbow = sphere(16, 17, 18),
            .right_elbow = sphere(19, 20, 21),
            .lower_torso = sphere(28, 29, 30),
            .left_knee = sphere(37, 38, 39),
            .right_knee = sphere(40, 41, 42),
            .left_ankle = sphere(43, 44, 45),
            .right_ankle = sphere(46, 47, 48),
        }),
    };
    try testing.expectEqual(model.Skeleton.init(.{
        .head = .fromArray(.{ 1, 2, 3 }),
        .neck = .fromArray(.{ 4, 5, 6 }),
        .upper_torso = .fromArray(.{ 7, 8, 9 }),
        .left_shoulder = .fromArray(.{ 10, 11, 12 }),
        .right_shoulder = .fromArray(.{ 13, 14, 15 }),
        .left_elbow = .fromArray(.{ 16, 17, 18 }),
        .right_elbow = .fromArray(.{ 19, 20, 21 }),
        .left_hand = .fromArray(.{ 22, 23, 24 }),
        .right_hand = .fromArray(.{ 25, 26, 27 }),
        .lower_torso = .fromArray(.{ 28, 29, 30 }),
        .left_pelvis = .fromArray(.{ 31, 32, 33 }),
        .right_pelvis = .fromArray(.{ 34, 35, 36 }),
        .left_knee = .fromArray(.{ 37, 38, 39 }),
        .right_knee = .fromArray(.{ 40, 41, 42 }),
        .left_ankle = .fromArray(.{ 43, 44, 45 }),
        .right_ankle = .fromArray(.{ 46, 47, 48 }),
    }), player.getSkeleton());
    try testing.expectEqual(null, (Player{}).getSkeleton());
}

test "Player.getRecoverableHealth should return correct value" {
    try testing.expectEqual(20, (Player{ .health = 80, .health_recover_limit = 100 }).getRecoverableHealth());
    try testing.expectEqual(null, (Player{ .health = null, .health_recover_limit = 100 }).getRecoverableHealth());
    try testing.expectEqual(null, (Player{ .health = 80, .health_recover_limit = null }).getRecoverableHealth());
}

test "Player.getMoveFrame should return correct value" {
    try testing.expectEqual(2, (Player{ .animation_frame = 5, .animation_to_move_delta = 3 }).getMoveFrame());
    try testing.expectEqual(null, (Player{ .animation_frame = null, .animation_to_move_delta = 3 }).getMoveFrame());
    try testing.expectEqual(null, (Player{ .animation_frame = 5, .animation_to_move_delta = null }).getMoveFrame());
}

test "Player.getStartupFrames should return correct value" {
    try testing.expectEqual(model.U32ActualMinMax{ .actual = 2, .min = 1, .max = 3 }, (Player{
        .move_active_start = 1,
        .move_connected_frame = 2,
        .move_active_end = 3,
    }).getStartupFrames());
    try testing.expectEqual(model.U32ActualMinMax{ .actual = 2, .min = null, .max = 3 }, (Player{
        .move_active_start = null,
        .move_connected_frame = 2,
        .move_active_end = 3,
    }).getStartupFrames());
    try testing.expectEqual(model.U32ActualMinMax{ .actual = null, .min = 1, .max = 3 }, (Player{
        .move_active_start = 1,
        .move_connected_frame = null,
        .move_active_end = 3,
    }).getStartupFrames());
    try testing.expectEqual(model.U32ActualMinMax{ .actual = 2, .min = 1, .max = null }, (Player{
        .move_active_start = 1,
        .move_connected_frame = 2,
        .move_active_end = null,
    }).getStartupFrames());
}

test "Player.getActiveFrames should return correct value" {
    try testing.expectEqual(model.U32ActualMax{ .actual = 2, .max = 3 }, (Player{
        .move_active_start = 1,
        .move_connected_frame = 2,
        .move_active_end = 3,
    }).getActiveFrames());
    try testing.expectEqual(model.U32ActualMax{ .actual = null, .max = null }, (Player{
        .move_active_start = null,
        .move_connected_frame = 2,
        .move_active_end = 3,
    }).getActiveFrames());
    try testing.expectEqual(model.U32ActualMax{ .actual = 3, .max = 3 }, (Player{
        .move_active_start = 1,
        .move_connected_frame = null,
        .move_active_end = 3,
    }).getActiveFrames());
    try testing.expectEqual(model.U32ActualMax{ .actual = 2, .max = null }, (Player{
        .move_active_start = 1,
        .move_connected_frame = 2,
        .move_active_end = null,
    }).getActiveFrames());
}

test "Player.getRecoveryFrames should return correct value" {
    try testing.expectEqual(model.U32ActualMinMax{ .actual = 3, .min = 2, .max = 4 }, (Player{
        .move_phase = .recovery,
        .attack_type = .mid,
        .move_active_start = 1,
        .move_connected_frame = 2,
        .move_active_end = 3,
        .animation_frame = 5,
        .animation_to_move_delta = 1,
        .animation_total_frames = 6,
    }).getRecoveryFrames());
    try testing.expectEqual(model.U32ActualMinMax{ .actual = 3, .min = 2, .max = null }, (Player{
        .move_phase = .recovery,
        .attack_type = .mid,
        .move_active_start = null,
        .move_connected_frame = 2,
        .move_active_end = 3,
        .animation_frame = 5,
        .animation_to_move_delta = 1,
        .animation_total_frames = 6,
    }).getRecoveryFrames());
    try testing.expectEqual(model.U32ActualMinMax{ .actual = 2, .min = 2, .max = 4 }, (Player{
        .move_phase = .recovery,
        .attack_type = .mid,
        .move_active_start = 1,
        .move_connected_frame = null,
        .move_active_end = 3,
        .animation_frame = 5,
        .animation_to_move_delta = 1,
        .animation_total_frames = 6,
    }).getRecoveryFrames());
    try testing.expectEqual(model.U32ActualMinMax{ .actual = 3, .min = null, .max = 4 }, (Player{
        .move_phase = .recovery,
        .attack_type = .mid,
        .move_active_start = 1,
        .move_connected_frame = 2,
        .move_active_end = null,
        .animation_frame = 5,
        .animation_to_move_delta = 1,
        .animation_total_frames = 6,
    }).getRecoveryFrames());
    try testing.expectEqual(model.U32ActualMinMax{ .actual = null, .min = null, .max = null }, (Player{
        .move_phase = .recovery,
        .attack_type = .mid,
        .move_active_start = 1,
        .move_connected_frame = 2,
        .move_active_end = 3,
        .animation_frame = 5,
        .animation_to_move_delta = 1,
        .animation_total_frames = null,
    }).getRecoveryFrames());
    try testing.expectEqual(model.U32ActualMinMax{ .actual = 5, .min = 5, .max = 5 }, (Player{
        .move_phase = .recovery,
        .attack_type = .not_attack,
        .move_active_start = null,
        .move_connected_frame = null,
        .move_active_end = null,
        .animation_frame = 5,
        .animation_to_move_delta = 1,
        .animation_total_frames = 6,
    }).getRecoveryFrames());
}

test "Player.getTotalFrames should return correct value" {
    try testing.expectEqual(4, (Player{
        .animation_to_move_delta = 1,
        .animation_total_frames = 5,
    }).getTotalFrames());
    try testing.expectEqual(null, (Player{
        .animation_to_move_delta = null,
        .animation_total_frames = 5,
    }).getTotalFrames());
    try testing.expectEqual(null, (Player{
        .animation_to_move_delta = 1,
        .animation_total_frames = null,
    }).getTotalFrames());
}

test "Player.getFrameAdvantage should return correct value" {
    const player_1 = Player{
        .move_phase = .recovery,
        .attack_type = .mid,
        .move_active_start = 1,
        .move_connected_frame = 2,
        .move_active_end = 3,
        .animation_frame = 5,
        .animation_to_move_delta = 1,
        .animation_total_frames = 6,
    };
    const player_2 = Player{
        .move_phase = .recovery,
        .attack_type = .not_attack,
        .move_active_start = null,
        .move_connected_frame = null,
        .move_active_end = null,
        .animation_frame = 3,
        .animation_to_move_delta = 1,
        .animation_total_frames = 6,
    };
    try testing.expectEqual(
        model.I32ActualMinMax{ .actual = 2, .min = 1, .max = 3 },
        player_1.getFrameAdvantage(&player_2),
    );
    try testing.expectEqual(
        model.I32ActualMinMax{ .actual = -2, .min = -3, .max = -1 },
        player_2.getFrameAdvantage(&player_1),
    );
}

test "Player.getDistanceTo should return correct value" {
    const player_1 = Player{
        .root_position = .fromArray(.{ -5, 0, 0 }),
        .hurt_cylinders = .init(.{
            .left_ankle = .{ .cylinder = .{ .center = .fromArray(.{ -5, 0, 0 }), .radius = 1, .half_height = 1 } },
            .right_ankle = .{ .cylinder = .{ .center = .fromArray(.{ -5, 0, 0 }), .radius = 1, .half_height = 1 } },
            .left_hand = .{ .cylinder = .{ .center = .fromArray(.{ -5, 0, 0 }), .radius = 1, .half_height = 1 } },
            .right_hand = .{ .cylinder = .{ .center = .fromArray(.{ -6, 1, 0 }), .radius = 3, .half_height = 1 } },
            .left_knee = .{ .cylinder = .{ .center = .fromArray(.{ -5, 0, 0 }), .radius = 1, .half_height = 1 } },
            .right_knee = .{ .cylinder = .{ .center = .fromArray(.{ -5, 0, 0 }), .radius = 1, .half_height = 1 } },
            .left_elbow = .{ .cylinder = .{ .center = .fromArray(.{ -5, 0, 0 }), .radius = 1, .half_height = 1 } },
            .right_elbow = .{ .cylinder = .{ .center = .fromArray(.{ -5, 0, 0 }), .radius = 1, .half_height = 1 } },
            .head = .{ .cylinder = .{ .center = .fromArray(.{ -5, 0, 0 }), .radius = 1, .half_height = 1 } },
            .left_shoulder = .{ .cylinder = .{ .center = .fromArray(.{ -5, 0, 0 }), .radius = 1, .half_height = 1 } },
            .right_shoulder = .{ .cylinder = .{ .center = .fromArray(.{ -5, 0, 0 }), .radius = 1, .half_height = 1 } },
            .upper_torso = .{ .cylinder = .{ .center = .fromArray(.{ -5, 0, 0 }), .radius = 1, .half_height = 1 } },
            .left_pelvis = .{ .cylinder = .{ .center = .fromArray(.{ -5, 0, 0 }), .radius = 1, .half_height = 1 } },
            .right_pelvis = .{ .cylinder = .{ .center = .fromArray(.{ -5, 0, 0 }), .radius = 1, .half_height = 1 } },
        }),
    };
    const player_2 = Player{
        .root_position = .fromArray(.{ 5, 0, 0 }),
        .hurt_cylinders = .init(.{
            .left_ankle = .{ .cylinder = .{ .center = .fromArray(.{ 5, 0, 0 }), .radius = 1, .half_height = 1 } },
            .right_ankle = .{ .cylinder = .{ .center = .fromArray(.{ 5, 0, 0 }), .radius = 1, .half_height = 1 } },
            .left_hand = .{ .cylinder = .{ .center = .fromArray(.{ 6, 1, 0 }), .radius = 3, .half_height = 1 } },
            .right_hand = .{ .cylinder = .{ .center = .fromArray(.{ 5, 0, 0 }), .radius = 1, .half_height = 1 } },
            .left_knee = .{ .cylinder = .{ .center = .fromArray(.{ 5, 0, 0 }), .radius = 1, .half_height = 1 } },
            .right_knee = .{ .cylinder = .{ .center = .fromArray(.{ 5, 0, 0 }), .radius = 1, .half_height = 1 } },
            .left_elbow = .{ .cylinder = .{ .center = .fromArray(.{ 5, 0, 0 }), .radius = 1, .half_height = 1 } },
            .right_elbow = .{ .cylinder = .{ .center = .fromArray(.{ 5, 0, 0 }), .radius = 1, .half_height = 1 } },
            .head = .{ .cylinder = .{ .center = .fromArray(.{ 5, 0, 0 }), .radius = 1, .half_height = 1 } },
            .left_shoulder = .{ .cylinder = .{ .center = .fromArray(.{ 5, 0, 0 }), .radius = 1, .half_height = 1 } },
            .right_shoulder = .{ .cylinder = .{ .center = .fromArray(.{ 5, 0, 0 }), .radius = 1, .half_height = 1 } },
            .upper_torso = .{ .cylinder = .{ .center = .fromArray(.{ 5, 0, 0 }), .radius = 1, .half_height = 1 } },
            .left_pelvis = .{ .cylinder = .{ .center = .fromArray(.{ 5, 0, 0 }), .radius = 1, .half_height = 1 } },
            .right_pelvis = .{ .cylinder = .{ .center = .fromArray(.{ 5, 0, 0 }), .radius = 1, .half_height = 1 } },
        }),
    };
    try testing.expectEqual(6.0, player_1.getDistanceTo(&player_2));
    try testing.expectEqual(6.0, player_2.getDistanceTo(&player_1));
    var player_3 = player_1;
    player_3.hurt_cylinders = null;
    var player_4 = player_2;
    player_4.hurt_cylinders = null;
    try testing.expectEqual(null, player_2.getDistanceTo(&player_3));
    try testing.expectEqual(null, player_3.getDistanceTo(&player_2));
    try testing.expectEqual(null, player_1.getDistanceTo(&player_4));
    try testing.expectEqual(null, player_4.getDistanceTo(&player_1));
}

test "Player.getCentroidDistanceTo should return correct value" {
    const player_1 = Player{ .root_position = .fromArray(.{ -3, 0, 5 }) };
    const player_2 = Player{ .root_position = .fromArray(.{ 1, 3, -2 }) };
    try testing.expect(player_1.getCentroidDistanceTo(&player_2) != null);
    try testing.expect(player_2.getCentroidDistanceTo(&player_1) != null);
    try testing.expectApproxEqAbs(5, player_1.getCentroidDistanceTo(&player_2).?, 0.00001);
    try testing.expectApproxEqAbs(5, player_2.getCentroidDistanceTo(&player_1).?, 0.00001);
    try testing.expectEqual(null, player_1.getCentroidDistanceTo(&Player{}));
    try testing.expectEqual(null, (Player{}).getCentroidDistanceTo(&player_2));
}

test "Player.getFixedTurnTarget should return correct value" {
    const player_1 = Player{
        .body_rotation = 0.25 * std.math.pi,
        .fixed_turn = .{ .ongoing = .{ .speed = 0.05 * std.math.pi, .remaining_frames = 10 } },
    };
    const player_2 = Player{
        .body_rotation = 0.75 * std.math.pi,
        .fixed_turn = .{ .ongoing = .{ .speed = 0.1 * std.math.pi, .remaining_frames = 2.5 } },
    };
    try testing.expectApproxEqAbs(0.75 * std.math.pi, player_1.getFixedTurnTarget().?, 0.0001);
    try testing.expectApproxEqAbs(-std.math.pi, player_2.getFixedTurnTarget().?, 0.0001);
    try testing.expectEqual(null, (Player{ .body_rotation = 0, .fixed_turn = .none }).getFixedTurnTarget());
    try testing.expectEqual(null, (Player{ .body_rotation = 0 }).getFixedTurnTarget());
    try testing.expectEqual(null, (Player{ .fixed_turn = player_1.fixed_turn }).getFixedTurnTarget());
}

test "Player.getFixedTurnEffect should return correct value" {
    const ongoing = model.FixedTurn{ .ongoing = .{ .speed = 0.1, .remaining_frames = 10 } };
    const player = Player{
        .root_position = .fromArray(.{ 0, 0, 0 }),
        .realignment = .gradual_front_or_back_8_with_movement_far,
        .fixed_turn = ongoing,
    };
    const near_opponent = Player{ .root_position = .fromArray(.{ 60, 80, 0 }) };
    const far_opponent = Player{ .root_position = .fromArray(.{ 90, 120, 0 }) };
    try testing.expectEqual(.sole, player.getFixedTurnEffect(&near_opponent));
    try testing.expectEqual(.overridden, player.getFixedTurnEffect(&far_opponent));
    try testing.expectEqual(null, player.getFixedTurnEffect(&Player{}));
    try testing.expectEqual(.combined, (Player{ .realignment = .homing, .fixed_turn = ongoing }).getFixedTurnEffect(&Player{}));
    try testing.expectEqual(.none, (Player{ .fixed_turn = .none }).getFixedTurnEffect(&Player{}));
    try testing.expectEqual(null, (Player{ .realignment = .homing }).getFixedTurnEffect(&far_opponent));
}

test "Player.getAngleToBody should return correct value" {
    const player_1 = Player{
        .root_position = .fromArray(.{ 0, 0, 0 }),
        .body_rotation = 0,
    };
    const player_2 = Player{
        .root_position = .fromArray(.{ 1, 0, 0 }),
        .body_rotation = -std.math.pi,
    };
    const player_3 = Player{
        .root_position = .fromArray(.{ 0, 1, 0 }),
        .body_rotation = -std.math.pi,
    };
    const player_4 = Player{
        .root_position = .fromArray(.{ 1, 1, 0 }),
        .body_rotation = null,
    };

    try testing.expect(player_2.getAngleToBody(&player_1) != null);
    try testing.expect(player_3.getAngleToBody(&player_1) != null);
    try testing.expect(player_4.getAngleToBody(&player_1) != null);
    try testing.expectApproxEqAbs(0.0, player_2.getAngleToBody(&player_1).?, 0.000001);
    try testing.expectApproxEqAbs(-0.5 * std.math.pi, player_3.getAngleToBody(&player_1).?, 0.000001);
    try testing.expectApproxEqAbs(-0.25 * std.math.pi, player_4.getAngleToBody(&player_1).?, 0.000001);

    try testing.expect(player_1.getAngleToBody(&player_2) != null);
    try testing.expect(player_3.getAngleToBody(&player_2) != null);
    try testing.expect(player_4.getAngleToBody(&player_2) != null);
    try testing.expectApproxEqAbs(0.0, player_1.getAngleToBody(&player_2).?, 0.000001);
    try testing.expectApproxEqAbs(0.25 * std.math.pi, player_3.getAngleToBody(&player_2).?, 0.000001);
    try testing.expectApproxEqAbs(0.5 * std.math.pi, player_4.getAngleToBody(&player_2).?, 0.000001);

    try testing.expect(player_1.getAngleToBody(&player_3) != null);
    try testing.expect(player_2.getAngleToBody(&player_3) != null);
    try testing.expect(player_4.getAngleToBody(&player_3) != null);
    try testing.expectApproxEqAbs(-0.5 * std.math.pi, player_1.getAngleToBody(&player_3).?, 0.000001);
    try testing.expectApproxEqAbs(-0.75 * std.math.pi, player_2.getAngleToBody(&player_3).?, 0.000001);
    try testing.expectApproxEqAbs(-std.math.pi, player_4.getAngleToBody(&player_3).?, 0.000001);

    try testing.expectEqual(null, player_1.getAngleToBody(&player_4));
    try testing.expectEqual(null, player_2.getAngleToBody(&player_4));
    try testing.expectEqual(null, player_3.getAngleToBody(&player_4));
}

test "Player.getAngleToMovement should return correct value" {
    const player_1 = Player{
        .root_position = .fromArray(.{ 0, 0, 0 }),
        .body_rotation = 0.1,
        .movement_rotation = 0,
    };
    const player_2 = Player{
        .root_position = .fromArray(.{ 1, 0, 0 }),
        .body_rotation = 0.1,
        .movement_rotation = -std.math.pi,
    };
    const player_3 = Player{
        .root_position = .fromArray(.{ 0, 1, 0 }),
        .body_rotation = 0.1,
        .movement_rotation = -std.math.pi,
    };
    const player_4 = Player{
        .root_position = .fromArray(.{ 1, 1, 0 }),
        .body_rotation = 0.1,
        .movement_rotation = null,
    };

    try testing.expect(player_2.getAngleToMovement(&player_1) != null);
    try testing.expect(player_3.getAngleToMovement(&player_1) != null);
    try testing.expect(player_4.getAngleToMovement(&player_1) != null);
    try testing.expectApproxEqAbs(0.0, player_2.getAngleToMovement(&player_1).?, 0.000001);
    try testing.expectApproxEqAbs(-0.5 * std.math.pi, player_3.getAngleToMovement(&player_1).?, 0.000001);
    try testing.expectApproxEqAbs(-0.25 * std.math.pi, player_4.getAngleToMovement(&player_1).?, 0.000001);

    try testing.expect(player_1.getAngleToMovement(&player_2) != null);
    try testing.expect(player_3.getAngleToMovement(&player_2) != null);
    try testing.expect(player_4.getAngleToMovement(&player_2) != null);
    try testing.expectApproxEqAbs(0.0, player_1.getAngleToMovement(&player_2).?, 0.000001);
    try testing.expectApproxEqAbs(0.25 * std.math.pi, player_3.getAngleToMovement(&player_2).?, 0.000001);
    try testing.expectApproxEqAbs(0.5 * std.math.pi, player_4.getAngleToMovement(&player_2).?, 0.000001);

    try testing.expect(player_1.getAngleToMovement(&player_3) != null);
    try testing.expect(player_2.getAngleToMovement(&player_3) != null);
    try testing.expect(player_4.getAngleToMovement(&player_3) != null);
    try testing.expectApproxEqAbs(-0.5 * std.math.pi, player_1.getAngleToMovement(&player_3).?, 0.000001);
    try testing.expectApproxEqAbs(-0.75 * std.math.pi, player_2.getAngleToMovement(&player_3).?, 0.000001);
    try testing.expectApproxEqAbs(-std.math.pi, player_4.getAngleToMovement(&player_3).?, 0.000001);

    try testing.expectEqual(null, player_1.getAngleToMovement(&player_4));
    try testing.expectEqual(null, player_2.getAngleToMovement(&player_4));
    try testing.expectEqual(null, player_3.getAngleToMovement(&player_4));
}

test "Player.getSpeedTo should return correct value" {
    const previous_player_1 = Player{
        .root_position = .fromArray(.{ 0, 0, 0 }),
        .hurt_cylinders = .initFill(.{ .cylinder = .{ .center = .fromArray(.{ 0, 0, 0 }), .radius = 0, .half_height = 0 } }),
    };
    const previous_player_2 = Player{
        .root_position = .fromArray(.{ 150, 0, 0 }),
        .hurt_cylinders = .initFill(.{ .cylinder = .{ .center = .fromArray(.{ 150, 0, 0 }), .radius = 0, .half_height = 0 } }),
    };
    const player_1 = Player{
        .root_position = .fromArray(.{ 0, 0, 0 }),
        .hurt_cylinders = .initFill(.{ .cylinder = .{ .center = .fromArray(.{ 0, 0, 0 }), .radius = 0, .half_height = 0 } }),
    };
    const player_2 = Player{
        .root_position = .fromArray(.{ 120, 0, 0 }),
        .hurt_cylinders = .initFill(.{ .cylinder = .{ .center = .fromArray(.{ 120, 0, 0 }), .radius = 0, .half_height = 0 } }),
    };
    try testing.expectEqual(30, player_1.getSpeedTo(&player_2, &previous_player_1, &previous_player_2));
    try testing.expectEqual(30, player_2.getSpeedTo(&player_1, &previous_player_2, &previous_player_1));
    try testing.expectEqual(-30, previous_player_1.getSpeedTo(&previous_player_2, &player_1, &player_2));
    try testing.expectEqual(null, player_1.getSpeedTo(&player_2, &Player{}, &previous_player_2));
    try testing.expectEqual(null, player_1.getSpeedTo(&Player{}, &previous_player_1, &previous_player_2));
}

test "Player.getSidewaysSpeedTo should return correct value" {
    const previous_player_1 = Player{ .root_position = .fromArray(.{ 0, 0, 0 }) };
    const previous_player_2 = Player{ .root_position = .fromArray(.{ 100, 9, 0 }) };
    const player_1 = Player{ .root_position = .fromArray(.{ 0, 4, 0 }) };
    const player_2 = Player{ .root_position = .fromArray(.{ 100, 4, 0 }) };
    try testing.expectApproxEqAbs(4, player_1.getSidewaysSpeedTo(&player_2, &previous_player_1).?, 0.0001);
    try testing.expectApproxEqAbs(5, player_2.getSidewaysSpeedTo(&player_1, &previous_player_2).?, 0.0001);
    try testing.expectEqual(null, player_1.getSidewaysSpeedTo(&player_1, &previous_player_1));
    try testing.expectEqual(null, player_1.getSidewaysSpeedTo(&player_2, &Player{}));
    try testing.expectEqual(null, player_1.getSidewaysSpeedTo(&Player{}, &previous_player_1));
}

test "Player.getBodyRotationSpeed should return correct value" {
    const player_1 = Player{ .body_rotation = 0.5 * std.math.pi };
    const previous_player_1 = Player{ .body_rotation = 0.25 * std.math.pi };
    const player_2 = Player{ .body_rotation = -std.math.pi + 0.1 };
    const previous_player_2 = Player{ .body_rotation = std.math.pi - 0.1 };
    try testing.expectApproxEqAbs(0.25 * std.math.pi, player_1.getBodyRotationSpeed(&previous_player_1).?, 0.0001);
    try testing.expectApproxEqAbs(-0.25 * std.math.pi, previous_player_1.getBodyRotationSpeed(&player_1).?, 0.0001);
    try testing.expectApproxEqAbs(0.2, player_2.getBodyRotationSpeed(&previous_player_2).?, 0.0001);
    try testing.expectEqual(null, player_1.getBodyRotationSpeed(&Player{}));
    try testing.expectEqual(null, (Player{}).getBodyRotationSpeed(&previous_player_1));
}

test "Player.getMovementRotationSpeed should return correct value" {
    const player_1 = Player{ .body_rotation = 1, .movement_rotation = 0.5 * std.math.pi };
    const previous_player_1 = Player{ .body_rotation = 1, .movement_rotation = 0.25 * std.math.pi };
    const player_2 = Player{ .movement_rotation = -std.math.pi + 0.1 };
    const previous_player_2 = Player{ .movement_rotation = std.math.pi - 0.1 };
    try testing.expectApproxEqAbs(0.25 * std.math.pi, player_1.getMovementRotationSpeed(&previous_player_1).?, 0.0001);
    try testing.expectApproxEqAbs(-0.25 * std.math.pi, previous_player_1.getMovementRotationSpeed(&player_1).?, 0.0001);
    try testing.expectApproxEqAbs(0.2, player_2.getMovementRotationSpeed(&previous_player_2).?, 0.0001);
    try testing.expectEqual(null, player_1.getMovementRotationSpeed(&Player{}));
    try testing.expectEqual(null, (Player{}).getMovementRotationSpeed(&previous_player_1));
}

test "Player.getAngleToWall should return correct value" {
    const walls = [_]model.Wall{
        .{ .edge_1 = .fromArray(.{ -1, 1.5 }), .edge_2_index = 1 },
        .{ .edge_1 = .fromArray(.{ -1, -1.5 }), .edge_2_index = 0 },
    };
    const player = Player{ .root_position = .fromArray(.{ 0, 0, 0 }) };
    const opponent_1 = Player{ .root_position = .fromArray(.{ 2, 0, 0 }) };
    const opponent_2 = Player{ .root_position = .fromArray(.{ 2, 2, 0 }) };
    const opponent_3 = Player{ .root_position = .fromArray(.{ 2, -2, 0 }) };
    const opponent_4 = Player{ .root_position = .fromArray(.{ 2, 4, 0 }) };
    const opponent_5 = Player{ .root_position = .fromArray(.{ 2, -4, 0 }) };

    try testing.expect(player.getAngleToWall(&opponent_1, &walls) != null);
    try testing.expect(player.getAngleToWall(&opponent_2, &walls) != null);
    try testing.expect(player.getAngleToWall(&opponent_3, &walls) != null);
    try testing.expectApproxEqAbs(0, player.getAngleToWall(&opponent_1, &walls).?, 0.00001);
    try testing.expectApproxEqAbs(0.25 * std.math.pi, player.getAngleToWall(&opponent_2, &walls).?, 0.00001);
    try testing.expectApproxEqAbs(-0.25 * std.math.pi, player.getAngleToWall(&opponent_3, &walls).?, 0.00001);

    try testing.expectEqual(null, player.getAngleToWall(&opponent_4, &walls));
    try testing.expectEqual(null, player.getAngleToWall(&opponent_5, &walls));
    try testing.expectEqual(null, opponent_1.getAngleToWall(&player, &walls));
}

test "Player.getDistanceToWall should return correct value" {
    const walls = [_]model.Wall{
        .{ .edge_1 = .fromArray(.{ -10, -100 }), .edge_2_index = 1 },
        .{ .edge_1 = .fromArray(.{ -10, 100 }), .edge_2_index = 0 },
    };
    const collider = struct {
        fn call(x: f32, y: f32, radius: f32) model.WallCollider {
            return .{ .center = .fromArray(.{ x, y, 0 }), .radius = radius };
        }
    }.call;
    const player = Player{
        .root_position = .fromArray(.{ 0, 0, 0 }),
        .wall_colliders = .init(.{
            .lower_torso = collider(0, 0, 1),
            .left_ankle = collider(0, 0, 1),
            .right_ankle = collider(0, 0, 1),
            .left_hand = collider(-5, 0, 2),
            .right_hand = collider(-8, 150, 1),
            .neck = collider(0, 0, 1),
        }),
    };
    const opponent_behind_player = Player{
        .root_position = .fromArray(.{ 10, 0, 0 }),
    };
    const opponent_between_player_and_wall = Player{
        .root_position = .fromArray(.{ -5, 0, 0 }),
    };
    const player_without_wall_colliders = Player{
        .root_position = .fromArray(.{ 0, 0, 0 }),
    };

    try testing.expectApproxEqAbs(3, player.getDistanceToWall(&opponent_behind_player, &walls).?, 0.00001);
    try testing.expectEqual(null, player.getDistanceToWall(&opponent_between_player_and_wall, &walls));
    try testing.expectEqual(
        null,
        player_without_wall_colliders.getDistanceToWall(&opponent_behind_player, &walls),
    );
}

test "Player.getCentroidDistanceToWall should return correct value" {
    const walls = [_]model.Wall{
        .{ .edge_1 = .fromArray(.{ -1, 0.5 }), .edge_2_index = 1 },
        .{ .edge_1 = .fromArray(.{ -1, -2.5 }), .edge_2_index = 0 },
    };
    const player = Player{ .root_position = .fromArray(.{ 0, 0, 0 }) };
    const opponent_1 = Player{ .root_position = .fromArray(.{ 2, 0, 0 }) };
    const opponent_2 = Player{ .root_position = .fromArray(.{ 2, 2, 0 }) };
    const opponent_3 = Player{ .root_position = .fromArray(.{ 2, 4, 0 }) };
    const opponent_4 = Player{ .root_position = .fromArray(.{ 2, 6, 0 }) };

    try testing.expect(player.getCentroidDistanceToWall(&opponent_1, &walls) != null);
    try testing.expect(player.getCentroidDistanceToWall(&opponent_2, &walls) != null);
    try testing.expect(player.getCentroidDistanceToWall(&opponent_3, &walls) != null);
    try testing.expectApproxEqAbs(1.0, player.getCentroidDistanceToWall(&opponent_1, &walls).?, 0.00001);
    try testing.expectApproxEqAbs(std.math.sqrt(2.0), player.getCentroidDistanceToWall(&opponent_2, &walls).?, 0.00001);
    try testing.expectApproxEqAbs(std.math.sqrt(5.0), player.getCentroidDistanceToWall(&opponent_3, &walls).?, 0.00001);

    try testing.expectEqual(null, player.getCentroidDistanceToWall(&opponent_4, &walls));
    try testing.expectEqual(null, opponent_1.getCentroidDistanceToWall(&player, &walls));
}

test "Player.getHurtCylindersHeight should return correct value" {
    const player = Player{
        .hurt_cylinders = .init(.{
            .left_ankle = .{ .cylinder = .{ .center = .fromArray(.{ 1, 14, -7 }), .radius = 1, .half_height = 1 } },
            .right_ankle = .{ .cylinder = .{ .center = .fromArray(.{ 2, 13, -6 }), .radius = 2, .half_height = 3 } },
            .left_hand = .{ .cylinder = .{ .center = .fromArray(.{ 3, 12, -5 }), .radius = 3, .half_height = 1 } },
            .right_hand = .{ .cylinder = .{ .center = .fromArray(.{ 4, 11, -4 }), .radius = 4, .half_height = 1 } },
            .left_knee = .{ .cylinder = .{ .center = .fromArray(.{ 5, 10, -3 }), .radius = 5, .half_height = 1 } },
            .right_knee = .{ .cylinder = .{ .center = .fromArray(.{ 6, 9, -2 }), .radius = 6, .half_height = 1 } },
            .left_elbow = .{ .cylinder = .{ .center = .fromArray(.{ 7, 8, -1 }), .radius = 7, .half_height = 1 } },
            .right_elbow = .{ .cylinder = .{ .center = .fromArray(.{ 8, 7, 0 }), .radius = 8, .half_height = 1 } },
            .head = .{ .cylinder = .{ .center = .fromArray(.{ 9, 6, 1 }), .radius = 9, .half_height = 1 } },
            .left_shoulder = .{ .cylinder = .{ .center = .fromArray(.{ 10, 5, 2 }), .radius = 10, .half_height = 1 } },
            .right_shoulder = .{ .cylinder = .{ .center = .fromArray(.{ 11, 4, 3 }), .radius = 11, .half_height = 1 } },
            .upper_torso = .{ .cylinder = .{ .center = .fromArray(.{ 12, 3, 4 }), .radius = 12, .half_height = 1 } },
            .left_pelvis = .{ .cylinder = .{ .center = .fromArray(.{ 13, 2, 5 }), .radius = 13, .half_height = 3 } },
            .right_pelvis = .{ .cylinder = .{ .center = .fromArray(.{ 14, 1, 6 }), .radius = 14, .half_height = 1 } },
        }),
    };
    try testing.expectEqual(model.F32MinMax{ .min = 0, .max = 8 }, player.getHurtCylindersHeight(0));
    try testing.expectEqual(model.F32MinMax{ .min = 1, .max = 18 }, player.getHurtCylindersHeight(-10));
    try testing.expectEqual(model.F32MinMax{ .min = 0, .max = 0 }, player.getHurtCylindersHeight(10));
    try testing.expectEqual(model.F32MinMax{ .min = null, .max = null }, player.getHurtCylindersHeight(null));
}

test "Player.getHitLinesHeight should return correct value" {
    const player = Player{
        .hit_lines = .{
            .buffer = .{
                .{
                    .line = .{ .point_1 = .fromArray(.{ 1, 2, 3 }), .point_2 = .fromArray(.{ 4, 5, 6 }) },
                    .radius = 100,
                    .half_height = 1,
                },
                .{ .line = .{ .point_1 = .fromArray(.{ 7, 8, 9 }), .point_2 = .fromArray(.{ 10, 11, 12 }) } },
                .{ .line = .{ .point_1 = .fromArray(.{ 13, 14, 15 }), .point_2 = .fromArray(.{ 16, 17, 18 }) } },
                .{
                    .line = .{ .point_1 = .fromArray(.{ 19, 20, 21 }), .point_2 = .fromArray(.{ 22, 23, 24 }) },
                    .half_height = 3,
                },
                .{ .line = .{ .point_1 = .fromArray(.{ 25, 26, 27 }), .point_2 = .fromArray(.{ 28, 29, 30 }) } },
                .{ .line = .{ .point_1 = .fromArray(.{ 31, 32, 33 }), .point_2 = .fromArray(.{ 34, 35, 36 }) } },
                .{ .line = .{ .point_1 = .fromArray(.{ 37, 38, 39 }), .point_2 = .fromArray(.{ 40, 41, 42 }) } },
                .{
                    .line = .{ .point_1 = .fromArray(.{ 43, 44, 45 }), .point_2 = .fromArray(.{ 46, 47, 48 }) },
                    .radius = 100,
                    .half_height = 2,
                },
            },
            .len = 8,
        },
    };
    try testing.expectEqual(model.F32MinMax{ .min = 2, .max = 50 }, player.getHitLinesHeight(0));
    try testing.expectEqual(model.F32MinMax{ .min = 12, .max = 60 }, player.getHitLinesHeight(-10));
    try testing.expectEqual(model.F32MinMax{ .min = 0, .max = 40 }, player.getHitLinesHeight(10));
    try testing.expectEqual(model.F32MinMax{ .min = 0, .max = 0 }, player.getHitLinesHeight(50));
    try testing.expectEqual(model.F32MinMax{ .min = null, .max = null }, player.getHitLinesHeight(null));
    const no_lines_player = Player{ .hit_lines = .{ .buffer = undefined, .len = 0 } };
    try testing.expectEqual(model.F32MinMax{ .min = null, .max = null }, no_lines_player.getHitLinesHeight(0));
}

test "Player.getProjectilesHeight should return correct value" {
    const player = Player{
        .projectiles = .fromArray(.{
            model.Projectile{ .shape = .{ .line = .{
                .line = .{ .point_1 = .fromArray(.{ 1, 2, 6 }), .point_2 = .fromArray(.{ 4, 5, 3 }) },
                .radius = 100,
                .half_height = 1,
            } } },
            model.Projectile{ .shape = .{ .sphere = .{ .center = .fromArray(.{ 7, 8, 10 }), .radius = 2 } } },
            model.Projectile{ .shape = .{ .cylinder = .{
                .center = .fromArray(.{ 9, 10, 20 }),
                .radius = 100,
                .half_height = 3,
            } } },
            model.Projectile{ .shape = .{ .box = .{
                .center = .fromArray(.{ 11, 12, 30 }),
                .half_size = .fromArray(.{ 100, 100, 4 }),
                .rotation = 0,
            } } },
        }),
    };
    try testing.expectEqual(model.F32MinMax{ .min = 2, .max = 34 }, player.getProjectilesHeight(0));
    try testing.expectEqual(model.F32MinMax{ .min = 12, .max = 44 }, player.getProjectilesHeight(-10));
    try testing.expectEqual(model.F32MinMax{ .min = 0, .max = 24 }, player.getProjectilesHeight(10));
    try testing.expectEqual(model.F32MinMax{ .min = 0, .max = 0 }, player.getProjectilesHeight(40));
    try testing.expectEqual(model.F32MinMax{ .min = null, .max = null }, player.getProjectilesHeight(null));
    const no_projectiles_player = Player{ .projectiles = .empty };
    try testing.expectEqual(model.F32MinMax{ .min = null, .max = null }, no_projectiles_player.getProjectilesHeight(0));
}

test "Player.getAttackHeight should return correct value" {
    const player = Player{ .min_attack_z = 1, .max_attack_z = 3 };
    try testing.expectEqual(model.F32MinMax{ .min = 1, .max = 3 }, player.getAttackHeight(0));
    try testing.expectEqual(model.F32MinMax{ .min = 11, .max = 13 }, player.getAttackHeight(-10));
    try testing.expectEqual(model.F32MinMax{ .min = 0, .max = 1 }, player.getAttackHeight(2));
    try testing.expectEqual(model.F32MinMax{ .min = 0, .max = 0 }, player.getAttackHeight(10));
    try testing.expectEqual(model.F32MinMax{ .min = null, .max = null }, player.getAttackHeight(null));
    const no_lines_player = Player{ .min_attack_z = null, .max_attack_z = null };
    try testing.expectEqual(model.F32MinMax{ .min = null, .max = null }, no_lines_player.getAttackHeight(0));
}
