const std = @import("std");

pub const Realignment = enum(u6) {
    none = 0,
    face_movement = 1,
    post_active = 2,
    finished = 3,
    standard = 4,
    standard_with_movement = 5,
    standard_half = 6,
    standard_back = 7,
    standard_half_back = 8,
    slow = 9,
    slow_plus = 10,
    gradual_front_or_back_5 = 11,
    gradual_front_or_back_10 = 12,
    gradual_12 = 13,
    gradual_front_or_back_8_with_movement_far = 14,
    homing_front_or_back_with_movement = 15,
    homing = 16,
    arc_front_or_back_25 = 17,
    proportional_1_40th = 18,
    proportional_1_30th = 19,
    proportional_1_20th = 20,
    proportional_1_10th = 21,
    proportional_1_5th = 22,
    proportional_by_distance = 23,
    proportional_offset_1_40th = 24,
    proportional_offset_1_30th = 25,
    proportional_offset_1_20th = 26,
    proportional_offset_1_10th = 27,
    proportional_offset_1_5th = 28,
    proportional_offset_by_distance = 29,
    one_sided_left = 30,
    one_sided_right = 31,
    capped_3_tracks_side_movement = 32,
    capped_4_tracks_side_movement = 33,
    capped_7_tracks_side_movement = 34,
    capped_14_tracks_side_movement = 35,
    capped_23_tracks_side_movement = 36,
    capped_3 = 37,
    capped_4 = 38,
    capped_7 = 39,
    capped_14 = 40,
    capped_23 = 41,
    capped_3_with_movement_tracks_side_movement = 42,
    capped_4_with_movement_tracks_side_movement = 43,
    capped_7_with_movement_tracks_side_movement = 44,
    capped_14_with_movement_tracks_side_movement = 45,
    capped_23_with_movement_tracks_side_movement = 46,
    capped_3_with_movement = 47,
    capped_4_with_movement = 48,
    capped_7_with_movement = 49,
    capped_14_with_movement = 50,
    capped_23_with_movement = 51,
    face_world_origin = 52,

    const Self = @This();

    pub fn getFamily(self: Self) RealignmentFamily {
        return switch (self) {
            .none => .none,
            .face_movement => .face_movement,
            .post_active => .post_active,
            .finished => .finished,
            .standard,
            .standard_with_movement,
            .standard_half,
            .standard_back,
            .standard_half_back,
            => .standard,
            .slow, .slow_plus => .slow,
            .gradual_front_or_back_5,
            .gradual_front_or_back_10,
            .gradual_12,
            .gradual_front_or_back_8_with_movement_far,
            => .gradual,
            .homing_front_or_back_with_movement, .homing => .homing,
            .arc_front_or_back_25 => .arc,
            .proportional_1_40th,
            .proportional_1_30th,
            .proportional_1_20th,
            .proportional_1_10th,
            .proportional_1_5th,
            .proportional_by_distance,
            .proportional_offset_1_40th,
            .proportional_offset_1_30th,
            .proportional_offset_1_20th,
            .proportional_offset_1_10th,
            .proportional_offset_1_5th,
            .proportional_offset_by_distance,
            => .proportional,
            .one_sided_left, .one_sided_right => .one_sided,
            .capped_3_tracks_side_movement,
            .capped_4_tracks_side_movement,
            .capped_7_tracks_side_movement,
            .capped_14_tracks_side_movement,
            .capped_23_tracks_side_movement,
            .capped_3,
            .capped_4,
            .capped_7,
            .capped_14,
            .capped_23,
            .capped_3_with_movement_tracks_side_movement,
            .capped_4_with_movement_tracks_side_movement,
            .capped_7_with_movement_tracks_side_movement,
            .capped_14_with_movement_tracks_side_movement,
            .capped_23_with_movement_tracks_side_movement,
            .capped_3_with_movement,
            .capped_4_with_movement,
            .capped_7_with_movement,
            .capped_14_with_movement,
            .capped_23_with_movement,
            => .capped,
            .face_world_origin => .face_world_origin,
        };
    }

    pub fn getTarget(self: Self) RealignmentTarget {
        return switch (self) {
            .none, .finished => .none,
            .face_movement => .movement,
            .post_active,
            .standard,
            .standard_with_movement,
            .standard_half,
            .standard_back,
            .standard_half_back,
            .slow,
            .slow_plus,
            .gradual_front_or_back_5,
            .gradual_front_or_back_10,
            .gradual_12,
            .gradual_front_or_back_8_with_movement_far,
            .homing_front_or_back_with_movement,
            .homing,
            .arc_front_or_back_25,
            .proportional_1_40th,
            .proportional_1_30th,
            .proportional_1_20th,
            .proportional_1_10th,
            .proportional_1_5th,
            .proportional_by_distance,
            .proportional_offset_1_40th,
            .proportional_offset_1_30th,
            .proportional_offset_1_20th,
            .proportional_offset_1_10th,
            .proportional_offset_1_5th,
            .proportional_offset_by_distance,
            .one_sided_left,
            .one_sided_right,
            .capped_3_tracks_side_movement,
            .capped_4_tracks_side_movement,
            .capped_7_tracks_side_movement,
            .capped_14_tracks_side_movement,
            .capped_23_tracks_side_movement,
            .capped_3,
            .capped_4,
            .capped_7,
            .capped_14,
            .capped_23,
            .capped_3_with_movement_tracks_side_movement,
            .capped_4_with_movement_tracks_side_movement,
            .capped_7_with_movement_tracks_side_movement,
            .capped_14_with_movement_tracks_side_movement,
            .capped_23_with_movement_tracks_side_movement,
            .capped_3_with_movement,
            .capped_4_with_movement,
            .capped_7_with_movement,
            .capped_14_with_movement,
            .capped_23_with_movement,
            => .opponent,
            .face_world_origin => .world_origin,
        };
    }

    pub fn getTargetOffset(self: Self) f32 {
        return switch (self) {
            .proportional_offset_1_40th,
            .proportional_offset_1_30th,
            .proportional_offset_1_20th,
            .proportional_offset_1_10th,
            .proportional_offset_1_5th,
            .proportional_offset_by_distance,
            => std.math.degreesToRadians(10),
            .none,
            .face_movement,
            .post_active,
            .finished,
            .standard,
            .standard_with_movement,
            .standard_half,
            .standard_back,
            .standard_half_back,
            .slow,
            .slow_plus,
            .gradual_front_or_back_5,
            .gradual_front_or_back_10,
            .gradual_12,
            .gradual_front_or_back_8_with_movement_far,
            .homing_front_or_back_with_movement,
            .homing,
            .arc_front_or_back_25,
            .proportional_1_40th,
            .proportional_1_30th,
            .proportional_1_20th,
            .proportional_1_10th,
            .proportional_1_5th,
            .proportional_by_distance,
            .one_sided_left,
            .one_sided_right,
            .capped_3_tracks_side_movement,
            .capped_4_tracks_side_movement,
            .capped_7_tracks_side_movement,
            .capped_14_tracks_side_movement,
            .capped_23_tracks_side_movement,
            .capped_3,
            .capped_4,
            .capped_7,
            .capped_14,
            .capped_23,
            .capped_3_with_movement_tracks_side_movement,
            .capped_4_with_movement_tracks_side_movement,
            .capped_7_with_movement_tracks_side_movement,
            .capped_14_with_movement_tracks_side_movement,
            .capped_23_with_movement_tracks_side_movement,
            .capped_3_with_movement,
            .capped_4_with_movement,
            .capped_7_with_movement,
            .capped_14_with_movement,
            .capped_23_with_movement,
            .face_world_origin,
            => 0,
        };
    }

    pub fn getFacing(self: Self) RealignmentFacing {
        return switch (self) {
            .none, .finished => .none,
            .face_movement,
            .standard,
            .standard_with_movement,
            .standard_half,
            .slow,
            .slow_plus,
            .gradual_12,
            .homing,
            .proportional_1_40th,
            .proportional_1_30th,
            .proportional_1_20th,
            .proportional_1_10th,
            .proportional_1_5th,
            .proportional_by_distance,
            .proportional_offset_1_40th,
            .proportional_offset_1_30th,
            .proportional_offset_1_20th,
            .proportional_offset_1_10th,
            .proportional_offset_1_5th,
            .proportional_offset_by_distance,
            .one_sided_left,
            .one_sided_right,
            .capped_3_tracks_side_movement,
            .capped_4_tracks_side_movement,
            .capped_7_tracks_side_movement,
            .capped_14_tracks_side_movement,
            .capped_23_tracks_side_movement,
            .capped_3,
            .capped_4,
            .capped_7,
            .capped_14,
            .capped_23,
            .capped_3_with_movement_tracks_side_movement,
            .capped_4_with_movement_tracks_side_movement,
            .capped_7_with_movement_tracks_side_movement,
            .capped_14_with_movement_tracks_side_movement,
            .capped_23_with_movement_tracks_side_movement,
            .capped_3_with_movement,
            .capped_4_with_movement,
            .capped_7_with_movement,
            .capped_14_with_movement,
            .capped_23_with_movement,
            .face_world_origin,
            => .front,
            .standard_back, .standard_half_back => .back,
            .post_active,
            .gradual_front_or_back_5,
            .gradual_front_or_back_10,
            .gradual_front_or_back_8_with_movement_far,
            .homing_front_or_back_with_movement,
            .arc_front_or_back_25,
            => .front_or_back,
        };
    }

    pub fn getTurns(self: Self) RealignmentTurns {
        return switch (self) {
            .none, .finished => .nothing,
            .face_movement,
            .post_active,
            .standard,
            .standard_half,
            .standard_back,
            .standard_half_back,
            .slow,
            .slow_plus,
            .gradual_front_or_back_5,
            .gradual_front_or_back_10,
            .gradual_12,
            .homing,
            .one_sided_left,
            .one_sided_right,
            .capped_3_tracks_side_movement,
            .capped_4_tracks_side_movement,
            .capped_7_tracks_side_movement,
            .capped_14_tracks_side_movement,
            .capped_23_tracks_side_movement,
            .capped_3,
            .capped_4,
            .capped_7,
            .capped_14,
            .capped_23,
            => .body,
            .standard_with_movement,
            .gradual_front_or_back_8_with_movement_far,
            .homing_front_or_back_with_movement,
            .arc_front_or_back_25,
            .proportional_1_40th,
            .proportional_1_30th,
            .proportional_1_20th,
            .proportional_1_10th,
            .proportional_1_5th,
            .proportional_by_distance,
            .proportional_offset_1_40th,
            .proportional_offset_1_30th,
            .proportional_offset_1_20th,
            .proportional_offset_1_10th,
            .proportional_offset_1_5th,
            .proportional_offset_by_distance,
            .capped_3_with_movement_tracks_side_movement,
            .capped_4_with_movement_tracks_side_movement,
            .capped_7_with_movement_tracks_side_movement,
            .capped_14_with_movement_tracks_side_movement,
            .capped_23_with_movement_tracks_side_movement,
            .capped_3_with_movement,
            .capped_4_with_movement,
            .capped_7_with_movement,
            .capped_14_with_movement,
            .capped_23_with_movement,
            .face_world_origin,
            => .body_and_movement,
        };
    }

    pub fn getBudgetLimit(self: Self) ?f32 {
        const degrees: f32 = switch (self) {
            .homing_front_or_back_with_movement, .homing => 180,
            .standard,
            .standard_with_movement,
            .standard_half,
            .standard_back,
            .standard_half_back,
            => 120,
            .slow => 20,
            .slow_plus => 120,
            .one_sided_left, .one_sided_right => 20,
            .capped_3_tracks_side_movement,
            .capped_4_tracks_side_movement,
            .capped_7_tracks_side_movement,
            .capped_14_tracks_side_movement,
            .capped_3,
            .capped_4,
            .capped_7,
            .capped_14,
            .capped_3_with_movement_tracks_side_movement,
            .capped_4_with_movement_tracks_side_movement,
            .capped_7_with_movement_tracks_side_movement,
            .capped_14_with_movement_tracks_side_movement,
            .capped_3_with_movement,
            .capped_4_with_movement,
            .capped_7_with_movement,
            .capped_14_with_movement,
            => 120,
            .capped_23_tracks_side_movement,
            .capped_23,
            .capped_23_with_movement_tracks_side_movement,
            .capped_23_with_movement,
            => 180,
            .none,
            .face_movement,
            .gradual_front_or_back_5,
            .gradual_front_or_back_10,
            .gradual_12,
            .gradual_front_or_back_8_with_movement_far,
            .arc_front_or_back_25,
            .post_active,
            .finished,
            .proportional_1_40th,
            .proportional_1_30th,
            .proportional_1_20th,
            .proportional_1_10th,
            .proportional_1_5th,
            .proportional_by_distance,
            .proportional_offset_1_40th,
            .proportional_offset_1_30th,
            .proportional_offset_1_20th,
            .proportional_offset_1_10th,
            .proportional_offset_1_5th,
            .proportional_offset_by_distance,
            .face_world_origin,
            => return null,
        };
        return std.math.degreesToRadians(degrees);
    }

    pub fn getSpeed(self: Self) RealignmentSpeed {
        const Degrees = struct {
            fn spreadToActive(early_max: f32, late_max: f32, early_ticks: u8, airborne_max: ?f32) RealignmentSpeed {
                return .{ .spread_to_active = .{
                    .early_max = std.math.degreesToRadians(early_max),
                    .late_max = std.math.degreesToRadians(late_max),
                    .early_ticks = early_ticks,
                    .airborne_max = if (airborne_max) |max| std.math.degreesToRadians(max) else null,
                } };
            }

            fn gradual(ramp_frames: ?u8, max: f32) RealignmentSpeed {
                return .{ .gradual = .{ .ramp_frames = ramp_frames, .max = std.math.degreesToRadians(max) } };
            }
        };
        return switch (self) {
            .none, .finished => .none,
            .face_movement => .instant,
            .post_active => .spread_over_recovery,
            .standard,
            .standard_with_movement,
            .standard_back,
            => Degrees.spreadToActive(3, 14, 7, 1),
            .standard_half, .standard_half_back => Degrees.spreadToActive(1.5, 7, 7, 0.5),
            .slow, .one_sided_left, .one_sided_right => Degrees.spreadToActive(2, 3, 7, 1),
            .slow_plus => Degrees.spreadToActive(2, 7, 7, 1),
            .homing_front_or_back_with_movement, .homing => Degrees.spreadToActive(30, 30, 7, null),
            .capped_3_tracks_side_movement,
            .capped_3,
            .capped_3_with_movement_tracks_side_movement,
            .capped_3_with_movement,
            => Degrees.spreadToActive(3, 1.5, 8, 1),
            .capped_4_tracks_side_movement,
            .capped_4,
            .capped_4_with_movement_tracks_side_movement,
            .capped_4_with_movement,
            => Degrees.spreadToActive(4, 2, 8, 1),
            .capped_7_tracks_side_movement,
            .capped_7,
            .capped_7_with_movement_tracks_side_movement,
            .capped_7_with_movement,
            => Degrees.spreadToActive(7, 3.5, 8, 1),
            .capped_14_tracks_side_movement,
            .capped_14,
            .capped_14_with_movement_tracks_side_movement,
            .capped_14_with_movement,
            => Degrees.spreadToActive(14, 7, 8, 1),
            .capped_23_tracks_side_movement,
            .capped_23,
            .capped_23_with_movement_tracks_side_movement,
            .capped_23_with_movement,
            => Degrees.spreadToActive(23, 11.5, 8, 1),
            .gradual_front_or_back_5 => Degrees.gradual(null, 5),
            .gradual_front_or_back_10 => Degrees.gradual(8, 10),
            .gradual_12 => Degrees.gradual(16, 12),
            .gradual_front_or_back_8_with_movement_far => Degrees.gradual(null, 8),
            .proportional_1_40th, .proportional_offset_1_40th => .{ .fraction = 40 },
            .proportional_1_30th, .proportional_offset_1_30th => .{ .fraction = 30 },
            .proportional_1_20th, .proportional_offset_1_20th => .{ .fraction = 20 },
            .proportional_1_10th, .proportional_offset_1_10th => .{ .fraction = 10 },
            .proportional_1_5th,
            .proportional_offset_1_5th,
            .arc_front_or_back_25,
            .face_world_origin,
            => .{ .fraction = 5 },
            .proportional_by_distance, .proportional_offset_by_distance => .fraction_by_distance,
        };
    }

    pub fn getSideMovementReaction(self: Self) RealignmentSideMovementReaction {
        return switch (self) {
            .capped_3_tracks_side_movement,
            .capped_4_tracks_side_movement,
            .capped_7_tracks_side_movement,
            .capped_14_tracks_side_movement,
            .capped_23_tracks_side_movement,
            .capped_3_with_movement_tracks_side_movement,
            .capped_4_with_movement_tracks_side_movement,
            .capped_7_with_movement_tracks_side_movement,
            .capped_14_with_movement_tracks_side_movement,
            .capped_23_with_movement_tracks_side_movement,
            => .fixed_turn,
            .standard,
            .standard_with_movement,
            .standard_half,
            .standard_back,
            .standard_half_back,
            => .early_fixed_turn,
            .slow, .slow_plus, .one_sided_left, .one_sided_right => .pause,
            .none,
            .face_movement,
            .post_active,
            .finished,
            .gradual_front_or_back_5,
            .gradual_front_or_back_10,
            .gradual_12,
            .gradual_front_or_back_8_with_movement_far,
            .homing_front_or_back_with_movement,
            .homing,
            .arc_front_or_back_25,
            .proportional_1_40th,
            .proportional_1_30th,
            .proportional_1_20th,
            .proportional_1_10th,
            .proportional_1_5th,
            .proportional_by_distance,
            .proportional_offset_1_40th,
            .proportional_offset_1_30th,
            .proportional_offset_1_20th,
            .proportional_offset_1_10th,
            .proportional_offset_1_5th,
            .proportional_offset_by_distance,
            .capped_3,
            .capped_4,
            .capped_7,
            .capped_14,
            .capped_23,
            .capped_3_with_movement,
            .capped_4_with_movement,
            .capped_7_with_movement,
            .capped_14_with_movement,
            .capped_23_with_movement,
            .face_world_origin,
            => .none,
        };
    }

    pub fn getEnd(self: Self) RealignmentEnd {
        return switch (self) {
            .standard,
            .standard_with_movement,
            .standard_half,
            .standard_back,
            .standard_half_back,
            .slow,
            .slow_plus,
            .homing_front_or_back_with_movement,
            .homing,
            => .at_active,
            .capped_3_tracks_side_movement,
            .capped_4_tracks_side_movement,
            .capped_7_tracks_side_movement,
            .capped_14_tracks_side_movement,
            .capped_23_tracks_side_movement,
            .capped_3,
            .capped_4,
            .capped_7,
            .capped_14,
            .capped_23,
            .capped_3_with_movement_tracks_side_movement,
            .capped_4_with_movement_tracks_side_movement,
            .capped_7_with_movement_tracks_side_movement,
            .capped_14_with_movement_tracks_side_movement,
            .capped_23_with_movement_tracks_side_movement,
            .capped_3_with_movement,
            .capped_4_with_movement,
            .capped_7_with_movement,
            .capped_14_with_movement,
            .capped_23_with_movement,
            => .at_active_plus_3,
            .none,
            .face_movement,
            .post_active,
            .finished,
            .gradual_front_or_back_5,
            .gradual_front_or_back_10,
            .gradual_12,
            .gradual_front_or_back_8_with_movement_far,
            .arc_front_or_back_25,
            .proportional_1_40th,
            .proportional_1_30th,
            .proportional_1_20th,
            .proportional_1_10th,
            .proportional_1_5th,
            .proportional_by_distance,
            .proportional_offset_1_40th,
            .proportional_offset_1_30th,
            .proportional_offset_1_20th,
            .proportional_offset_1_10th,
            .proportional_offset_1_5th,
            .proportional_offset_by_distance,
            .one_sided_left,
            .one_sided_right,
            .face_world_origin,
            => .move_end,
        };
    }

    pub fn getModeAfterEnd(self: Self) ?Self {
        return switch (self.getFamily()) {
            .standard, .slow => .post_active,
            .homing => switch (self) {
                .homing => .finished,
                else => .post_active,
            },
            .capped => .finished,
            .none,
            .face_movement,
            .post_active,
            .finished,
            .gradual,
            .arc,
            .proportional,
            .one_sided,
            .face_world_origin,
            => null,
        };
    }
};

