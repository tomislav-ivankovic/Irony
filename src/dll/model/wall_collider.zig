const std = @import("std");
const sdk = @import("../../sdk/root.zig");

pub const WallColliderId = enum {
    lower_torso,
    left_ankle,
    right_ankle,
    left_hand,
    right_hand,
    neck,
};

pub const WallCollider = struct {
    center: sdk.math.Vec3,
    radius: f32,
};

pub const WallColliders = std.EnumArray(WallColliderId, WallCollider);
