const std = @import("std");
const sdk = @import("../../sdk/root.zig");

pub const PlayerColliderId = enum {
    neck,
    left_elbow,
    right_elbow,
    lower_torso,
    left_knee,
    right_knee,
    left_ankle,
    right_ankle,
};

pub const PlayerCollider = sdk.math.Sphere;

pub const PlayerColliders = std.EnumArray(PlayerColliderId, PlayerCollider);