pub const RealignmentFamily = enum {
    none,
    face_movement,
    post_active,
    finished,
    standard,
    slow,
    gradual,
    homing,
    arc,
    proportional,
    one_sided,
    capped,
    face_world_origin,
};

pub const RealignmentTarget = enum {
    none,
    opponent,
    movement,
    world_origin,
};

pub const RealignmentFacing = enum {
    none,
    front,
    back,
    front_or_back,
};

pub const RealignmentTurns = enum {
    nothing,
    body,
    body_and_movement,
};

pub const RealignmentSpeed = union(enum) {
    none: void,
    instant: void,
    spread_to_active: SpreadToActive,
    fraction: u8,
    fraction_by_distance: void,
    gradual: Gradual,
    spread_over_recovery: void,

    const Self = @This();

    pub const SpreadToActive = struct {
        early_max: f32,
        late_max: f32,
        early_ticks: u8,
        airborne_max: ?f32,
    };

    pub const Gradual = struct {
        ramp_frames: ?u8,
        max: f32,
    };

    pub fn getFractionByDistance(distance: f32) u8 {
        return @intFromFloat(@floor(5000 / (distance + 500)));
    }
};

pub const RealignmentSideMovementReaction = enum {
    none,
    fixed_turn,
    early_fixed_turn,
    pause,
};

