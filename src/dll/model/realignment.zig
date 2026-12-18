const std = @import("std");
const model = @import("root.zig");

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
    gradual_front_or_back_10_with_budget = 53,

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
            .gradual_front_or_back_10_with_budget,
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
            .gradual_front_or_back_10_with_budget,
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
            .gradual_front_or_back_10_with_budget,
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

    pub fn getFacing(self: Self, frame: ?u32, active_start: ?u32) ?RealignmentFacing {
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
            .gradual_front_or_back_10_with_budget,
            .gradual_front_or_back_8_with_movement_far,
            .homing_front_or_back_with_movement,
            .arc_front_or_back_25,
            => .front_or_back,
            .one_sided_left, .one_sided_right => {
                const f = frame orelse return null;
                const a = active_start orelse return null;
                if (a == 0) {
                    return .none;
                }
                return if (f < a -| 8) .front else .front_or_back;
            },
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
            .gradual_front_or_back_10_with_budget,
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

    pub fn getBudgetLimit(self: Self, frame: ?u32, active_start: ?u32) ?f32 {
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
            .gradual_front_or_back_10_with_budget => 180,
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
            .one_sided_left, .one_sided_right => {
                const f = frame orelse return null;
                const a = active_start orelse return null;
                if (a == 0 or f >= a -| 8) {
                    return null;
                }
                return std.math.degreesToRadians(20);
            },
        };
        return std.math.degreesToRadians(degrees);
    }

    pub fn getSpeed(self: Self, frame: ?u32, active_start: ?u32) ?RealignmentSpeed {
        const Degrees = struct {
            fn spreadToActive(early_max: f32, late_max: f32, early_ticks: u8, airborne_max: ?f32) RealignmentSpeed {
                return .{ .spread_to_active = .{
                    .early_max = std.math.degreesToRadians(early_max),
                    .late_max = std.math.degreesToRadians(late_max),
                    .early_ticks = early_ticks,
                    .airborne_max = if (airborne_max) |max| std.math.degreesToRadians(max) else null,
                } };
            }

            fn gradual(ramp: RealignmentSpeed.Gradual.Ramp, max: f32) RealignmentSpeed {
                return .{ .gradual = .{ .ramp = ramp, .max = std.math.degreesToRadians(max) } };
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
            .slow => Degrees.spreadToActive(2, 3, 7, 1),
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
            .gradual_front_or_back_5 => Degrees.gradual(.airborne_end_or_move, 5),
            .gradual_front_or_back_10,
            .gradual_front_or_back_10_with_budget,
            => Degrees.gradual(.{ .frames = 8 }, 10),
            .gradual_12 => Degrees.gradual(.{ .frames = 16 }, 12),
            .gradual_front_or_back_8_with_movement_far => Degrees.gradual(.move, 8),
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
            .one_sided_left, .one_sided_right => {
                const f = frame orelse return null;
                const a = active_start orelse return null;
                if (a == 0) {
                    return .none;
                }
                return if (f < a -| 8) Degrees.spreadToActive(2, 3, 7, 1) else Degrees.gradual(.{ .frames = 8 }, 10);
            },
        };
    }

    pub fn getSideMovementReaction(self: Self, frame: ?u32, active_start: ?u32) ?RealignmentSideMovementReaction {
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
            .slow, .slow_plus => .pause,
            .none,
            .face_movement,
            .post_active,
            .finished,
            .gradual_front_or_back_5,
            .gradual_front_or_back_10,
            .gradual_front_or_back_10_with_budget,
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
            .one_sided_left, .one_sided_right => {
                const f = frame orelse return null;
                const a = active_start orelse return null;
                return if (a != 0 and f < a -| 8) .pause else .none;
            },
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
            .gradual_front_or_back_10_with_budget,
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
            .face_world_origin,
            => .move_end,
            .one_sided_left => .opponent_moves_right,
            .one_sided_right => .opponent_moves_left,
        };
    }

    pub fn getModeAfterEnd(self: Self) Self {
        return switch (self.getFamily()) {
            .standard, .slow => .post_active,
            .homing => switch (self) {
                .homing => .finished,
                else => .post_active,
            },
            .capped, .one_sided => .finished,
            .none,
            .face_movement,
            .post_active,
            .finished,
            .gradual,
            .arc,
            .proportional,
            .face_world_origin,
            => self,
        };
    }

    pub fn getModeAfterBudget(self: Self) Self {
        return switch (self.getFamily()) {
            .standard, .slow, .one_sided, .capped => .post_active,
            .homing => switch (self) {
                .homing => .finished,
                else => .post_active,
            },
            .gradual => switch (self) {
                .gradual_front_or_back_10_with_budget => .finished,
                else => self,
            },
            .none,
            .face_movement,
            .post_active,
            .finished,
            .arc,
            .proportional,
            .face_world_origin,
            => self,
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
        ramp: Ramp,
        max: f32,

        pub const Ramp = union(enum) {
            frames: u8,
            move: void,
            airborne_end_or_move: void,
        };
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
    opponent_moves_left,
    opponent_moves_right,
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

    pub fn from(
        fixed_turn: FixedTurn,
        realignment: ?Realignment,
        distance: ?f32,
        frame: ?u32,
        active_start: ?u32,
        length: ?u32,
    ) ?Self {
        if (fixed_turn == .none) {
            return .none;
        }
        const mode = realignment orelse return null;
        return switch (mode.getFamily()) {
            .none, .post_active, .finished, .slow => .sole,
            .standard, .homing, .capped => .combined,
            .arc => {
                const f = frame orelse return null;
                const l = length orelse return null;
                return if (f <= l) .combined else .sole;
            },
            .gradual => switch (mode) {
                .gradual_front_or_back_8_with_movement_far => {
                    const d = distance orelse return null;
                    return if (d >= 120.0) .overridden else .sole;
                },
                else => .combined,
            },
            .face_movement, .proportional, .face_world_origin => .overridden,
            .one_sided => {
                const f = frame orelse return null;
                const a = active_start orelse return null;
                return if (a == 0 or f < a -| 8) .sole else .combined;
            },
        };
    }
};

pub fn predictBodyRotation(
    player: *const model.Player,
    opponent: *const model.Player,
    previous_player: *const model.Player,
) ?f32 {
    const max_ticks = 1000;
    const position = if (player.getPosition()) |p| p.swizzle("xy") else return null;
    const opponent_position = if (opponent.getPosition()) |p| p.swizzle("xy") else return null;
    const animation_frame = player.animation_frame orelse return null;
    const active_start = player.animation_active_start orelse return null;
    const total_frames = player.animation_total_frames orelse return null;
    const length = player.animation_length orelse return null;
    const sideways_speed = player.getSidewaysSpeedTo(opponent, previous_player) orelse return null;
    const to_opponent = opponent_position.subtract(position);
    const distance = to_opponent.length();
    if (!std.math.isFinite(distance)) {
        return null;
    }
    var simulation = Simulation{
        .mode = player.realignment orelse return null,
        .budget_used = if (player.realignment_budget) |budget| budget.used else 0,
        .fixed_turn = player.fixed_turn orelse return null,
        .body = player.body_rotation orelse return null,
        .movement = player.movement_rotation orelse return null,
        .opponent = std.math.atan2(to_opponent.y(), to_opponent.x()),
        .world_origin = std.math.atan2(-position.y(), -position.x()),
        .distance = distance,
        .target_offset_direction = if (sideways_speed > 0) -1 else 1,
        .is_airborne = (player.posture orelse return null) == .airborne,
        .active_start = active_start,
        .length = length,
    };
    const recovery_end_frame = if (animation_frame <= total_frames) total_frames else length;
    const end_frame = switch (active_start) {
        0 => recovery_end_frame,
        else => if (animation_frame < active_start) active_start else recovery_end_frame,
    };
    var frame = animation_frame;
    while (frame < @min(end_frame, animation_frame +| max_ticks)) {
        frame += 1;
        simulation.tick(frame);
    }
    return std.math.wrap(simulation.body, std.math.pi);
}

const Simulation = struct {
    mode: Realignment,
    budget_used: f32,
    fixed_turn: FixedTurn,
    body: f32,
    movement: f32,
    opponent: f32,
    world_origin: f32,
    distance: f32,
    target_offset_direction: f32,
    is_airborne: bool,
    active_start: u32,
    length: u32,

    const Self = @This();

    fn tick(self: *Self, frame: u32) void {
        self.applyFixedTurn();
        switch (self.mode.getFamily()) {
            .none, .finished => {},
            .face_movement => self.body = self.movement,
            .post_active => self.reaimPostActive(frame),
            .standard, .homing, .capped => self.spreadToActive(frame),
            // Slow realignment does not turn while a fixed turn is ongoing.
            .slow => if (self.fixed_turn != .ongoing) self.spreadToActive(frame),
            .one_sided => if (frame >= self.active_start -| 8) {
                self.gradual(frame);
            } else if (self.fixed_turn != .ongoing) {
                self.spreadToActive(frame);
            },
            .gradual => self.gradual(frame),
            .arc => self.arc(frame),
            .proportional => self.proportional(frame),
            .face_world_origin => {
                self.movement += std.math.wrap(self.getAimRotation(frame) - self.movement, std.math.pi) / 5;
                self.body = self.movement;
            },
        }
    }

    fn applyFixedTurn(self: *Self) void {
        if (self.fixed_turn != .ongoing) {
            return;
        }
        const ongoing = &self.fixed_turn.ongoing;
        self.body += ongoing.speed;
        ongoing.remaining_frames -= 1;
        if (ongoing.remaining_frames <= 0) {
            self.fixed_turn = .none;
        }
    }

    fn reaimPostActive(self: *Self, frame: u32) void {
        if (self.active_start == 0) {
            return;
        }
        if (frame < self.active_start +| 5 or (frame - self.active_start) % 5 != 0) {
            return;
        }
        const remaining: f32 = @floatFromInt(@max(self.length -| frame, 5));
        const max_speed = std.math.degreesToRadians(3);
        const gap = std.math.wrap(self.getAimRotation(frame) - self.body, std.math.pi);
        self.fixed_turn = .{ .ongoing = .{
            .speed = std.math.clamp(gap / remaining, -max_speed, max_speed),
            .remaining_frames = remaining,
        } };
    }

    fn spreadToActive(self: *Self, frame: u32) void {
        const speed = switch (self.mode.getSpeed(frame, self.active_start) orelse return) {
            .spread_to_active => |s| s,
            else => return,
        };
        if (self.active_start == 0) {
            return;
        }
        const frames_left: f32 = @floatFromInt(if (frame <= self.active_start) self.active_start - frame + 1 else 1);
        const ground_max_step = if (frame <= speed.early_ticks) speed.early_max else speed.late_max;
        const max_step = if (self.is_airborne) speed.airborne_max orelse ground_max_step else ground_max_step;
        const gap = std.math.wrap(self.getAimRotation(frame) - self.body, std.math.pi);
        var step = std.math.clamp(gap / frames_left, -max_step, max_step);
        var is_budget_reached = false;
        if (self.mode.getBudgetLimit(frame, self.active_start)) |limit| {
            const budget_left = @max(limit - @abs(self.budget_used), 0);
            if (@abs(step) > budget_left) {
                step = std.math.copysign(budget_left, step);
                is_budget_reached = true;
            }
        }
        self.body += step;
        self.budget_used += step;
        if (self.mode.getTurns() == .body_and_movement) {
            self.movement = self.body;
        }
        const is_end = switch (self.mode.getEnd()) {
            .move_end, .opponent_moves_left, .opponent_moves_right => false,
            .at_active => frame >= self.active_start,
            .at_active_plus_3 => frame >= self.active_start +| 3,
        };
        if (is_budget_reached) {
            self.mode = self.mode.getModeAfterBudget();
        } else if (is_end) {
            self.mode = self.mode.getModeAfterEnd();
        }
    }

    fn gradual(self: *Self, frame: u32) void {
        const speed = switch (self.mode.getSpeed(frame, self.active_start) orelse return) {
            .gradual => |s| s,
            else => return,
        };
        const ramp_frames: u32 = switch (speed.ramp) {
            .frames => |frames| frames,
            .move => self.length,
            // The airborne end is not captured, so the move length is used instead.
            .airborne_end_or_move => self.length,
        };
        if (ramp_frames == 0 or (speed.ramp == .airborne_end_or_move and frame > ramp_frames)) {
            return;
        }
        const progress = @min(@as(f32, @floatFromInt(frame)) / @as(f32, @floatFromInt(ramp_frames)), 1);
        switch (self.mode) {
            .gradual_front_or_back_8_with_movement_far => {
                if (self.distance < 120) {
                    return;
                }
                const gap = std.math.wrap(self.getAimRotation(frame) - self.movement, std.math.pi);
                self.movement += std.math.clamp(gap * progress, -speed.max, speed.max);
                self.body = self.movement;
            },
            else => {
                const gap = std.math.wrap(self.getAimRotation(frame) - self.body, std.math.pi);
                var step = std.math.clamp(gap * progress, -speed.max, speed.max);
                const limit = self.mode.getBudgetLimit(frame, self.active_start) orelse {
                    self.body += step;
                    return;
                };
                const budget_left = @max(limit - @abs(self.budget_used), 0);
                const is_budget_reached = @abs(step) > budget_left;
                if (is_budget_reached) {
                    step = std.math.copysign(budget_left, step);
                }
                self.body += step;
                self.budget_used += step;
                if (self.mode.getTurns() == .body_and_movement) {
                    self.movement = self.body;
                }
                if (is_budget_reached) {
                    self.mode = self.mode.getModeAfterBudget();
                }
            },
        }
    }

    fn arc(self: *Self, frame: u32) void {
        if (self.length == 0 or frame > self.length) {
            return;
        }
        const aim = self.getAimRotation(frame);
        const progress = @as(f32, @floatFromInt(frame)) / @as(f32, @floatFromInt(self.length));
        self.movement = aim + self.target_offset_direction * std.math.degreesToRadians(25) * progress;
        self.body += std.math.wrap(self.movement - self.body, std.math.pi) / 5;
    }

    fn proportional(self: *Self, frame: u32) void {
        const fraction: u8 = switch (self.mode.getSpeed(frame, self.active_start) orelse return) {
            .fraction => |f| f,
            .fraction_by_distance => RealignmentSpeed.getFractionByDistance(self.distance),
            else => return,
        };
        if (fraction != 0) {
            const gap = std.math.wrap(self.getAimRotation(frame) - self.movement, std.math.pi);
            self.movement += gap / @as(f32, @floatFromInt(fraction));
        }
        self.body = self.movement;
    }

    fn getAimRotation(self: *const Self, frame: u32) f32 {
        const target = switch (self.mode.getTarget()) {
            .none => return self.body,
            .opponent => self.opponent + self.target_offset_direction * self.mode.getTargetOffset(),
            .movement => self.movement,
            .world_origin => self.world_origin,
        };
        return switch (self.mode.getFacing(frame, self.active_start) orelse return self.body) {
            .none, .front => target,
            .back => target + std.math.pi,
            .front_or_back => block: {
                if (@abs(std.math.wrap(target - self.body, std.math.pi)) <= 0.5 * std.math.pi) {
                    break :block target;
                }
                break :block target + std.math.pi;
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
    try testing.expectEqual(.gradual, Realignment.gradual_front_or_back_10_with_budget.getFamily());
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
    try testing.expectEqual(.none, Realignment.none.getFacing(null, null));
    try testing.expectEqual(.front, Realignment.face_movement.getFacing(null, null));
    try testing.expectEqual(.front, Realignment.standard.getFacing(null, null));
    try testing.expectEqual(.front, Realignment.gradual_12.getFacing(null, null));
    try testing.expectEqual(.front, Realignment.face_world_origin.getFacing(null, null));
    try testing.expectEqual(.back, Realignment.standard_half_back.getFacing(null, null));
    try testing.expectEqual(.front_or_back, Realignment.post_active.getFacing(null, null));
    try testing.expectEqual(.front_or_back, Realignment.arc_front_or_back_25.getFacing(null, null));
    try testing.expectEqual(.front_or_back, Realignment.gradual_front_or_back_10_with_budget.getFacing(null, null));
}

test "Realignment.getTurns should return correct value" {
    try testing.expectEqual(.nothing, Realignment.finished.getTurns());
    try testing.expectEqual(.body, Realignment.face_movement.getTurns());
    try testing.expectEqual(.body, Realignment.standard.getTurns());
    try testing.expectEqual(.body_and_movement, Realignment.standard_with_movement.getTurns());
    try testing.expectEqual(.body, Realignment.capped_7_tracks_side_movement.getTurns());
    try testing.expectEqual(.body_and_movement, Realignment.capped_7_with_movement.getTurns());
    try testing.expectEqual(.body_and_movement, Realignment.proportional_1_5th.getTurns());
    try testing.expectEqual(.body_and_movement, Realignment.gradual_front_or_back_10_with_budget.getTurns());
}

test "Realignment.getBudgetLimit should return correct value" {
    try testing.expectApproxEqAbs(std.math.pi, Realignment.homing.getBudgetLimit(null, null).?, 0.0001);
    try testing.expectApproxEqAbs(2.0 * std.math.pi / 3.0, Realignment.standard_half_back.getBudgetLimit(null, null).?, 0.0001);
    try testing.expectApproxEqAbs(std.math.pi / 9.0, Realignment.slow.getBudgetLimit(null, null).?, 0.0001);
    try testing.expectApproxEqAbs(2.0 * std.math.pi / 3.0, Realignment.slow_plus.getBudgetLimit(null, null).?, 0.0001);
    try testing.expectApproxEqAbs(2.0 * std.math.pi / 3.0, Realignment.capped_14_with_movement.getBudgetLimit(null, null).?, 0.0001);
    try testing.expectApproxEqAbs(std.math.pi, Realignment.capped_23_tracks_side_movement.getBudgetLimit(null, null).?, 0.0001);
    try testing.expectApproxEqAbs(std.math.pi, Realignment.gradual_front_or_back_10_with_budget.getBudgetLimit(null, null).?, 0.0001);
    try testing.expectEqual(null, Realignment.gradual_front_or_back_10.getBudgetLimit(null, null));
    try testing.expectEqual(null, Realignment.proportional_1_10th.getBudgetLimit(null, null));
    try testing.expectEqual(null, Realignment.post_active.getBudgetLimit(null, null));
    try testing.expectEqual(null, Realignment.face_movement.getBudgetLimit(null, null));
}

test "Realignment.getSpeed should return correct value" {
    try testing.expectEqual(.none, Realignment.none.getSpeed(null, null));
    try testing.expectEqual(.instant, Realignment.face_movement.getSpeed(null, null));
    try testing.expectEqual(.spread_over_recovery, Realignment.post_active.getSpeed(null, null));
    try testing.expectEqual(.fraction_by_distance, Realignment.proportional_offset_by_distance.getSpeed(null, null));
    try testing.expectEqual(RealignmentSpeed{ .fraction = 30 }, Realignment.proportional_1_30th.getSpeed(null, null));
    try testing.expectEqual(RealignmentSpeed{ .fraction = 5 }, Realignment.arc_front_or_back_25.getSpeed(null, null));

    const standard_half = Realignment.standard_half.getSpeed(null, null).?.spread_to_active;
    try testing.expectApproxEqAbs(std.math.pi / 120.0, standard_half.early_max, 0.0001);
    try testing.expectApproxEqAbs(7.0 * std.math.pi / 180.0, standard_half.late_max, 0.0001);
    try testing.expectEqual(7, standard_half.early_ticks);
    try testing.expectApproxEqAbs(std.math.pi / 360.0, standard_half.airborne_max.?, 0.0001);

    const homing = Realignment.homing.getSpeed(null, null).?.spread_to_active;
    try testing.expectApproxEqAbs(std.math.pi / 6.0, homing.early_max, 0.0001);
    try testing.expectApproxEqAbs(std.math.pi / 6.0, homing.late_max, 0.0001);
    try testing.expectEqual(null, homing.airborne_max);

    const capped = Realignment.capped_14_with_movement.getSpeed(null, null).?.spread_to_active;
    try testing.expectApproxEqAbs(7.0 * std.math.pi / 90.0, capped.early_max, 0.0001);
    try testing.expectApproxEqAbs(7.0 * std.math.pi / 180.0, capped.late_max, 0.0001);
    try testing.expectEqual(8, capped.early_ticks);
    try testing.expectApproxEqAbs(std.math.pi / 180.0, capped.airborne_max.?, 0.0001);

    const gradual = Realignment.gradual_front_or_back_10.getSpeed(null, null).?.gradual;
    try testing.expectEqual(RealignmentSpeed.Gradual.Ramp{ .frames = 8 }, gradual.ramp);
    try testing.expectApproxEqAbs(std.math.pi / 18.0, gradual.max, 0.0001);

    const gradual_with_budget = Realignment.gradual_front_or_back_10_with_budget.getSpeed(null, null).?.gradual;
    try testing.expectEqual(RealignmentSpeed.Gradual.Ramp{ .frames = 8 }, gradual_with_budget.ramp);
    try testing.expectApproxEqAbs(std.math.pi / 18.0, gradual_with_budget.max, 0.0001);

    const gradual_far = Realignment.gradual_front_or_back_8_with_movement_far.getSpeed(null, null).?.gradual;
    try testing.expectEqual(.move, gradual_far.ramp);
    try testing.expectApproxEqAbs(2.0 * std.math.pi / 45.0, gradual_far.max, 0.0001);

    const gradual_airborne = Realignment.gradual_front_or_back_5.getSpeed(null, null).?.gradual;
    try testing.expectEqual(.airborne_end_or_move, gradual_airborne.ramp);
    try testing.expectApproxEqAbs(std.math.pi / 36.0, gradual_airborne.max, 0.0001);
}

test "Realignment.getSideMovementReaction should return correct value" {
    try testing.expectEqual(.fixed_turn, Realignment.capped_3_tracks_side_movement.getSideMovementReaction(null, null));
    try testing.expectEqual(.fixed_turn, Realignment.capped_3_with_movement_tracks_side_movement.getSideMovementReaction(null, null));
    try testing.expectEqual(.none, Realignment.capped_3.getSideMovementReaction(null, null));
    try testing.expectEqual(.early_fixed_turn, Realignment.standard_back.getSideMovementReaction(null, null));
    try testing.expectEqual(.pause, Realignment.slow.getSideMovementReaction(null, null));
    try testing.expectEqual(.none, Realignment.homing.getSideMovementReaction(null, null));
}

test "FixedTurnEffect.from should return correct value" {
    const ongoing = FixedTurn{ .ongoing = .{ .speed = 0.1, .remaining_frames = 10 } };
    try testing.expectEqual(.none, FixedTurnEffect.from(.none, .face_movement, null, null, null, null));
    try testing.expectEqual(.none, FixedTurnEffect.from(.none, null, null, null, null, null));
    try testing.expectEqual(null, FixedTurnEffect.from(ongoing, null, 100, null, null, null));
    try testing.expectEqual(.sole, FixedTurnEffect.from(ongoing, .none, null, null, null, null));
    try testing.expectEqual(.sole, FixedTurnEffect.from(ongoing, .post_active, null, null, null, null));
    try testing.expectEqual(.sole, FixedTurnEffect.from(ongoing, .finished, null, null, null, null));
    try testing.expectEqual(.sole, FixedTurnEffect.from(ongoing, .slow_plus, null, null, null, null));
    try testing.expectEqual(.combined, FixedTurnEffect.from(ongoing, .standard_half_back, null, null, null, null));
    try testing.expectEqual(.combined, FixedTurnEffect.from(ongoing, .gradual_12, null, null, null, null));
    try testing.expectEqual(.combined, FixedTurnEffect.from(ongoing, .homing, null, null, null, null));
    try testing.expectEqual(null, FixedTurnEffect.from(ongoing, .arc_front_or_back_25, null, null, null, 45));
    try testing.expectEqual(null, FixedTurnEffect.from(ongoing, .arc_front_or_back_25, null, 45, null, null));
    try testing.expectEqual(.combined, FixedTurnEffect.from(ongoing, .arc_front_or_back_25, null, 45, null, 45));
    try testing.expectEqual(.sole, FixedTurnEffect.from(ongoing, .arc_front_or_back_25, null, 46, null, 45));
    try testing.expectEqual(.combined, FixedTurnEffect.from(ongoing, .capped_7_with_movement, null, null, null, null));
    try testing.expectEqual(.overridden, FixedTurnEffect.from(ongoing, .face_movement, null, null, null, null));
    try testing.expectEqual(.overridden, FixedTurnEffect.from(ongoing, .proportional_offset_by_distance, null, null, null, null));
    try testing.expectEqual(.overridden, FixedTurnEffect.from(ongoing, .face_world_origin, null, null, null, null));
    const far = Realignment.gradual_front_or_back_8_with_movement_far;
    try testing.expectEqual(null, FixedTurnEffect.from(ongoing, far, null, null, null, null));
    try testing.expectEqual(.sole, FixedTurnEffect.from(ongoing, far, 119.9, null, null, null));
    try testing.expectEqual(.overridden, FixedTurnEffect.from(ongoing, far, 120, null, null, null));
    try testing.expectEqual(.overridden, FixedTurnEffect.from(ongoing, far, 200, null, null, null));
    try testing.expectEqual(null, FixedTurnEffect.from(ongoing, .one_sided_right, null, null, 20, null));
    try testing.expectEqual(.sole, FixedTurnEffect.from(ongoing, .one_sided_right, null, 11, 20, null));
    try testing.expectEqual(.combined, FixedTurnEffect.from(ongoing, .one_sided_right, null, 12, 20, null));
}

test "Realignment.getEnd should return correct value" {
    try testing.expectEqual(.at_active, Realignment.standard.getEnd());
    try testing.expectEqual(.at_active, Realignment.homing.getEnd());
    try testing.expectEqual(.at_active_plus_3, Realignment.capped_4.getEnd());
    try testing.expectEqual(.move_end, Realignment.gradual_12.getEnd());
    try testing.expectEqual(.move_end, Realignment.post_active.getEnd());
    try testing.expectEqual(.opponent_moves_right, Realignment.one_sided_left.getEnd());
    try testing.expectEqual(.opponent_moves_left, Realignment.one_sided_right.getEnd());
}

test "Realignment getters should follow the phase of one sided realignment" {
    const left = Realignment.one_sided_left;
    const right = Realignment.one_sided_right;

    try testing.expectEqual(null, left.getFacing(null, 20));
    try testing.expectEqual(null, left.getFacing(11, null));
    try testing.expectEqual(.front, left.getFacing(11, 20));
    try testing.expectEqual(.front_or_back, right.getFacing(12, 20));
    try testing.expectEqual(.front_or_back, right.getFacing(30, 20));
    try testing.expectEqual(.front_or_back, left.getFacing(1, 5));
    try testing.expectEqual(.none, left.getFacing(1, 0));

    try testing.expectEqual(null, right.getBudgetLimit(null, 20));
    try testing.expectApproxEqAbs(std.math.pi / 9.0, right.getBudgetLimit(11, 20).?, 0.0001);
    try testing.expectEqual(null, left.getBudgetLimit(12, 20));

    try testing.expectEqual(null, left.getSpeed(11, null));
    const early = left.getSpeed(11, 20).?.spread_to_active;
    try testing.expectApproxEqAbs(std.math.pi / 90.0, early.early_max, 0.0001);
    try testing.expectApproxEqAbs(std.math.pi / 60.0, early.late_max, 0.0001);
    try testing.expectEqual(7, early.early_ticks);
    try testing.expectApproxEqAbs(std.math.pi / 180.0, early.airborne_max.?, 0.0001);
    const late = right.getSpeed(12, 20).?.gradual;
    try testing.expectEqual(RealignmentSpeed.Gradual.Ramp{ .frames = 8 }, late.ramp);
    try testing.expectApproxEqAbs(std.math.pi / 18.0, late.max, 0.0001);
    try testing.expectEqual(.none, right.getSpeed(5, 0));

    try testing.expectEqual(null, right.getSideMovementReaction(null, null));
    try testing.expectEqual(.pause, right.getSideMovementReaction(11, 20));
    try testing.expectEqual(.none, left.getSideMovementReaction(12, 20));
}

test "Realignment.getModeAfterEnd should return correct value" {
    try testing.expectEqual(.post_active, Realignment.standard_half.getModeAfterEnd());
    try testing.expectEqual(.post_active, Realignment.slow.getModeAfterEnd());
    try testing.expectEqual(.post_active, Realignment.homing_front_or_back_with_movement.getModeAfterEnd());
    try testing.expectEqual(.finished, Realignment.homing.getModeAfterEnd());
    try testing.expectEqual(.finished, Realignment.capped_23.getModeAfterEnd());
    try testing.expectEqual(.finished, Realignment.one_sided_left.getModeAfterEnd());
    try testing.expectEqual(
        .gradual_front_or_back_10_with_budget,
        Realignment.gradual_front_or_back_10_with_budget.getModeAfterEnd(),
    );
    try testing.expectEqual(.proportional_1_10th, Realignment.proportional_1_10th.getModeAfterEnd());
    try testing.expectEqual(.none, Realignment.none.getModeAfterEnd());
}

test "Realignment.getModeAfterBudget should return correct value" {
    try testing.expectEqual(.post_active, Realignment.standard_half.getModeAfterBudget());
    try testing.expectEqual(.post_active, Realignment.slow_plus.getModeAfterBudget());
    try testing.expectEqual(.post_active, Realignment.homing_front_or_back_with_movement.getModeAfterBudget());
    try testing.expectEqual(.finished, Realignment.homing.getModeAfterBudget());
    try testing.expectEqual(.post_active, Realignment.capped_23.getModeAfterBudget());
    try testing.expectEqual(.post_active, Realignment.one_sided_right.getModeAfterBudget());
    try testing.expectEqual(.finished, Realignment.gradual_front_or_back_10_with_budget.getModeAfterBudget());
    try testing.expectEqual(.gradual_front_or_back_10, Realignment.gradual_front_or_back_10.getModeAfterBudget());
    try testing.expectEqual(.none, Realignment.none.getModeAfterBudget());
}

test "RealignmentSpeed.getFractionByDistance should return correct value" {
    try testing.expectEqual(10, RealignmentSpeed.getFractionByDistance(0));
    try testing.expectEqual(8, RealignmentSpeed.getFractionByDistance(100));
    try testing.expectEqual(7, RealignmentSpeed.getFractionByDistance(200));
    try testing.expectEqual(5, RealignmentSpeed.getFractionByDistance(400));
}

test "predictBodyRotation should return null when inputs are missing" {
    const player = model.Player{
        .realignment = .none,
        .fixed_turn = .none,
        .body_rotation = 0,
        .movement_rotation = 0,
        .root_position = .fromArray(.{ 0, 0, 0 }),
        .posture = .standing,
        .animation_frame = 1,
        .animation_active_start = 0,
        .animation_total_frames = 40,
        .animation_length = 40,
    };
    const opponent = model.Player{ .root_position = .fromArray(.{ 100, 0, 0 }) };
    const previous = model.Player{ .root_position = .fromArray(.{ 0, 0, 0 }) };
    try testing.expect(predictBodyRotation(&player, &opponent, &previous) != null);
    try testing.expectEqual(null, predictBodyRotation(&.{}, &opponent, &previous));
    try testing.expectEqual(null, predictBodyRotation(&player, &.{}, &previous));
    try testing.expectEqual(null, predictBodyRotation(&player, &opponent, &.{}));
}

test "predictBodyRotation should keep body rotation when nothing turns" {
    const player = model.Player{
        .realignment = .none,
        .fixed_turn = .none,
        .body_rotation = std.math.degreesToRadians(30),
        .movement_rotation = 0,
        .root_position = .fromArray(.{ 0, 0, 0 }),
        .posture = .standing,
        .animation_frame = 1,
        .animation_active_start = 0,
        .animation_total_frames = 40,
        .animation_length = 40,
    };
    const opponent = model.Player{ .root_position = .fromArray(.{ 100, 0, 0 }) };
    const previous = model.Player{ .root_position = .fromArray(.{ 0, 0, 0 }) };
    const prediction = predictBodyRotation(&player, &opponent, &previous);
    try testing.expectApproxEqAbs(std.math.degreesToRadians(30), prediction.?, 0.0001);
}

test "predictBodyRotation should spread standard realignment to land on opponent at active start" {
    const player = model.Player{
        .realignment = .standard,
        .fixed_turn = .none,
        .body_rotation = std.math.degreesToRadians(30),
        .movement_rotation = 0,
        .root_position = .fromArray(.{ 0, 0, 0 }),
        .posture = .standing,
        .animation_frame = 1,
        .animation_active_start = 11,
        .animation_total_frames = 40,
        .animation_length = 40,
    };
    const opponent = model.Player{ .root_position = .fromArray(.{ 100, 0, 0 }) };
    const previous = model.Player{ .root_position = .fromArray(.{ 0, 0, 0 }) };
    const prediction = predictBodyRotation(&player, &opponent, &previous);
    try testing.expectApproxEqAbs(0, prediction.?, 0.0001);
}

test "predictBodyRotation should limit standard realignment by early and late caps" {
    const player = model.Player{
        .realignment = .standard,
        .fixed_turn = .none,
        .body_rotation = std.math.degreesToRadians(90),
        .movement_rotation = 0,
        .root_position = .fromArray(.{ 0, 0, 0 }),
        .posture = .standing,
        .animation_frame = 1,
        .animation_active_start = 11,
        .animation_total_frames = 40,
        .animation_length = 40,
    };
    const opponent = model.Player{ .root_position = .fromArray(.{ 100, 0, 0 }) };
    const previous = model.Player{ .root_position = .fromArray(.{ 0, 0, 0 }) };
    // Frames 2-7 turn 3° each, frames 8-11 turn 14° each: 90 - 18 - 56 = 16.
    const prediction = predictBodyRotation(&player, &opponent, &previous);
    try testing.expectApproxEqAbs(std.math.degreesToRadians(16), prediction.?, 0.0001);
}

test "predictBodyRotation should stop standard realignment at budget limit" {
    var player = model.Player{
        .realignment = .standard,
        .fixed_turn = .none,
        .body_rotation = std.math.degreesToRadians(150),
        .movement_rotation = 0,
        .root_position = .fromArray(.{ 0, 0, 0 }),
        .posture = .standing,
        .animation_frame = 7,
        .animation_active_start = 30,
        .animation_total_frames = 40,
        .animation_length = 40,
    };
    const opponent = model.Player{ .root_position = .fromArray(.{ 100, 0, 0 }) };
    const previous = model.Player{ .root_position = .fromArray(.{ 0, 0, 0 }) };
    const full_budget = predictBodyRotation(&player, &opponent, &previous);
    try testing.expectApproxEqAbs(std.math.degreesToRadians(30), full_budget.?, 0.0001);

    player.realignment_budget = .{ .used = std.math.degreesToRadians(-100), .limit = std.math.degreesToRadians(120) };
    const partial_budget = predictBodyRotation(&player, &opponent, &previous);
    try testing.expectApproxEqAbs(std.math.degreesToRadians(130), partial_budget.?, 0.0001);
}

test "predictBodyRotation should apply airborne cap" {
    const player = model.Player{
        .realignment = .standard,
        .fixed_turn = .none,
        .body_rotation = std.math.degreesToRadians(30),
        .movement_rotation = 0,
        .root_position = .fromArray(.{ 0, 0, 0 }),
        .posture = .airborne,
        .animation_frame = 1,
        .animation_active_start = 11,
        .animation_total_frames = 40,
        .animation_length = 40,
    };
    const opponent = model.Player{ .root_position = .fromArray(.{ 100, 0, 0 }) };
    const previous = model.Player{ .root_position = .fromArray(.{ 0, 0, 0 }) };
    const prediction = predictBodyRotation(&player, &opponent, &previous);
    try testing.expectApproxEqAbs(std.math.degreesToRadians(20), prediction.?, 0.0001);
}

test "predictBodyRotation should apply full fixed turn step while remaining frames are positive" {
    const player = model.Player{
        .realignment = .none,
        .fixed_turn = .{ .ongoing = .{ .speed = std.math.degreesToRadians(2), .remaining_frames = 4.5 } },
        .body_rotation = 0,
        .movement_rotation = 0,
        .root_position = .fromArray(.{ 0, 0, 0 }),
        .posture = .standing,
        .animation_frame = 1,
        .animation_active_start = 0,
        .animation_total_frames = 40,
        .animation_length = 40,
    };
    const opponent = model.Player{ .root_position = .fromArray(.{ 100, 0, 0 }) };
    const previous = model.Player{ .root_position = .fromArray(.{ 0, 0, 0 }) };
    const prediction = predictBodyRotation(&player, &opponent, &previous);
    try testing.expectApproxEqAbs(std.math.degreesToRadians(10), prediction.?, 0.0001);
}

test "predictBodyRotation should let face movement override fixed turn" {
    const player = model.Player{
        .realignment = .face_movement,
        .fixed_turn = .{ .ongoing = .{ .speed = std.math.degreesToRadians(2), .remaining_frames = 5 } },
        .body_rotation = 0,
        .movement_rotation = std.math.degreesToRadians(45),
        .root_position = .fromArray(.{ 0, 0, 0 }),
        .posture = .standing,
        .animation_frame = 1,
        .animation_active_start = 0,
        .animation_total_frames = 40,
        .animation_length = 40,
    };
    const opponent = model.Player{ .root_position = .fromArray(.{ 100, 0, 0 }) };
    const previous = model.Player{ .root_position = .fromArray(.{ 0, 0, 0 }) };
    const prediction = predictBodyRotation(&player, &opponent, &previous);
    try testing.expectApproxEqAbs(std.math.degreesToRadians(45), prediction.?, 0.0001);
}

test "predictBodyRotation should pick proportional offset side from sideways speed" {
    const player = model.Player{
        .realignment = .proportional_offset_1_5th,
        .fixed_turn = .none,
        .body_rotation = 0,
        .movement_rotation = 0,
        .root_position = .fromArray(.{ 0, 0, 0 }),
        .posture = .standing,
        .animation_frame = 1,
        .animation_active_start = 0,
        .animation_total_frames = 200,
        .animation_length = 200,
    };
    const opponent = model.Player{ .root_position = .fromArray(.{ 100, 0, 0 }) };
    const previous_positive = model.Player{ .root_position = .fromArray(.{ 0, -1, 0 }) };
    const previous_negative = model.Player{ .root_position = .fromArray(.{ 0, 1, 0 }) };
    const previous_standing = model.Player{ .root_position = .fromArray(.{ 0, 0, 0 }) };
    const positive = predictBodyRotation(&player, &opponent, &previous_positive);
    const negative = predictBodyRotation(&player, &opponent, &previous_negative);
    const standing = predictBodyRotation(&player, &opponent, &previous_standing);
    try testing.expectApproxEqAbs(std.math.degreesToRadians(-10), positive.?, 0.0001);
    try testing.expectApproxEqAbs(std.math.degreesToRadians(10), negative.?, 0.0001);
    try testing.expectApproxEqAbs(std.math.degreesToRadians(10), standing.?, 0.0001);
}

test "predictBodyRotation should turn proportional realignment body to the new movement direction" {
    const player = model.Player{
        .realignment = .proportional_1_5th,
        .fixed_turn = .none,
        .body_rotation = std.math.degreesToRadians(30),
        .movement_rotation = std.math.degreesToRadians(30),
        .root_position = .fromArray(.{ 0, 0, 0 }),
        .posture = .standing,
        .animation_frame = 1,
        .animation_active_start = 0,
        .animation_total_frames = 2,
        .animation_length = 2,
    };
    const opponent = model.Player{ .root_position = .fromArray(.{ 100, 0, 0 }) };
    const previous = model.Player{ .root_position = .fromArray(.{ 0, 0, 0 }) };
    const prediction = predictBodyRotation(&player, &opponent, &previous);
    try testing.expectApproxEqAbs(std.math.degreesToRadians(24), prediction.?, 0.0001);
}

test "predictBodyRotation should pick arc side from sideways speed" {
    const player = model.Player{
        .realignment = .arc_front_or_back_25,
        .fixed_turn = .none,
        .body_rotation = 0,
        .movement_rotation = 0,
        .root_position = .fromArray(.{ 0, 0, 0 }),
        .posture = .standing,
        .animation_frame = 1,
        .animation_active_start = 0,
        .animation_total_frames = 2,
        .animation_length = 2,
    };
    const opponent = model.Player{ .root_position = .fromArray(.{ 100, 0, 0 }) };
    const previous_positive = model.Player{ .root_position = .fromArray(.{ 0, -1, 0 }) };
    const previous_negative = model.Player{ .root_position = .fromArray(.{ 0, 1, 0 }) };
    const positive = predictBodyRotation(&player, &opponent, &previous_positive);
    const negative = predictBodyRotation(&player, &opponent, &previous_negative);
    // On the last frame the arc direction is 25° to the side and the body moves 1/5 of the way there.
    try testing.expectApproxEqAbs(std.math.degreesToRadians(-5), positive.?, 0.0001);
    try testing.expectApproxEqAbs(std.math.degreesToRadians(5), negative.?, 0.0001);
}

test "predictBodyRotation should continue capped realignment with post active after budget runs out" {
    const player = model.Player{
        .realignment = .capped_14,
        .realignment_budget = .{ .used = std.math.degreesToRadians(-118), .limit = std.math.degreesToRadians(120) },
        .fixed_turn = .none,
        .body_rotation = std.math.degreesToRadians(30),
        .movement_rotation = 0,
        .root_position = .fromArray(.{ 0, 0, 0 }),
        .posture = .standing,
        .animation_frame = 10,
        .animation_active_start = 10,
        .animation_total_frames = 40,
        .animation_length = 40,
    };
    const opponent = model.Player{ .root_position = .fromArray(.{ 100, 0, 0 }) };
    const previous = model.Player{ .root_position = .fromArray(.{ 0, 0, 0 }) };
    // Frame 11 uses the last 2° of the budget, post active re-aims from frame 15 and reaches the opponent at frame 40.
    const prediction = predictBodyRotation(&player, &opponent, &previous);
    try testing.expectApproxEqAbs(0, prediction.?, 0.0001);
}

test "predictBodyRotation should re-aim post active realignment while airborne" {
    const player = model.Player{
        .realignment = .post_active,
        .fixed_turn = .none,
        .body_rotation = std.math.degreesToRadians(30),
        .movement_rotation = 0,
        .root_position = .fromArray(.{ 0, 0, 0 }),
        .posture = .airborne,
        .animation_frame = 9,
        .animation_active_start = 5,
        .animation_total_frames = 40,
        .animation_length = 40,
    };
    const opponent = model.Player{ .root_position = .fromArray(.{ 100, 0, 0 }) };
    const previous = model.Player{ .root_position = .fromArray(.{ 0, 0, 0 }) };
    const prediction = predictBodyRotation(&player, &opponent, &previous);
    try testing.expectApproxEqAbs(0, prediction.?, 0.0001);
}

test "predictBodyRotation should simulate until active start during startup" {
    const player = model.Player{
        .realignment = .none,
        .fixed_turn = .{ .ongoing = .{ .speed = std.math.degreesToRadians(2), .remaining_frames = 20 } },
        .body_rotation = 0,
        .movement_rotation = 0,
        .root_position = .fromArray(.{ 0, 0, 0 }),
        .posture = .standing,
        .animation_frame = 1,
        .animation_active_start = 5,
        .animation_total_frames = 40,
        .animation_length = 40,
    };
    const opponent = model.Player{ .root_position = .fromArray(.{ 100, 0, 0 }) };
    const previous = model.Player{ .root_position = .fromArray(.{ 0, 0, 0 }) };
    const prediction = predictBodyRotation(&player, &opponent, &previous);
    try testing.expectApproxEqAbs(std.math.degreesToRadians(8), prediction.?, 0.0001);
}

test "predictBodyRotation should simulate until total frames after startup" {
    const player = model.Player{
        .realignment = .none,
        .fixed_turn = .{ .ongoing = .{ .speed = std.math.degreesToRadians(1), .remaining_frames = 100 } },
        .body_rotation = 0,
        .movement_rotation = 0,
        .root_position = .fromArray(.{ 0, 0, 0 }),
        .posture = .standing,
        .animation_frame = 6,
        .animation_active_start = 5,
        .animation_total_frames = 20,
        .animation_length = 30,
    };
    const opponent = model.Player{ .root_position = .fromArray(.{ 100, 0, 0 }) };
    const previous = model.Player{ .root_position = .fromArray(.{ 0, 0, 0 }) };
    const prediction = predictBodyRotation(&player, &opponent, &previous);
    try testing.expectApproxEqAbs(std.math.degreesToRadians(14), prediction.?, 0.0001);
}

test "predictBodyRotation should simulate until animation length in delayed recovery" {
    const player = model.Player{
        .realignment = .none,
        .fixed_turn = .{ .ongoing = .{ .speed = std.math.degreesToRadians(1), .remaining_frames = 100 } },
        .body_rotation = 0,
        .movement_rotation = 0,
        .root_position = .fromArray(.{ 0, 0, 0 }),
        .posture = .standing,
        .animation_frame = 25,
        .animation_active_start = 5,
        .animation_total_frames = 20,
        .animation_length = 30,
    };
    const opponent = model.Player{ .root_position = .fromArray(.{ 100, 0, 0 }) };
    const previous = model.Player{ .root_position = .fromArray(.{ 0, 0, 0 }) };
    const prediction = predictBodyRotation(&player, &opponent, &previous);
    try testing.expectApproxEqAbs(std.math.degreesToRadians(5), prediction.?, 0.0001);
}

test "predictBodyRotation should stop gradual front or back 10 realignment with budget at budget limit" {
    const player = model.Player{
        .realignment = .gradual_front_or_back_10_with_budget,
        .realignment_budget = .{ .used = std.math.degreesToRadians(-175), .limit = std.math.degreesToRadians(180) },
        .fixed_turn = .none,
        .body_rotation = std.math.degreesToRadians(30),
        .movement_rotation = 0,
        .root_position = .fromArray(.{ 0, 0, 0 }),
        .posture = .standing,
        .animation_frame = 10,
        .animation_active_start = 0,
        .animation_total_frames = 20,
        .animation_length = 20,
    };
    const opponent = model.Player{ .root_position = .fromArray(.{ 100, 0, 0 }) };
    const previous = model.Player{ .root_position = .fromArray(.{ 0, 0, 0 }) };
    // The first 10° step is cut to the 5° left in the budget, then the realignment is finished.
    const prediction = predictBodyRotation(&player, &opponent, &previous);
    try testing.expectApproxEqAbs(std.math.degreesToRadians(25), prediction.?, 0.0001);
}

test "predictBodyRotation should not turn slow realignment while fixed turn is ongoing" {
    const player = model.Player{
        .realignment = .slow,
        .fixed_turn = .{ .ongoing = .{ .speed = std.math.degreesToRadians(2), .remaining_frames = 20 } },
        .body_rotation = 0,
        .movement_rotation = 0,
        .root_position = .fromArray(.{ 0, 0, 0 }),
        .posture = .standing,
        .animation_frame = 1,
        .animation_active_start = 10,
        .animation_total_frames = 40,
        .animation_length = 40,
    };
    const opponent = model.Player{ .root_position = .fromArray(.{ 100, 0, 0 }) };
    const previous = model.Player{ .root_position = .fromArray(.{ 0, 0, 0 }) };
    const prediction = predictBodyRotation(&player, &opponent, &previous);
    try testing.expectApproxEqAbs(std.math.degreesToRadians(18), prediction.?, 0.0001);
}

test "predictBodyRotation should continue with post active after one sided budget runs out" {
    const player = model.Player{
        .realignment = .one_sided_left,
        .fixed_turn = .none,
        .body_rotation = std.math.degreesToRadians(60),
        .movement_rotation = 0,
        .root_position = .fromArray(.{ 0, 0, 0 }),
        .posture = .standing,
        .animation_frame = 1,
        .animation_active_start = 30,
        .animation_total_frames = 60,
        .animation_length = 60,
    };
    const opponent = model.Player{ .root_position = .fromArray(.{ 100, 0, 0 }) };
    const previous = model.Player{ .root_position = .fromArray(.{ 0, 0, 0 }) };
    // The 20° budget runs out on frame 11, before the gradual phase starts on frame 22. Post active re-aims only after active.
    const prediction = predictBodyRotation(&player, &opponent, &previous);
    try testing.expectApproxEqAbs(std.math.degreesToRadians(40), prediction.?, 0.0001);
}

test "predictBodyRotation should turn one sided realignment gradually from 8 frames before active" {
    const player = model.Player{
        .realignment = .one_sided_right,
        .fixed_turn = .none,
        .body_rotation = std.math.degreesToRadians(30),
        .movement_rotation = 0,
        .root_position = .fromArray(.{ 0, 0, 0 }),
        .posture = .standing,
        .animation_frame = 4,
        .animation_active_start = 10,
        .animation_total_frames = 60,
        .animation_length = 60,
    };
    const opponent = model.Player{ .root_position = .fromArray(.{ 100, 0, 0 }) };
    const previous = model.Player{ .root_position = .fromArray(.{ 0, 0, 0 }) };
    // Frames 5 and 6 turn the max 10°, frame 7 turns 7/8 of the remaining 10°, frame 8 the rest.
    const prediction = predictBodyRotation(&player, &opponent, &previous);
    try testing.expectApproxEqAbs(0, prediction.?, 0.0001);
}