pub const RealignmentEnd = enum {
    move_end,
    at_active,
    at_active_plus_3,
};

pub const RealignmentBudget = struct {
    used: f32,
    limit: f32,
};

pub const FixedTurnTag = enum(u1) {
    none = 0,
    ongoing = 1,
};

pub const FixedTurn = union(FixedTurnTag) {
    none: void,
    ongoing: Ongoing,

    pub const Ongoing = struct {
        speed: f32,
        remaining_frames: f32,
    };
};

pub const FixedTurnEffect = enum {
    none,
    sole,
    combined,
    overridden,

    const Self = @This();

    pub fn from(fixed_turn: FixedTurn, realignment: ?Realignment, distance: ?f32) ?Self {
        if (fixed_turn == .none) {
            return .none;
        }
        const mode = realignment orelse return null;
        return switch (mode) {
            .gradual_front_or_back_8_with_movement_far => {
                const d = distance orelse return null;
                return if (d >= 120.0) .overridden else .sole;
            },
            else => switch (mode.getFamily()) {
                .none, .post_active, .finished, .slow, .one_sided => .sole,
                .standard, .gradual, .homing, .arc, .capped => .combined,
                .face_movement, .proportional, .face_world_origin => .overridden,
            },
        };
    }
};

const testing = std.testing;

test "Realignment.getFamily should return correct value" {
    try testing.expectEqual(.face_movement, Realignment.face_movement.getFamily());
    try testing.expectEqual(.standard, Realignment.standard_half_back.getFamily());
    try testing.expectEqual(.slow, Realignment.slow_plus.getFamily());
    try testing.expectEqual(.gradual, Realignment.gradual_front_or_back_8_with_movement_far.getFamily());
    try testing.expectEqual(.homing, Realignment.homing_front_or_back_with_movement.getFamily());
    try testing.expectEqual(.proportional, Realignment.proportional_offset_by_distance.getFamily());
    try testing.expectEqual(.capped, Realignment.capped_23_with_movement_tracks_side_movement.getFamily());
    try testing.expectEqual(.face_world_origin, Realignment.face_world_origin.getFamily());
}

test "Realignment.getTarget should return correct value" {
    try testing.expectEqual(.none, Realignment.none.getTarget());
    try testing.expectEqual(.movement, Realignment.face_movement.getTarget());
    try testing.expectEqual(.none, Realignment.finished.getTarget());
    try testing.expectEqual(.opponent, Realignment.standard.getTarget());
    try testing.expectEqual(.opponent, Realignment.standard_half_back.getTarget());
    try testing.expectEqual(.opponent, Realignment.post_active.getTarget());
    try testing.expectEqual(.world_origin, Realignment.face_world_origin.getTarget());
}

test "Realignment.getTargetOffset should return correct value" {
    try testing.expectApproxEqAbs(std.math.pi / 18.0, Realignment.proportional_offset_1_20th.getTargetOffset(), 0.0001);
    try testing.expectApproxEqAbs(std.math.pi / 18.0, Realignment.proportional_offset_by_distance.getTargetOffset(), 0.0001);
    try testing.expectEqual(0, Realignment.proportional_1_20th.getTargetOffset());
    try testing.expectEqual(0, Realignment.arc_front_or_back_25.getTargetOffset());
}

test "Realignment.getFacing should return correct value" {
    try testing.expectEqual(.none, Realignment.none.getFacing());
    try testing.expectEqual(.front, Realignment.face_movement.getFacing());
    try testing.expectEqual(.front, Realignment.standard.getFacing());
    try testing.expectEqual(.front, Realignment.gradual_12.getFacing());
    try testing.expectEqual(.front, Realignment.face_world_origin.getFacing());
    try testing.expectEqual(.back, Realignment.standard_half_back.getFacing());
    try testing.expectEqual(.front_or_back, Realignment.post_active.getFacing());
    try testing.expectEqual(.front_or_back, Realignment.arc_front_or_back_25.getFacing());
}

test "Realignment.getTurns should return correct value" {
    try testing.expectEqual(.nothing, Realignment.finished.getTurns());
    try testing.expectEqual(.body, Realignment.face_movement.getTurns());
    try testing.expectEqual(.body, Realignment.standard.getTurns());
    try testing.expectEqual(.body_and_movement, Realignment.standard_with_movement.getTurns());
    try testing.expectEqual(.body, Realignment.capped_7_tracks_side_movement.getTurns());
    try testing.expectEqual(.body_and_movement, Realignment.capped_7_with_movement.getTurns());
    try testing.expectEqual(.body_and_movement, Realignment.proportional_1_5th.getTurns());
}

test "Realignment.getBudgetLimit should return correct value" {
    try testing.expectApproxEqAbs(std.math.pi, Realignment.homing.getBudgetLimit().?, 0.0001);
    try testing.expectApproxEqAbs(2.0 * std.math.pi / 3.0, Realignment.standard_half_back.getBudgetLimit().?, 0.0001);
    try testing.expectApproxEqAbs(std.math.pi / 9.0, Realignment.slow.getBudgetLimit().?, 0.0001);
    try testing.expectApproxEqAbs(2.0 * std.math.pi / 3.0, Realignment.slow_plus.getBudgetLimit().?, 0.0001);
    try testing.expectApproxEqAbs(2.0 * std.math.pi / 3.0, Realignment.capped_14_with_movement.getBudgetLimit().?, 0.0001);
    try testing.expectApproxEqAbs(std.math.pi, Realignment.capped_23_tracks_side_movement.getBudgetLimit().?, 0.0001);
    try testing.expectApproxEqAbs(std.math.pi / 9.0, Realignment.one_sided_left.getBudgetLimit().?, 0.0001);
    try testing.expectEqual(null, Realignment.proportional_1_10th.getBudgetLimit());
    try testing.expectEqual(null, Realignment.post_active.getBudgetLimit());
    try testing.expectEqual(null, Realignment.face_movement.getBudgetLimit());
}

test "Realignment.getSpeed should return correct value" {
    try testing.expectEqual(.none, Realignment.none.getSpeed());
    try testing.expectEqual(.instant, Realignment.face_movement.getSpeed());
    try testing.expectEqual(.spread_over_recovery, Realignment.post_active.getSpeed());
    try testing.expectEqual(.fraction_by_distance, Realignment.proportional_offset_by_distance.getSpeed());
    try testing.expectEqual(RealignmentSpeed{ .fraction = 30 }, Realignment.proportional_1_30th.getSpeed());
    try testing.expectEqual(RealignmentSpeed{ .fraction = 5 }, Realignment.arc_front_or_back_25.getSpeed());

    const standard_half = Realignment.standard_half.getSpeed().spread_to_active;
    try testing.expectApproxEqAbs(std.math.pi / 120.0, standard_half.early_max, 0.0001);
    try testing.expectApproxEqAbs(7.0 * std.math.pi / 180.0, standard_half.late_max, 0.0001);
    try testing.expectEqual(7, standard_half.early_ticks);
    try testing.expectApproxEqAbs(std.math.pi / 360.0, standard_half.airborne_max.?, 0.0001);

    const homing = Realignment.homing.getSpeed().spread_to_active;
    try testing.expectApproxEqAbs(std.math.pi / 6.0, homing.early_max, 0.0001);
    try testing.expectApproxEqAbs(std.math.pi / 6.0, homing.late_max, 0.0001);
    try testing.expectEqual(null, homing.airborne_max);

    const capped = Realignment.capped_14_with_movement.getSpeed().spread_to_active;
    try testing.expectApproxEqAbs(7.0 * std.math.pi / 90.0, capped.early_max, 0.0001);
    try testing.expectApproxEqAbs(7.0 * std.math.pi / 180.0, capped.late_max, 0.0001);
    try testing.expectEqual(8, capped.early_ticks);
    try testing.expectApproxEqAbs(std.math.pi / 180.0, capped.airborne_max.?, 0.0001);

    const gradual = Realignment.gradual_front_or_back_10.getSpeed().gradual;
    try testing.expectEqual(8, gradual.ramp_frames);
    try testing.expectApproxEqAbs(std.math.pi / 18.0, gradual.max, 0.0001);

    const gradual_far = Realignment.gradual_front_or_back_8_with_movement_far.getSpeed().gradual;
    try testing.expectEqual(null, gradual_far.ramp_frames);
    try testing.expectApproxEqAbs(2.0 * std.math.pi / 45.0, gradual_far.max, 0.0001);
}

test "Realignment.getSideMovementReaction should return correct value" {
    try testing.expectEqual(.fixed_turn, Realignment.capped_3_tracks_side_movement.getSideMovementReaction());
    try testing.expectEqual(.fixed_turn, Realignment.capped_3_with_movement_tracks_side_movement.getSideMovementReaction());
    try testing.expectEqual(.none, Realignment.capped_3.getSideMovementReaction());
    try testing.expectEqual(.early_fixed_turn, Realignment.standard_back.getSideMovementReaction());
    try testing.expectEqual(.pause, Realignment.slow.getSideMovementReaction());
    try testing.expectEqual(.none, Realignment.homing.getSideMovementReaction());
}

test "FixedTurnEffect.from should return correct value" {
    const ongoing = FixedTurn{ .ongoing = .{ .speed = 0.1, .remaining_frames = 10 } };
    try testing.expectEqual(.none, FixedTurnEffect.from(.none, .face_movement, null));
    try testing.expectEqual(.none, FixedTurnEffect.from(.none, null, null));
    try testing.expectEqual(null, FixedTurnEffect.from(ongoing, null, 100));
    try testing.expectEqual(.sole, FixedTurnEffect.from(ongoing, .none, null));
    try testing.expectEqual(.sole, FixedTurnEffect.from(ongoing, .post_active, null));
    try testing.expectEqual(.sole, FixedTurnEffect.from(ongoing, .finished, null));
    try testing.expectEqual(.sole, FixedTurnEffect.from(ongoing, .slow_plus, null));
    try testing.expectEqual(.sole, FixedTurnEffect.from(ongoing, .one_sided_right, null));
    try testing.expectEqual(.combined, FixedTurnEffect.from(ongoing, .standard_half_back, null));
    try testing.expectEqual(.combined, FixedTurnEffect.from(ongoing, .gradual_12, null));
    try testing.expectEqual(.combined, FixedTurnEffect.from(ongoing, .homing, null));
    try testing.expectEqual(.combined, FixedTurnEffect.from(ongoing, .arc_front_or_back_25, null));
    try testing.expectEqual(.combined, FixedTurnEffect.from(ongoing, .capped_7_with_movement, null));
    try testing.expectEqual(.overridden, FixedTurnEffect.from(ongoing, .face_movement, null));
    try testing.expectEqual(.overridden, FixedTurnEffect.from(ongoing, .proportional_offset_by_distance, null));
    try testing.expectEqual(.overridden, FixedTurnEffect.from(ongoing, .face_world_origin, null));
    const far = Realignment.gradual_front_or_back_8_with_movement_far;
    try testing.expectEqual(null, FixedTurnEffect.from(ongoing, far, null));
    try testing.expectEqual(.sole, FixedTurnEffect.from(ongoing, far, 119.9));
    try testing.expectEqual(.overridden, FixedTurnEffect.from(ongoing, far, 120));
    try testing.expectEqual(.overridden, FixedTurnEffect.from(ongoing, far, 200));
}

test "Realignment.getEnd should return correct value" {
    try testing.expectEqual(.at_active, Realignment.standard.getEnd());
    try testing.expectEqual(.at_active, Realignment.homing.getEnd());
    try testing.expectEqual(.at_active_plus_3, Realignment.capped_4.getEnd());
    try testing.expectEqual(.move_end, Realignment.gradual_12.getEnd());
    try testing.expectEqual(.move_end, Realignment.post_active.getEnd());
}

test "Realignment.getModeAfterEnd should return correct value" {
    try testing.expectEqual(.post_active, Realignment.standard_half.getModeAfterEnd());
    try testing.expectEqual(.post_active, Realignment.slow.getModeAfterEnd());
    try testing.expectEqual(.post_active, Realignment.homing_front_or_back_with_movement.getModeAfterEnd());
    try testing.expectEqual(.finished, Realignment.homing.getModeAfterEnd());
    try testing.expectEqual(.finished, Realignment.capped_23.getModeAfterEnd());
    try testing.expectEqual(null, Realignment.proportional_1_10th.getModeAfterEnd());
    try testing.expectEqual(null, Realignment.none.getModeAfterEnd());
}

test "RealignmentSpeed.getFractionByDistance should return correct value" {
    try testing.expectEqual(10, RealignmentSpeed.getFractionByDistance(0));
    try testing.expectEqual(8, RealignmentSpeed.getFractionByDistance(100));
    try testing.expectEqual(7, RealignmentSpeed.getFractionByDistance(200));
    try testing.expectEqual(5, RealignmentSpeed.getFractionByDistance(400));
}
