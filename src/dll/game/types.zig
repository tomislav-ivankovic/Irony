const std = @import("std");
const build_info = @import("build_info");
const w32 = @import("win32").everything;
const sdk = @import("../../sdk/root.zig");
const game = @import("root.zig");

const Bool = sdk.memory.Boolean(.{});
const Bool32 = sdk.memory.Boolean(.{ .BackingInt = u32 });
const Pointer = sdk.memory.Pointer;
const Converted = sdk.memory.ConvertedValue;

fn field(
    comptime offset: ?usize,
    comptime name: [:0]const u8,
    comptime Type: type,
    comptime default_value_ptr: ?*const Type,
) sdk.memory.StructWithOffsetsMember {
    return .{
        .offset = offset,
        .name = name,
        .type = Type,
        .default_value_ptr = @ptrCast(default_value_ptr),
    };
}

pub fn Version(comptime game_id: build_info.Game) type {
    return switch (game_id) {
        .t7 => [5]u8,
        .t8 => [64]u8,
    };
}

pub const PlayerId = enum(u8) {
    player_1 = 0,
    player_2 = 1,
    _,
};

pub const PlayerSide = enum(u32) {
    left = 0,
    right = 1,
    _,
};

pub const InputSide = enum(u8) {
    left = 0,
    right = 1,
    _,
};

// MovesetExtractor: VUNL
pub const StateFlags = sdk.memory.Bitfield(u32, &.{
    .{ .name = "crouching", .backing_value = 1 },
    .{ .name = "standing_or_airborne", .backing_value = 2 },
    .{ .name = "being_juggled_or_downed", .backing_value = 4 },
    .{ .name = "blocking_lows", .backing_value = 8 },
    .{ .name = "blocking_mids", .backing_value = 16 },
    .{ .name = "wants_to_crouch", .backing_value = 32 },
    .{ .name = "standing_or_airborne_and_not_juggled", .backing_value = 64 },
    .{ .name = "downed", .backing_value = 128 },
    .{ .name = "neutral_blocking", .backing_value = 256 },
    .{ .name = "face_down", .backing_value = 512 },
    .{ .name = "being_juggled", .backing_value = 1024 },
    .{ .name = "not_blocking_or_neutral_blocking", .backing_value = 2048 },
    .{ .name = "blocking", .backing_value = 4096 },
    .{ .name = "juggled_downed_or_invincible", .backing_value = 8192 },
    .{ .name = "airborne_move_or_downed", .backing_value = 16384 },
    .{ .name = "low_crushing_move", .backing_value = 32768 },
    .{ .name = "forward_move_modifier", .backing_value = 65536 },
    .{ .name = "crouched_but_not_fully", .backing_value = 262144 },
});

pub const CancelFlags = sdk.memory.Bitfield(u16, &.{
    .{ .name = "can_interact", .backing_value = 1 },
    .{ .name = "can_cancel_recovery", .backing_value = 256 },
});

// MovesetExtractor: req
pub const CancelRequirement = enum(u32) {
    throw_escape_press_1 = 0x83, // MovesetExtractor: Pressed ONLY LP (1)
    throw_escape_press_2 = 0x84, // MovesetExtractor: Pressed ONLY RP (2)
    throw_escape_press_1_plus_2 = 0x85, // MovesetExtractor: Pressed ONLY RP+LP (1+2)
    throw_escape_hold = 0x87,
    _,
};

pub const CancelRequirements = packed struct {
    throw_escape_press_1: bool = false,
    throw_escape_press_2: bool = false,
    throw_escape_press_1_plus_2: bool = false,
    throw_escape_hold: bool = false,
};

pub const ThrowEscapeInput = enum(u32) {
    none = 0xC000001D,
    press_1 = 0xD000001C,
    press_2 = 0xE000001F,
    press_1_plus_2 = 0xF000001E,
    hold_1 = 0x90000018,
    hold_2 = 0xA000001B,
    hold_1_plus_2 = 0xB000001A,
    _,
};

pub const ThrowEscapeFlags = sdk.memory.Bitfield(u32, &.{
    .{ .name = "escape_success", .backing_value = 2048 },
});

pub const EncryptedAttackType = enum(u32) {
    not_attack = 0xC000001D,
    high = 0xA000050F,
    mid = 0x8000020A,
    low = 0x20000112,
    special_low = 0x60000402,
    unblockable_high = 0x2000081B,
    unblockable_mid = 0xC000071A,
    unblockable_low = 0x2000091A,
    throw = 0x60000A1D,
    projectile = 0x10000302,
    antiair_only = 0x10000B1A,
    _,
};

pub const AttackType = enum(u16) {
    not_attack = 0x000,
    low = 0x10F,
    mid = 0x217,
    projectile = 0x31F,
    special_low = 0x41F,
    high = 0x512,
    unblockable_mid = 0x707,
    unblockable_high = 0x806,
    unblockable_low = 0x907,
    throw = 0xA00,
    antiair_only = 0xB07,
    _,
};

pub const HitOutcome = enum(u32) {
    none = 0,
    blocked_standing = 1,
    blocked_crouching = 2,
    juggle = 3,
    screw = 4,
    unknown_screw_5 = 5,
    unknown_6 = 6,
    unknown_screw_7 = 7,
    grounded_face_down = 8,
    grounded_face_up = 9,
    counter_hit_standing = 10,
    counter_hit_crouching = 11,
    normal_hit_standing = 12,
    normal_hit_crouching = 13,
    normal_hit_standing_left = 14,
    normal_hit_crouching_left = 15,
    normal_hit_standing_back = 16,
    normal_hit_crouching_back = 17,
    normal_hit_standing_right = 18,
    normal_hit_crouching_right = 19,
    _,
};

pub const SimpleState = enum(u32) {
    standing_forward = 1,
    standing_back = 2,
    standing = 3,
    steve = 4,
    crouch_forward = 5,
    crouch_back = 6,
    crouch = 7,
    ground_face_up = 12,
    ground_face_down = 13,
    juggled = 14,
    knockdown = 15,
    airborne_16 = 16,
    airborne_17 = 17,
    off_axis_getup = 8,
    wall_splat_18 = 18,
    wall_splat_19 = 19,
    invincible = 20,
    airborne_23 = 23,
    airborne_24 = 24,
    airborne = 25,
    airborne_26 = 26,
    airborne_27 = 27,
    airborne_28 = 28,
    _,
};

pub const RealignmentMode = enum(u32) {
    face_movement = 0x00,
    homing_front_or_back_with_movement = 0x01,
    homing = 0x02,
    standard = 0x03,
    standard_with_movement = 0x04,
    standard_half = 0x05,
    standard_with_movement_6 = 0x06,
    slow = 0x07,
    standard_back = 0x08,
    standard_half_back = 0x09,
    post_active = 0x0A,
    gradual_front_or_back_5 = 0x0B,
    gradual_front_or_back_10 = 0x0C,
    gradual_12 = 0x0D,
    gradual_front_or_back_8_with_movement_far = 0x0E,
    arc_front_or_back_25 = 0x0F,
    no_turn_10 = 0x10,
    finished = 0x11,
    proportional_1_40th = 0x12,
    proportional_1_30th = 0x13,
    proportional_1_20th = 0x14,
    proportional_1_10th = 0x15,
    proportional_1_5th = 0x16,
    proportional_by_distance = 0x17,
    proportional_offset_1_40th = 0x18,
    proportional_offset_1_30th = 0x19,
    proportional_offset_1_20th = 0x1A,
    proportional_offset_1_10th = 0x1B,
    proportional_offset_1_5th = 0x1C,
    proportional_offset_by_distance = 0x1D,
    capped_3_tracks_side_movement = 0x1E,
    capped_4_tracks_side_movement = 0x1F,
    capped_7_tracks_side_movement = 0x20,
    capped_14_tracks_side_movement = 0x21,
    capped_23_tracks_side_movement = 0x22,
    capped_3 = 0x23,
    capped_4 = 0x24,
    capped_7 = 0x25,
    capped_14 = 0x26,
    capped_23 = 0x27,
    capped_3_with_movement_tracks_side_movement = 0x28,
    capped_4_with_movement_tracks_side_movement = 0x29,
    capped_7_with_movement_tracks_side_movement = 0x2A,
    capped_14_with_movement_tracks_side_movement = 0x2B,
    capped_23_with_movement_tracks_side_movement = 0x2C,
    capped_3_with_movement = 0x2D,
    capped_4_with_movement = 0x2E,
    capped_7_with_movement = 0x2F,
    capped_14_with_movement = 0x30,
    capped_23_with_movement = 0x31,
    face_world_origin = 0x32,
    no_turn_33 = 0x33,
    no_turn_34 = 0x34,
    no_turn_35 = 0x35,
    slow_plus = 0x36, // T8 only
    one_sided_left = 0x37, // T8 only
    one_sided_right = 0x38, // T8 only
    _,
};

pub fn HitFlags(comptime game_id: build_info.Game) type {
    return switch (game_id) {
        .t7 => sdk.memory.Bitfield(u32, &.{
            .{ .name = "floatable", .backing_value = 262144 },
        }),
        .t8 => sdk.memory.Bitfield(u32, &.{
            .{ .name = "floatable", .backing_value = 2097152 },
        }),
    };
}

pub fn AttackInput(comptime game_id: build_info.Game) type {
    return packed struct(u32) {
        pressed: Buttons = .{},
        _padding_1: u1 = 0,
        down: Buttons = .{},
        _padding_2: u1 = 0,
        up: Buttons = .{},
        _padding_3: u6 = 0,

        pub const Buttons = switch (game_id) {
            .t7 => packed struct(u8) {
                button_1: bool = false,
                button_2: bool = false,
                button_3: bool = false,
                button_4: bool = false,
                rage: bool = false,
                _padding: u3 = 0,
            },
            .t8 => packed struct(u8) {
                button_1: bool = false,
                button_2: bool = false,
                button_3: bool = false,
                button_4: bool = false,
                heat: bool = false,
                special_style: bool = false,
                rage: bool = false,
                _padding: u1 = 0,
            },
        };
    };
}

pub const DirectionalInput = extern struct {
    down: Direction = .neutral,
    pressed: Direction = .none,

    pub const Direction = enum(u32) {
        none = 1,
        down_back = 2,
        down = 4,
        down_forward = 8,
        back = 16,
        neutral = 32,
        forward = 64,
        up_back = 128,
        up = 256,
        up_forward = 512,
        _,
    };
};

pub fn Input(comptime game_id: build_info.Game) type {
    return switch (game_id) {
        .t7 => sdk.memory.Bitfield(u32, &.{
            .{ .name = "up", .backing_value = 1 },
            .{ .name = "down", .backing_value = 2 },
            .{ .name = "left", .backing_value = 4 },
            .{ .name = "right", .backing_value = 8 },
            .{ .name = "special_style", .backing_value = 256 },
            .{ .name = "rage", .backing_value = 512 },
            .{ .name = "button_3", .backing_value = 4096 },
            .{ .name = "button_4", .backing_value = 8192 },
            .{ .name = "button_1", .backing_value = 16384 },
            .{ .name = "button_2", .backing_value = 32768 },
        }),
        .t8 => sdk.memory.Bitfield(u32, &.{
            .{ .name = "up", .backing_value = 1 },
            .{ .name = "down", .backing_value = 2 },
            .{ .name = "left", .backing_value = 4 },
            .{ .name = "right", .backing_value = 8 },
            .{ .name = "special_style", .backing_value = 256 },
            .{ .name = "heat", .backing_value = 512 },
            .{ .name = "rage", .backing_value = 2048 },
            .{ .name = "button_3", .backing_value = 4096 },
            .{ .name = "button_4", .backing_value = 8192 },
            .{ .name = "button_1", .backing_value = 16384 },
            .{ .name = "button_2", .backing_value = 32768 },
        }),
    };
}

pub const HitLinePoint = extern struct {
    position: sdk.math.Vec3 = .zero,
    _padding: f32 = 0,

    comptime {
        std.debug.assert(@sizeOf(@This()) == 16);
    }
};

pub fn HitLine(comptime game_id: build_info.Game) type {
    return switch (game_id) {
        .t7 => extern struct {
            point_1: HitLinePoint = .{},
            point_2: HitLinePoint = .{},
            sweep_start: HitLinePoint = .{},

            comptime {
                std.debug.assert(@sizeOf(@This()) == 48);
            }
        },
        .t8 => extern struct {
            point_1: HitLinePoint = .{},
            point_2: HitLinePoint = .{},
            sweep_start: HitLinePoint = .{},
            half_thickness: f32 = 0,
            vertical_height: f32 = 0,
            ignore: Bool = .false,
            _padding: [7]u8 = @splat(0),

            comptime {
                std.debug.assert(@sizeOf(@This()) == 64);
            }
        },
    };
}

pub fn HitLines(comptime game_id: build_info.Game) type {
    const len = switch (game_id) {
        .t7 => 4,
        .t8 => 16,
    };
    return [len]Converted(
        HitLine(game_id),
        HitLine(game_id),
        game.hitLineToUnrealSpace(game_id),
        game.hitLineFromUnrealSpace(game_id),
    );
}
comptime {
    std.debug.assert(@sizeOf(HitLines(.t7)) == 192);
    std.debug.assert(@sizeOf(HitLines(.t8)) == 1024);
}

pub fn LineProjectile(comptime game_id: build_info.Game) type {
    const ConvertedHitLine = Converted(
        HitLine(game_id),
        HitLine(game_id),
        game.hitLineToUnrealSpace(game_id),
        game.hitLineFromUnrealSpace(game_id),
    );
    const size = switch (game_id) {
        .t7 => 0xF0,
        .t8 => 0x120,
    };
    return sdk.memory.StructWithOffsets(size, &.{
        field(0x04, "lifetime", i32, &0),
        field(0x0C, "attack_type", AttackType, &.not_attack),
        field(0x10, "death_timer", i32, &0),
        field(0x14, "death_duration", i32, &0),
        field(0x28, "uses_death_duration", Bool, &.false),
        field(0x90, "hit_line", ConvertedHitLine, &.fromRaw(.{})),
    });
}

pub fn LineProjectiles(comptime game_id: build_info.Game) type {
    return [5]LineProjectile(game_id);
}

pub const ObjectProjectileShape = enum(u32) {
    sphere = 0,
    cylinder = 1,
    box = 2, // Only in T8.
    _,
};

pub fn ObjectProjectileData(comptime game_id: build_info.Game) type {
    const Size = struct {
        fn call(comptime len: usize) type {
            return Converted(
                sdk.math.Vector(len, i32),
                sdk.math.Vector(len, f32),
                game.convertEachVectorElement(len, game.composeConversions(.{
                    game.intToFloat(i32, f32),
                    game.scaleToUnrealSpace,
                })),
                game.convertEachVectorElement(len, game.composeConversions(.{
                    game.scaleFromUnrealSpace,
                    game.floatToInt(f32, i32),
                })),
            );
        }
    }.call;
    return switch (game_id) {
        .t7 => sdk.memory.StructWithOffsets(null, &.{
            field(0x2C, "shape", ObjectProjectileShape, &.sphere),
            // Sphere: radius. Cylinder: radius, half height.
            field(0x30, "size", Size(2), &.fromRaw(.zero)),
            field(0x38, "attack_type", AttackType, &.not_attack),
            field(0x70, "hits_own_team", Bool32, &.false),
            field(0x74, "hits_other_team", Bool32, &.false),
        }),
        .t8 => sdk.memory.StructWithOffsets(null, &.{
            field(0x2C, "shape", ObjectProjectileShape, &.sphere),
            // Sphere: radius. Cylinder: radius, half height. Box: half width, half height, half depth.
            field(0x30, "size", Size(3), &.fromRaw(.zero)),
            field(0x3C, "attack_type", AttackType, &.not_attack),
            field(0xA0, "hits_own_team", Bool32, &.false),
            field(0xA4, "hits_other_team", Bool32, &.false),
        }),
    };
}

pub fn ObjectProjectile(comptime game_id: build_info.Game) type {
    const Vector = Converted(sdk.math.Vec3, sdk.math.Vec3, game.pointToUnrealSpace, game.pointFromUnrealSpace);
    const Rotation = Converted(u16, f32, game.u16ToRadians, game.u16FromRadians);
    const Data = Pointer(ObjectProjectileData(game_id));
    return switch (game_id) {
        .t7 => sdk.memory.StructWithOffsets(0x90, &.{
            field(0x00, "position", Vector, &.fromRaw(.zero)),
            field(0x10, "velocity", Vector, &.fromRaw(.zero)),
            field(0x28, "data", Data, &.fromPointer(null)),
            field(0x30, "remaining_hits", i32, &0),
            field(0x34, "lifetime", f32, &0),
            field(0x3C, "delay", f32, &0),
            field(0x40, "has_hit", Bool, &.false),
            field(0x45, "is_disabled", Bool, &.false),
            field(0x58, "fallback_data", Data, &.fromPointer(null)),
        }),
        .t8 => sdk.memory.StructWithOffsets(0xD0, &.{
            field(0x00, "position", Vector, &.fromRaw(.zero)),
            field(0x28, "data", Data, &.fromPointer(null)),
            field(0x30, "remaining_hits", i32, &0),
            field(0x34, "lifetime", f32, &0),
            field(0x3C, "delay", f32, &0),
            field(0x40, "has_hit", Bool, &.false),
            field(0x45, "is_disabled", Bool, &.false),
            field(0x68, "fallback_data", Data, &.fromPointer(null)),
            field(0x78, "rotation", Rotation, &.fromRaw(0)),
        }),
    };
}
comptime {
    std.debug.assert(@sizeOf(ObjectProjectile(.t7)) == 0x90);
    std.debug.assert(@sizeOf(ObjectProjectile(.t8)) == 0xD0);
}

pub fn ObjectProjectiles(comptime game_id: build_info.Game) type {
    return [24]ObjectProjectile(game_id);
}

pub fn HurtCylinder(comptime game_id: build_info.Game) type {
    return switch (game_id) {
        .t7 => extern struct {
            center: sdk.math.Vec3 = .zero,
            multiplier: f32 = 0,
            half_height: f32 = 0,
            squared_radius: f32 = 0,
            radius: f32 = 0,
            _padding: f32 = 0,

            comptime {
                std.debug.assert(@sizeOf(@This()) == 32);
            }
        },
        .t8 => extern struct {
            center: sdk.math.Vec3 = .zero,
            multiplier: f32 = 0,
            half_height: f32 = 0,
            squared_radius: f32 = 0,
            radius: f32 = 0,
            disabled: Bool = .false,
            _padding: [35]u8 = @splat(0),

            comptime {
                std.debug.assert(@sizeOf(@This()) == 64);
            }
        },
    };
}

pub fn HurtCylinders(comptime game_id: build_info.Game) type {
    const ConvertedHurtCylinder = Converted(
        HurtCylinder(game_id),
        HurtCylinder(game_id),
        game.hurtCylinderToUnrealSpace(game_id),
        game.hurtCylinderFromUnrealSpace(game_id),
    );
    return switch (game_id) {
        .t7 => extern struct {
            left_ankle: Element = .fromRaw(.{}),
            right_ankle: Element = .fromRaw(.{}),
            left_hand: Element = .fromRaw(.{}),
            right_hand: Element = .fromRaw(.{}),
            left_knee: Element = .fromRaw(.{}),
            right_knee: Element = .fromRaw(.{}),
            left_elbow: Element = .fromRaw(.{}),
            right_elbow: Element = .fromRaw(.{}),
            head: Element = .fromRaw(.{}),
            left_shoulder: Element = .fromRaw(.{}),
            right_shoulder: Element = .fromRaw(.{}),
            upper_torso: Element = .fromRaw(.{}),
            left_pelvis: Element = .fromRaw(.{}),
            right_pelvis: Element = .fromRaw(.{}),

            const Self = @This();
            pub const Element = ConvertedHurtCylinder;

            pub const len = @typeInfo(Self).@"struct".fields.len;

            pub fn asArray(self: anytype) sdk.misc.SelfBasedPointer(@TypeOf(self), Self, [len]Element) {
                return @ptrCast(self);
            }

            comptime {
                std.debug.assert(@sizeOf(Self) == 448);
            }
        },
        .t8 => extern struct {
            left_ankle: Element = .fromRaw(.{}),
            right_ankle: Element = .fromRaw(.{}),
            left_hand: Element = .fromRaw(.{}),
            right_hand: Element = .fromRaw(.{}),
            left_knee: Element = .fromRaw(.{}),
            right_knee: Element = .fromRaw(.{}),
            left_elbow: Element = .fromRaw(.{}),
            right_elbow: Element = .fromRaw(.{}),
            head: Element = .fromRaw(.{}),
            left_shoulder: Element = .fromRaw(.{}),
            right_shoulder: Element = .fromRaw(.{}),
            upper_torso: Element = .fromRaw(.{}),
            unknown: Element = .fromRaw(.{}),
            left_pelvis: Element = .fromRaw(.{}),
            right_pelvis: Element = .fromRaw(.{}),

            const Self = @This();
            pub const Element = ConvertedHurtCylinder;

            pub const len = @typeInfo(Self).@"struct".fields.len;

            pub fn asArray(self: anytype) sdk.misc.SelfBasedPointer(@TypeOf(self), Self, [len]Element) {
                return @ptrCast(self);
            }

            comptime {
                std.debug.assert(@sizeOf(Self) == 960);
            }
        },
    };
}

pub const PlayerCollider = extern struct {
    center: sdk.math.Vec3 = .zero,
    multiplier: f32 = 0,
    radius: f32 = 0,
    _padding: [3]f32 = @splat(0),

    comptime {
        std.debug.assert(@sizeOf(@This()) == 32);
    }
};

pub const PlayerColliders = extern struct {
    neck: Element = .fromRaw(.{}),
    left_elbow: Element = .fromRaw(.{}),
    right_elbow: Element = .fromRaw(.{}),
    lower_torso: Element = .fromRaw(.{}),
    left_knee: Element = .fromRaw(.{}),
    right_knee: Element = .fromRaw(.{}),
    left_ankle: Element = .fromRaw(.{}),
    right_ankle: Element = .fromRaw(.{}),

    const Self = @This();
    pub const Element = Converted(
        PlayerCollider,
        PlayerCollider,
        game.playerColliderToUnrealSpace,
        game.playerColliderFromUnrealSpace,
    );

    pub const len = @typeInfo(Self).@"struct".fields.len;

    pub fn asArray(self: anytype) sdk.misc.SelfBasedPointer(@TypeOf(self), Self, [len]Element) {
        return @ptrCast(self);
    }

    comptime {
        std.debug.assert(@sizeOf(Self) == 256);
    }
};

pub const WallColliderCenter = extern struct {
    center: sdk.math.Vec3 = .zero,
    _padding: f32 = 0,

    comptime {
        std.debug.assert(@sizeOf(@This()) == 16);
    }
};

pub const WallColliderCenters = extern struct {
    lower_torso: Element = .fromRaw(.{}),
    left_ankle: Element = .fromRaw(.{}),
    right_ankle: Element = .fromRaw(.{}),
    left_hand: Element = .fromRaw(.{}),
    right_hand: Element = .fromRaw(.{}),
    neck: Element = .fromRaw(.{}),

    const Self = @This();
    pub const Element = Converted(
        WallColliderCenter,
        WallColliderCenter,
        game.wallColliderCenterToUnrealSpace,
        game.wallColliderCenterFromUnrealSpace,
    );

    pub const len = @typeInfo(Self).@"struct".fields.len;

    pub fn asArray(self: anytype) sdk.misc.SelfBasedPointer(@TypeOf(self), Self, [len]Element) {
        return @ptrCast(self);
    }

    comptime {
        std.debug.assert(@sizeOf(Self) == 96);
    }
};

pub const WallColliderRadii = extern struct {
    lower_torso: Element = .fromRaw(0),
    left_ankle: Element = .fromRaw(0),
    right_ankle: Element = .fromRaw(0),
    left_hand: Element = .fromRaw(0),
    right_hand: Element = .fromRaw(0),
    neck: Element = .fromRaw(0),

    const Self = @This();
    pub const Element = Converted(f32, f32, game.scaleToUnrealSpace, game.scaleFromUnrealSpace);

    pub const len = @typeInfo(Self).@"struct".fields.len;

    pub fn asArray(self: anytype) sdk.misc.SelfBasedPointer(@TypeOf(self), Self, [len]Element) {
        return @ptrCast(self);
    }

    comptime {
        std.debug.assert(@sizeOf(Self) == 24);
    }
};

pub const Health = extern struct {
    value: u32 = 0,
    _padding: u32 = 0,
    encryption_key: u64 = 0,
};

pub fn Player(comptime game_id: build_info.Game) type {
    @setEvalBranchQuota(5000);
    const Point = Converted(sdk.math.Vec3, sdk.math.Vec3, game.pointToUnrealSpace, game.pointFromUnrealSpace);
    const FloorZ = Converted(f32, f32, game.scaleToUnrealSpace, game.scaleFromUnrealSpace);
    const Rotation = Converted(u16, f32, game.u16ToRadians, game.u16FromRadians);
    const HeatGauge = Converted(u32, f32, game.decryptHeatGauge, game.encryptHeatGauge);
    const HealthValue = Converted(Health, Health, game.decryptHealth, game.encryptHealth);
    const T7MaxHealth = Converted(u32, u32, game.bitShiftRight(u32, 16), game.bitShiftLeft(u32, 16));
    return switch (game_id) {
        .t7 => sdk.memory.StructWithOffsets(null, &.{
            field(0x0004, "id", PlayerId, &.player_1),
            field(0x00D8, "character_id", u32, &0),
            field(0x00EE, "movement_rotation", Rotation, &.fromRaw(0)),
            field(0x0160, "root_position", Point, &.fromRaw(.zero)),
            field(0x01B0, "floor_z", FloorZ, &.fromRaw(0)),
            field(0x01BE, "body_rotation", Rotation, &.fromRaw(0)),
            field(0x01D4, "animation_frame", u32, &0),
            field(0x0218, "animation", Pointer(Animation(.t7)), &.fromPointer(null)),
            field(0x0264, "state_flags", StateFlags, &.{}),
            field(0x0328, "attack_type", EncryptedAttackType, &.not_attack),
            field(0x0350, "animation_id", u32, &0),
            field(0x0390, "can_move", Bool, &.false),
            field(0x039C, "animation_total_frames", u32, &0),
            field(0x03D8, "hit_outcome", HitOutcome, &.none),
            field(0x0414, "realignment_used", Rotation, &.fromRaw(0)),
            field(0x0428, "simple_state", SimpleState, &.standing),
            field(0x0450, "correct_throw_escape_input", ThrowEscapeInput, &.none),
            field(0x0470, "realignment_mode", RealignmentMode, &.face_movement),
            field(0x049C, "throw_escape_flags", ThrowEscapeFlags, &.{}),
            field(0x06C0, "power_crushing", Bool, &.false),
            field(0x0754, "hit_flags", HitFlags(.t7), &.{}),
            field(0x0788, "hit_line_count", u8, &0),
            field(0x078A, "cancel_flags", CancelFlags, &.{}),
            field(0x08B4, "in_special_style", Bool, &.false),
            field(0x08D8, "fixed_turn_remaining_frames", f32, &0),
            field(0x08E4, "starting_side_movement_frames_left", u32, &0),
            field(0x08E8, "starting_side_movement_cooldown", u32, &0),
            field(0x0A70, "frames_since_round_start", u32, &0),
            field(0x0AE0, "floor_number", u32, &0),
            field(0x0BE4, "fixed_turn_speed", Rotation, &.fromRaw(0)),
            field(0x0C00, "in_rage", Bool, &.false),
            field(0x0DD8, "attack_input", AttackInput(.t7), &.{}),
            field(0x0DDC, "directional_input", DirectionalInput, &.{}),
            field(0x0DE4, "input_side", InputSide, &.left),
            field(0x0E0C, "input", Input(.t7), &.{}),
            field(0x0E50, "hit_lines", HitLines(.t7), &@splat(.fromRaw(.{}))),
            field(0x0F10, "hurt_cylinders", HurtCylinders(.t7), &.{}),
            field(0x10D0, "player_colliders", PlayerColliders, &.{}),
            field(0x1310, "wall_collider_centers", WallColliderCenters, &.{}),
            field(0x1400, "line_projectiles", Pointer(LineProjectiles(.t7)), &.fromPointer(null)),
            field(0x14D8, "team", u32, &0),
            field(0x14E8, "health", HealthValue, &.fromRaw(.{})),
            field(0x14F8, "max_health", T7MaxHealth, &.fromRaw(0)),
            field(0x28F0, "object_projectiles", ObjectProjectiles(.t7), &@splat(.{})),
        }),
        .t8 => sdk.memory.StructWithOffsets(null, &.{
            field(0x0004, "id", PlayerId, &.player_1),
            field(0x0168, "character_id", u32, &0),
            field(0x017E, "movement_rotation", Rotation, &.fromRaw(0)),
            field(0x0230, "root_position", Point, &.fromRaw(.zero)),
            field(0x0354, "floor_z", FloorZ, &.fromRaw(0)),
            field(0x0376, "body_rotation", Rotation, &.fromRaw(0)),
            field(0x0390, "animation_frame", u32, &0),
            field(0x03D8, "animation", Pointer(Animation(.t8)), &.fromPointer(null)),
            field(0x0434, "state_flags", StateFlags, &.{}),
            field(0x0510, "attack_type", EncryptedAttackType, &.not_attack),
            field(0x0550, "animation_id", u32, &0),
            field(0x05D4, "can_move", Bool, &.false),
            field(0x05E4, "animation_total_frames", u32, &0),
            field(0x0634, "hit_outcome", HitOutcome, &.none),
            field(0x0670, "realignment_used", Rotation, &.fromRaw(0)),
            field(0x0688, "simple_state", SimpleState, &.standing),
            field(0x06B0, "correct_throw_escape_input", ThrowEscapeInput, &.none),
            field(0x06D4, "realignment_mode", RealignmentMode, &.face_movement),
            field(0x0710, "throw_escape_flags", ThrowEscapeFlags, &.{}),
            field(0x091E, "running", Bool, &.false),
            field(0x0C41, "power_crushing", Bool, &.false),
            field(0x0FDC, "hit_flags", HitFlags(.t8), &.{}),
            field(0x1011, "in_rage", Bool, &.false),
            field(0x1018, "hit_line_count", u8, &0),
            field(0x101A, "cancel_flags", CancelFlags, &.{}),
            field(0x1544, "in_special_style", Bool, &.false),
            field(0x1598, "fixed_turn_remaining_frames", f32, &0),
            field(0x159C, "starting_side_movement_frames_left", u32, &0),
            field(0x15A0, "starting_side_movement_cooldown", u32, &0),
            field(0x1824, "frames_since_round_start", u32, &0),
            field(0x1A30, "floor_number", u32, &0),
            field(0x1C1C, "fixed_turn_speed", Rotation, &.fromRaw(0)),
            field(0x2510, "heat_gauge", HeatGauge, &.fromRaw(0)),
            field(0x2520, "used_heat", Bool, &.false),
            field(0x2541, "in_heat", Bool, &.false),
            field(0x258C, "stage_set_number", u32, &0),
            field(0x2930, "attack_input", AttackInput(.t8), &.{}),
            field(0x2934, "directional_input", DirectionalInput, &.{}),
            field(0x293C, "input_side", InputSide, &.left),
            field(0x2964, "input", Input(.t8), &.{}),
            field(0x29D0, "hit_lines", HitLines(.t8), &@splat(.fromRaw(.{}))),
            field(0x2DD0, "hurt_cylinders", HurtCylinders(.t8), &.{}),
            field(0x3290, "player_colliders", PlayerColliders, &.{}),
            field(0x3750, "wall_collider_centers", WallColliderCenters, &.{}),
            field(0x3870, "line_projectiles", Pointer(LineProjectiles(.t8)), &.fromPointer(null)),
            field(0x3AC4, "team", u8, &0),
            field(0x3AD0, "health", HealthValue, &.fromRaw(.{})),
            field(0x3AE0, "health_recover_limit", HealthValue, &.fromRaw(.{})),
            field(0x3AF0, "max_health", HealthValue, &.fromRaw(.{})),
            field(0x4F30, "object_projectiles", ObjectProjectiles(.t8), &@splat(.{})),
        }),
    };
}

pub const PlayerName = [32]u8;

pub fn PlayerInfo(comptime game_id: build_info.Game) type {
    return switch (game_id) {
        .t7 => sdk.memory.StructWithOffsets(null, &.{
            field(0x068, "player_id", PlayerId, &.player_1),
            field(0x11C, "name", PlayerName, &@splat(0)),
        }),
        .t8 => sdk.memory.StructWithOffsets(null, &.{
            field(0x005, "player_id", PlayerId, &.player_1),
            field(0x0B0, "name", PlayerName, &@splat(0)),
        }),
    };
}

// MovesetExtractor: TK__Move
pub fn Animation(comptime game_id: build_info.Game) type {
    return switch (game_id) {
        .t7 => sdk.memory.StructWithOffsets(null, &.{
            field(0x68, "length", u32, &0), // MovesetExtractor: anim_len
            field(0x6C, "airborne_start", u32, &0), // MovesetExtractor: airborne_start
            field(0x70, "airborne_end", u32, &0), // MovesetExtractor: airborne_end
            field(0xA0, "active_start", u32, &0), // MovesetExtractor: startup
            field(0xA4, "active_end", u32, &0), // MovesetExtractor: recovery
        }),
        .t8 => sdk.memory.StructWithOffsets(null, &.{
            field(0x120, "length", u32, &0), // MovesetExtractor: anim_len
            field(0x124, "airborne_start", u32, &0), // MovesetExtractor: airborne_start
            field(0x128, "airborne_end", u32, &0), // MovesetExtractor: airborne_end
            field(0x158, "active_start", u32, &0), // MovesetExtractor: startup
            field(0x15C, "active_end", u32, &0), // MovesetExtractor: recovery
        }),
    };
}

pub const GlobalKey = enum(u32) {
    match = 0x472D4C0B,
    ruleset = 0xEDFEC9B0,
    replay = 0xEC52DADE,
    camera_root = 0x6672E1F3,
    _,
};

pub const MatchPhase = enum(u32) {
    intro_1 = 0,
    intro_2 = 1,
    round_start = 3,
    mid_round = 4,
    round_end = 5,
    win_loose_outro = 8,
    draw_outro = 9,
    stage_transformation = 10,
    @"continue" = 17,
    practice_mode = 21,
    move_showcase = 22,
    rematch_menu_1 = 37,
    rematch_menu_2 = 38,
    _,
};

pub fn Match(comptime game_id: build_info.Game) type {
    return switch (game_id) {
        .t7 => sdk.memory.StructWithOffsets(null, &.{
            field(0x48, "frames_left_in_round", u32, &0),
            field(0x54, "phase", MatchPhase, &.intro_1),
            field(0x60, "players", [2]MatchPlayer(.t7), &.{ .{}, .{} }),
        }),
        .t8 => sdk.memory.StructWithOffsets(null, &.{
            field(0x1C, "frames_left_in_round", u32, &0),
            field(0x28, "phase", MatchPhase, &.intro_1),
            field(0x40, "players", [2]MatchPlayer(.t8), &.{ .{}, .{} }),
        }),
    };
}

pub fn MatchPlayer(comptime game_id: build_info.Game) type {
    return switch (game_id) {
        .t7 => sdk.memory.StructWithOffsets(0x0F0, &.{
            field(0x00, "rounds_won", u32, &0),
            field(0x6C, "combo_hits", u32, &0),
            field(0x7C, "combo_damage", u32, &0),
        }),
        .t8 => sdk.memory.StructWithOffsets(0x180, &.{
            field(0x00, "rounds_won", u32, &0),
            field(0x90, "combo_hits", u32, &0),
            field(0xA0, "combo_damage", u32, &0),
        }),
    };
}

pub fn Ruleset(comptime game_id: build_info.Game) type {
    return switch (game_id) {
        .t7 => sdk.memory.StructWithOffsets(null, &.{
            field(0x60, "rounds_needed_to_win", u32, &0),
            field(0x80, "stage_id", u32, &0),
        }),
        .t8 => sdk.memory.StructWithOffsets(null, &.{
            field(0x60, "rounds_needed_to_win", u32, &0),
            field(0x84, "stage_id", u32, &0),
        }),
    };
}

pub const ReplayMode = enum(u8) {
    playback = 0,
    loading = 1,
    _,
};

pub fn CameraManager(comptime game_id: build_info.Game) type {
    const Mode = Pointer(CameraMode);
    return switch (game_id) {
        .t7 => sdk.memory.StructWithOffsets(null, &.{
            field(0x134, "active_mode_index", u32, &0),
            field(0x150, "modes", [18]Mode, &@splat(.fromPointer(null))),
        }),
        .t8 => sdk.memory.StructWithOffsets(null, &.{
            field(0x144, "active_mode_index", u32, &0),
            field(0x160, "modes", [22]Mode, &@splat(.fromPointer(null))),
        }),
    };
}

pub const CameraMode = sdk.memory.StructWithOffsets(null, &.{
    field(0x20, "view", CameraView, &.{}),
});

pub const CameraView = block: {
    const Point = Converted(sdk.math.Vec3, sdk.math.Vec3, game.pointToUnrealSpace, game.pointFromUnrealSpace);
    const Fov = Converted(f32, f32, game.degreesToRadians(f32), game.radiansToDegrees(f32));
    const Roll = Converted(f32, f32, game.negate(f32), game.negate(f32));
    break :block sdk.memory.StructWithOffsets(null, &.{
        field(0x00, "position", Point, &.fromRaw(.zero)),
        field(0x10, "look_at", Point, &.fromRaw(.zero)),
        field(0x30, "horizontal_fov", Fov, &.fromRaw(0)),
        field(0x34, "roll", Roll, &.fromRaw(0)),
    });
};

// T8 only
pub const CinematicController = sdk.memory.StructWithOffsets(null, &.{
    field(0x80, "selected_cinematic_id", u32, &0),
    field(0x90, "is_blending_back", Bool, &.false),
});

// T8 only
pub const TickOwner = sdk.memory.StructWithOffsets(null, &.{
    field(0x59, "has_ticked_this_frame", Bool, &.false),
});

pub fn DepthBuffer(comptime game_id: build_info.Game) type {
    return switch (game_id) {
        .t7 => w32.ID3D11Texture2D,
        .t8 => w32.ID3D12Resource,
    };
}

// UE: FMinimalViewInfo
pub fn ViewInfo(comptime game_id: build_info.Game) type {
    const Float = switch (game_id) {
        .t7 => f32,
        .t8 => f64,
    };
    const Fov = sdk.memory.ConvertedValue(
        f32,
        f32,
        game.degreesToRadians(f32),
        game.radiansToDegrees(f32),
    );
    const Vec = sdk.memory.ConvertedValue(
        sdk.math.Vector(3, Float),
        sdk.math.Vec3,
        game.convertEachVectorElement(3, game.floatCast(Float, f32)),
        game.convertEachVectorElement(3, game.floatCast(f32, Float)),
    );
    const Rot = sdk.memory.ConvertedValue(
        sdk.math.Vector(3, Float),
        sdk.math.Vec3,
        game.convertEachVectorElement(3, game.composeConversions(.{
            game.degreesToRadians(Float),
            game.floatCast(Float, f32),
        })),
        game.convertEachVectorElement(3, game.composeConversions(.{
            game.floatCast(f32, Float),
            game.radiansToDegrees(Float),
        })),
    );
    return switch (game_id) {
        .t7 => sdk.memory.StructWithOffsets(null, &.{
            field(0x00, "position", Vec, &.fromRaw(.zero)), // UE: Location
            field(0x0C, "rotation", Rot, &.fromRaw(.zero)), // UE: Rotation
            field(0x18, "horizontal_fov", Fov, &.fromRaw(0)), // UE: FOV
        }),
        .t8 => sdk.memory.StructWithOffsets(null, &.{
            field(0x00, "position", Vec, &.fromRaw(.zero)), // UE: Location
            field(0x18, "rotation", Rot, &.fromRaw(.zero)), // UE: Rotation
            field(0x30, "horizontal_fov", Fov, &.fromRaw(0)), // UE: FOV
            field(0x34, "desired_horizontal_fov", Fov, &.fromRaw(0)), // UE: DesiredFOV
        }),
    };
}

// UE: AActor
pub fn Actor(comptime game_id: build_info.Game) type {
    const HiddenPolaris = sdk.memory.Bitfield(u8, &.{
        .{ .name = "value", .backing_value = 1 },
    });
    const CollisionEnabled = sdk.memory.Bitfield(u8, &.{
        .{ .name = "value", .backing_value = 1 },
    });
    const RootComponent = sdk.memory.Pointer(SceneComponent(game_id));
    return switch (game_id) {
        .t7 => sdk.memory.StructWithOffsets(null, &.{
            field(0x010, "class", ?*const UnrealClass, &null), // UE: UObject::Class
            field(0x07E, "collision_enabled", CollisionEnabled, &.{}), // UE : bActorEnableCollision
            field(0x160, "root_component", RootComponent, &.fromPointer(null)), // UE: RootComponent
        }),
        .t8 => sdk.memory.StructWithOffsets(null, &.{
            field(0x010, "class", ?*const UnrealClass, &null), // UE: UObject::Class
            field(0x059, "hidden_polaris", HiddenPolaris, &.{}), // UE/T8: bHidden_Polaris
            field(0x05D, "collision_enabled", CollisionEnabled, &.{}), // UE: bActorEnableCollision
            field(0x1A0, "root_component", RootComponent, &.fromPointer(null)), // UE: RootComponent
        }),
    };
}

// UE: USceneComponent
pub fn SceneComponent(comptime game_id: build_info.Game) type {
    const Float = switch (game_id) {
        .t7 => f32,
        .t8 => f64,
    };
    const Vec = sdk.memory.ConvertedValue(
        sdk.math.Vector(3, Float),
        sdk.math.Vec3,
        game.convertEachVectorElement(3, game.floatCast(Float, f32)),
        game.convertEachVectorElement(3, game.floatCast(f32, Float)),
    );
    const Rot = sdk.memory.ConvertedValue(
        sdk.math.Vector(3, Float),
        sdk.math.Vec3,
        game.convertEachVectorElement(3, game.composeConversions(.{
            game.degreesToRadians(Float),
            game.floatCast(Float, f32),
        })),
        game.convertEachVectorElement(3, game.composeConversions(.{
            game.floatCast(f32, Float),
            game.radiansToDegrees(Float),
        })),
    );
    return switch (game_id) {
        .t7 => sdk.memory.StructWithOffsets(null, &.{
            field(0x180, "relative_position", Vec, &.fromRaw(.zero)), // UE: RelativeLocation
            field(0x18C, "relative_rotation", Rot, &.fromRaw(.zero)), // UE: RelativeRotation
            field(0x1C0, "relative_scale", Vec, &.fromRaw(.zero)), // UE: RelativeScale3D
        }),
        .t8 => sdk.memory.StructWithOffsets(null, &.{
            field(0x128, "relative_position", Vec, &.fromRaw(.zero)), // UE: RelativeLocation
            field(0x140, "relative_rotation", Rot, &.fromRaw(.zero)), // UE: RelativeRotation
            field(0x158, "relative_scale", Vec, &.fromRaw(.zero)), // UE: RelativeScale3D
        }),
    };
}

// T7: TekkenWallActor, T8: PolarisStageWallActor
pub fn Wall(comptime game_id: build_info.Game) type {
    return switch (game_id) {
        .t7 => sdk.memory.StructWithOffsets(null, &.{
            field(0x000, "actor", Actor(.t7), &.{}), // parent
            field(0x390, "floor_number", u32, &0), // T7: FloorNo
            field(0x398, "wall_attribute", WallAttribute, &.{}), // T7: WallAttribute
        }),
        .t8 => sdk.memory.StructWithOffsets(null, &.{
            field(0x000, "actor", Actor(.t8), &.{}), // parent
            field(0x2B0, "state", StageGimmickState, &.init), // T8: State
            field(0x2B4, "set_number", u32, &0), // T8: SetNo
            field(0x2B8, "floor_number", u32, &0), // T8: FloorNo
            field(0x2CC, "is_hard", Bool, &.false), //T8: IsDurable
            field(0x2D0, "destruction_level", u32, &0), //T8: DestructLevel
            field(0x5A0, "wall_attribute", WallAttribute, &.{}), // T8: WallAttribute
        }),
    };
}

// T7: ATekkenFloorActor, T8: APolarisStageFloorActor
pub fn Floor(comptime game_id: build_info.Game) type {
    return switch (game_id) {
        .t7 => sdk.memory.StructWithOffsets(null, &.{
            field(0x000, "actor", Actor(.t7), &.{}), // parent
            field(0x390, "floor_number", u32, &0), // T7: FloorNo
            field(0x398, "is_breakable", Bool, &.false), // T7: bFloorBreakable
        }),
        .t8 => sdk.memory.StructWithOffsets(null, &.{
            field(0x000, "actor", Actor(.t8), &.{}), // parent
            field(0x2B0, "state", StageGimmickState, &.init), // T8: State
            field(0x2B4, "set_number", u32, &0), // T8: SetNo
            field(0x2B8, "floor_number", u32, &0), // T8: FloorNo
            field(0x2CC, "is_hard", Bool, &.false), //T8: IsDurable
            field(0x2D0, "destruction_level", u32, &0), //T8: DestructLevel
            field(0x5A0, "is_breakable", Bool, &.false), // T8: IsFloorBreakable
            field(0x5A3, "is_floor_blast", Bool, &.false), // T8: IsFloorBlast
        }),
    };
}

pub const WallAttribute = sdk.memory.Bitfield(u32, &.{
    .{ .name = "wall_break", .backing_value = 1 },
    .{ .name = "balcony_break", .backing_value = 4 },
    .{ .name = "hard", .backing_value = 32768 },
    .{ .name = "wall_blast", .backing_value = 65536 },
    .{ .name = "wall_bound", .backing_value = 131072 },
});

// T8: EStageGimmickState
pub const StageGimmickState = enum(u8) {
    init = 0,
    main = 1,
    damage = 2,
    @"break" = 3,
    vanish_wait = 4,
    vanish_start = 5,
    vanish = 6,
    revival = 7,
    end = 8,
    _,
};

// T7: ATekkenPlayerStart, T8: PolarisBattlePlayerStart
pub fn PlayerStart(comptime game_id: build_info.Game) type {
    return switch (game_id) {
        .t7 => sdk.memory.StructWithOffsets(null, &.{
            field(0x000, "actor", Actor(.t7), &.{}), // parent
            field(0x3B0, "floor_number", u32, &0), // T7: FloorNo
            field(0x3B8, "type", PlayerStartType(.t7), &.drama_start), // T7: PosType
        }),
        .t8 => sdk.memory.StructWithOffsets(null, &.{
            field(0x000, "actor", Actor(.t8), &.{}), // parent
            field(0x2CC, "stage_broken_history", u32, &0), // T8: StageBrokenHistory
            field(0x2D0, "type", PlayerStartType(.t8), &.drama_start), // T8: StagePositionTypeId
            field(0x2D4, "floor_number", u32, &0), // T8: FloorId
        }),
    };
}

// T7: ETekkenPlayerStart, T8: EStagePositionTypeId
pub fn PlayerStartType(comptime game_id: build_info.Game) type {
    return switch (game_id) {
        .t7 => enum(u8) {
            drama_start = 0,
            game_start = 1,
            drama_win = 2,
            drama_continue = 3,
            drama_special = 4,
            _,

            const Self = @This();

            pub fn isGameStart(self: Self) bool {
                return self == .game_start;
            }
        },
        .t8 => enum(u8) {
            drama_start = 0,
            game_start = 1,
            drama_win = 2,
            drama_continue = 3,
            drama_special = 4,
            game_start_2 = 5,
            game_start_3 = 6,
            game_start_4 = 7,
            game_start_5 = 8,
            game_start_6 = 9,
            game_start_7 = 10,
            game_start_8 = 11,
            game_start_9 = 12,
            drama_fate_1P = 13,
            drama_fate_2P = 14,
            drama_fate_set_0 = 15,
            drama_fate_set_1 = 16,
            drama_fate_set_2 = 17,
            drama_fate_set_3 = 18,
            drama_fate_set_4 = 19,
            _,

            const Self = @This();

            pub fn isGameStart(self: Self) bool {
                return switch (self) {
                    .drama_start => false,
                    .game_start => true,
                    .drama_win => false,
                    .drama_continue => false,
                    .drama_special => false,
                    .game_start_2 => true,
                    .game_start_3 => true,
                    .game_start_4 => true,
                    .game_start_5 => true,
                    .game_start_6 => true,
                    .game_start_7 => true,
                    .game_start_8 => true,
                    .game_start_9 => true,
                    .drama_fate_1P => false,
                    .drama_fate_2P => false,
                    .drama_fate_set_0 => false,
                    .drama_fate_set_1 => false,
                    .drama_fate_set_2 => false,
                    .drama_fate_set_3 => false,
                    .drama_fate_set_4 => false,
                    _ => false,
                };
            }
        },
    };
}

// UE: TArray
pub fn UnrealArrayList(comptime Element: type) type {
    return extern struct {
        data: ?[*]Element, // UE: AllocatorInstance
        len: i32, // UE: ArrayNum
        capacity: i32, // UE: ArrayMax

        const Self = @This();
        pub const empty = Self{
            .data = null,
            .len = 0,
            .capacity = 0,
        };

        pub fn free(self: *Self, unrealFree: *const UnrealFreeFunction) void {
            if (self.data) |data| {
                unrealFree(@ptrCast(data));
                self.data = null;
            }
            self.len = 0;
            self.capacity = 0;
        }

        pub fn asSlice(self: anytype) sdk.misc.SelfBasedSlice(@TypeOf(self), Self, Element) {
            const data = self.data orelse return &.{};
            if (self.len < 0) {
                return &.{};
            }
            const len: usize = @intCast(self.len);
            return data[0..len];
        }
    };
}

// UE: EObjectFlags
pub const UnrealObjectFlags = packed struct(u32) {
    public: bool = false,
    standalone: bool = false,
    mark_as_native: bool = false,
    transactional: bool = false,
    class_default_object: bool = false,
    archetype_object: bool = false,
    transient: bool = false,
    mark_as_root_set: bool = false,
    tag_garbage_temp: bool = false,
    need_initialization: bool = false,
    need_load: bool = false,
    keep_for_cooker: bool = false,
    need_post_load: bool = false,
    need_post_load_subobjects: bool = false,
    newer_version_exists: bool = false,
    begin_destroyed: bool = false,
    finish_destroyed: bool = false,
    being_regenerated: bool = false,
    default_sub_object: bool = false,
    was_loaded: bool = false,
    text_export_transient: bool = false,
    load_completed: bool = false,
    inheritable_component_template: bool = false,
    duplicate_transient: bool = false,
    strong_ref_on_frame: bool = false,
    non_pie_duplicate_transient: bool = false,
    dynamic: bool = false,
    will_be_loaded: bool = false,
    has_external_package: bool = false,
    pending_kill: bool = false,
    garbage: bool = false,
    allocated_in_shared_page: bool = false,

    const Self = @This();

    pub const default_exclude = Self{
        .class_default_object = true,
        .archetype_object = true,
        .need_initialization = true,
        .need_load = true,
        .newer_version_exists = true,
        .begin_destroyed = true,
        .finish_destroyed = true,
        .pending_kill = true,
        .garbage = true,
    };
};

// UE: EInternalObjectFlags
pub const UnrealInternalObjectFlags = sdk.memory.Bitfield(u32, &.{
    .{ .name = "loader_import", .backing_value = 0x100000 },
    .{ .name = "garbage", .backing_value = 0x200000 },
    .{ .name = "reachable_in_cluster", .backing_value = 0x800000 },
    .{ .name = "cluster_root", .backing_value = 0x1000000 },
    .{ .name = "native", .backing_value = 0x2000000 },
    .{ .name = "async", .backing_value = 0x4000000 },
    .{ .name = "async_loading", .backing_value = 0x8000000 },
    .{ .name = "unreachable", .backing_value = 0x10000000 },
    .{ .name = "pending_kill", .backing_value = 0x20000000 },
    .{ .name = "root_set", .backing_value = 0x40000000 },
    .{ .name = "pending_construction", .backing_value = 0x80000000 },
});

// UE: UClass
pub const UnrealClass = opaque {};

// UE: UObject
pub const UnrealObject = opaque {};

// UE: TMap
pub const GlobalsMap = opaque {};

// MSVC: std::string
pub const CppString = extern struct {
    data: extern union {
        buffer: [buffer_capacity + 1]u8,
        pointer: [*]const u8,
    },
    len: usize,
    capacity: usize,

    const Self = @This();
    const buffer_capacity = 15;
    pub const empty = Self{
        .data = .{ .buffer = @splat(0) },
        .len = 0,
        .capacity = buffer_capacity,
    };

    pub fn asSlice(self: *const Self) ?[]const u8 {
        if (self.capacity <= buffer_capacity) {
            if (self.len > buffer_capacity) {
                return null;
            }
            return self.data.buffer[0..self.len];
        }
        if (!sdk.os.isMemoryReadable(@intFromPtr(self.data.pointer), self.len)) {
            return null;
        }
        return self.data.pointer[0..self.len];
    }
};

// T8
pub const DataTableRegistry = opaque {};

// T8
pub const DataTableKey = enum(u32) {
    character_list = 0x02,
    stage_list = 0x0E,
    _,
};

// T8
pub const DataTable = sdk.memory.StructWithOffsets(null, &.{
    field(0x20, "entries_begin", usize, &0),
    field(0x28, "entries_end", usize, &0),
});

// T7: Binary/list/*.bin
pub const BinaryList = sdk.memory.StructWithOffsets(0x10, &.{
    field(0x08, "len", u16, &0),
});

// T8
pub const TextTables = opaque {};

// T7
pub const TextManager = opaque {};

// T7: Binary/list/character_list.bin, T8: character_list.bin
pub fn CharacterListEntry(comptime game_id: build_info.Game) type {
    return switch (game_id) {
        .t7 => sdk.memory.StructWithOffsets(0x50, &.{
            field(0x00, "id", u8, &0),
            field(0x2A, "category", CharacterCategory, &.not_playable),
            field(0x30, "name_text_key", ?[*:0]const u8, &null),
        }),
        .t8 => sdk.memory.StructWithOffsets(0x140, &.{
            field(0x00, "id", u32, &0),
            field(0x54, "is_selectable", Bool, &.false),
            field(0x60, "full_name_text_id", CppString, &.empty),
            field(0xA0, "name_text_id", CppString, &.empty),
        }),
    };
}

// T7
pub const CharacterCategory = enum(u8) {
    not_playable = 0,
    playable_with_story_role = 2,
    playable = 3,
    _,
};

// T7: Binary/list/stage_list_console.bin, T8: stage_list.bin
pub fn StageListEntry(comptime game_id: build_info.Game) type {
    return switch (game_id) {
        .t7 => sdk.memory.StructWithOffsets(0x50, &.{
            field(0x00, "id", u8, &0),
            field(0x18, "flags", StageListFlags, &.{}),
            field(0x28, "name_text_key", ?[*:0]const u8, &null),
        }),
        .t8 => sdk.memory.StructWithOffsets(0x108, &.{
            field(0x00, "id", u32, &0),
            field(0x5C, "is_selectable", Bool, &.false),
            field(0xA8, "name_text_id", CppString, &.empty),
        }),
    };
}

// T7
pub const StageListFlags = packed struct(u8) {
    _padding: u7 = 0,
    is_selectable: bool = false,
};

pub const SnapshotRing = extern struct {
    virtual_table: *const SnapshotRingVirtualTable align(16),

    comptime {
        std.debug.assert(@alignOf(@This()) == 16);
    }
};

pub const SnapshotRingVirtualTable = extern struct {
    destruct: *const DestructSnapshotRingFunction,
};

pub const Snapshot = opaque {};

// T7
pub const CharacterVisual = opaque {};

pub const OwnedObjects = sdk.memory.CppVector(OwnedObject);

pub const OwnedObject = extern struct {
    deleter: usize,
    object: usize,
};

// T7: CGameSequence
pub const GameSequence = sdk.memory.StructWithOffsets(null, &.{
    field(0x80, "request", GameSequenceRequest, &@fromBackingInt(0)),
});

// T7
pub const GameSequenceRequest = enum(u32) {
    main_menu = 1,
    _,
};

// T7
pub const GameMode = sdk.memory.StructWithOffsets(null, &.{
    field(0x10, "owned_objects", OwnedObjects, &.empty),
});

// T7
pub const MainMenu = sdk.memory.StructWithOffsets(null, &.{
    field(0x4B4, "cursor_column", u32, &0),
    field(0x4B8, "cursor_row", u32, &0),
    field(0x4EC, "selection", MainMenuSelection(.t7), &@fromBackingInt(0)),
    field(0x4F0, "is_decided", Bool, &.false),
});

pub fn MainMenuSelection(comptime game_id: build_info.Game) type {
    return switch (game_id) {
        .t7 => enum(u32) {
            practice = 6,
            _,
        },
        .t8 => enum(u32) {
            practice = 7,
            _,
        },
    };
}

// T7
pub const CharacterSelect = sdk.memory.StructWithOffsets(null, &.{
    field(0x10, "owned_objects", OwnedObjects, &.empty),
    field(0x80, "character_screen", Pointer(CharacterScreen), &.fromPointer(null)),
    field(0x88, "stage_screen", Pointer(StageScreen), &.fromPointer(null)),
});

// T7
pub const SideSelect = sdk.memory.StructWithOffsets(null, &.{
    field(0x28, "side", SelectionSide(.t7), &.player_1),
    field(0x2C, "is_decided", Bool, &.false),
});

// T7
pub const CharacterScreen = sdk.memory.StructWithOffsets(null, &.{
    field(0x48, "is_loaded", Bool, &.false),
    field(0x74, "is_decided", Bool, &.false),
    field(0x4B0, "sides", [2]CharacterScreenSide, &.{ .{}, .{} }),
});

// T7
pub const CharacterScreenSide = sdk.memory.StructWithOffsets(0x440, &.{
    field(0x00, "cursor_column", u32, &0),
    field(0x04, "cursor_row", u32, &0),
    field(0x58, "character_id", u32, &0),
});

// T7
pub const StageScreen = sdk.memory.StructWithOffsets(null, &.{
    field(0x188, "stage_id", u32, &0),
    field(0x218, "is_decided", Bool, &.false),
    field(0x21D, "is_random", Bool, &.false),
});

// T7
pub const CharacterGrid = sdk.memory.StructWithOffsets(null, &.{
    field(0x40, "rows", sdk.memory.CppVector(sdk.memory.CppVector(u32)), &.empty),
});

// T7
pub const PracticeManager = sdk.memory.StructWithOffsets(null, &.{
    field(0x28, "pause_menu", Pointer(PauseMenu(.t7)), &.fromPointer(null)),
    field(0xA7, "is_in_match", Bool, &.false),
});

// T7: CBattleManagerConsole
pub const BattleManager = sdk.memory.StructWithOffsets(null, &.{
    field(0x94, "is_battle_ready", Bool, &.false),
    field(0xB8, "quick_select", Pointer(QuickSelect(.t7)), &.fromPointer(null)),
});

// T7
pub const ControllerDisconnectHandler = sdk.memory.StructWithOffsets(null, &.{
    field(0x0D, "is_pause_requested", Bool, &.false),
});

// T7
pub const InputManager = sdk.memory.StructWithOffsets(null, &.{
    field(0x29C, "menu_extra_held_buttons", MenuButtons, &.{}),
});

// T7
pub const MenuButtons = sdk.memory.Bitfield(u32, &.{
    .{ .name = "start", .backing_value = 0x10 },
    .{ .name = "decide", .backing_value = 0x1000 },
    .{ .name = "cancel", .backing_value = 0x2000 },
});

pub fn PauseMenu(comptime game_id: build_info.Game) type {
    return switch (game_id) {
        .t7 => sdk.memory.StructWithOffsets(null, &.{
            field(0x48, "page", u32, &0),
            field(0x4C, "item", u32, &0),
            field(0x71, "is_open", Bool, &.false),
        }),
        .t8 => sdk.memory.StructWithOffsets(null, &.{
            field(0x10, "owned_objects", OwnedObjects, &.empty),
            field(0x124, "page_to_click", i32, &-1),
            field(0x128, "page_to_hover", i32, &-1),
        }),
    };
}

// T8
pub const PauseMenuPage = sdk.memory.StructWithOffsets(0x18, &.{
    field(0x10, "action", PauseMenuAction, &.end),
});

// T8
pub const PauseMenuAction = enum(i16) {
    end = 0, // Ends the list of pages.
    quick_select = 0x49,
    _,
};

// T8
pub const PauseMenuPages = [21]PauseMenuPage;

// T8
pub const PracticeTask = sdk.memory.StructWithOffsets(null, &.{
    field(0xA8, "pause_menu", Pointer(PauseMenu(.t8)), &.fromPointer(null)),
    field(0x123, "is_in_match", Bool, &.false),
    field(0x128, "is_pause_requested", Bool, &.false),
});

pub fn SelectionSide(comptime game_id: build_info.Game) type {
    const Int = switch (game_id) {
        .t7 => u32,
        .t8 => u8,
    };
    return enum(Int) {
        player_1 = 0,
        player_2 = 1,
        _,
    };
}

pub fn QuickSelect(comptime game_id: build_info.Game) type {
    return switch (game_id) {
        .t7 => sdk.memory.StructWithOffsets(null, &.{
            field(0x5B8, "is_ready", Bool, &.false),
            field(0x8DE, "is_player_decided", Bool, &.false),
            field(0xC56, "is_opponent_decided", Bool, &.false),
        }),
        .t8 => sdk.memory.StructWithOffsets(null, &.{
            field(0x2C, "is_done", Bool, &.false),
            field(0x150, "sides", [2]QuickSelectSide, &.{ .{}, .{} }),
            field(0x2D8, "character_roster", sdk.memory.CppVector(i32), &.empty),
        }),
    };
}

// T8
pub const QuickSelectSide = sdk.memory.StructWithOffsets(0xC0, &.{
    field(0x38, "player_id", SelectionSide(.t8), &.player_1),
    field(0x39, "previous_player_id", SelectionSide(.t8), &.player_1),
    field(0x40, "roster_index", i32, &0),
    field(0x54, "costume", i32, &0),
    field(0x58, "preset", i32, &-1),
    field(0x68, "is_active", Bool, &.false),
    field(0x6D, "is_decided", Bool, &.false),
    field(0x74, "character_id", u32, &0),
    field(0x78, "previous_character_id", u32, &0),
    field(0x7C, "stage_id", u32, &0),
});

// T8
pub const SessionManager = sdk.memory.StructWithOffsets(null, &.{
    field(0xFC, "return_request", SessionReturnRequest, &@fromBackingInt(0)),
});

// T8
pub const SessionReturnRequest = enum(u32) {
    main_menu = 2,
    _,
};

// T8
pub const MainMenuController = sdk.memory.StructWithOffsets(null, &.{
    field(0x30, "selection", MainMenuSelection(.t8), &@fromBackingInt(0)),
    field(0x34, "sub_selection", u32, &0),
    field(0x38, "is_done", Bool, &.false),
    field(0x39, "is_decided", Bool, &.false),
});

pub fn GameType(comptime game_id: build_info.Game) type {
    return switch (game_id) {
        .t7 => enum(i32) {
            offline = -1,
            _,
        },
        .t8 => enum(u32) {
            offline = 0,
            _,
        },
    };
}

// T8
pub const ModeManager = sdk.memory.StructWithOffsets(null, &.{
    field(0x50, "modes", Modes, &.empty),
});

// T8
pub const Modes = sdk.memory.CppList(ModeEntry);

// T8
pub const ModeEntry = extern struct {
    mode_id: ModeId,
    context: Pointer(ModeContext),
};

// T8
pub const ModeId = enum(u32) {
    practice = 0x13D315F5,
    _,
};

// T8
pub const ModeContext = sdk.memory.StructWithOffsets(null, &.{
    field(0x08, "battle_settings", Pointer(BattleSettings), &.fromPointer(null)),
});

// T8
pub const BattleSettings = sdk.memory.StructWithOffsets(null, &.{
    field(0x10, "players", [2]BattleSettingsPlayer, &.{ .{}, .{} }),
});

// T8
pub const BattleSettingsPlayer = sdk.memory.StructWithOffsets(0x84, &.{
    field(0x00, "character_id", u32, &0),
});

// T8
pub const PreferredSelection = extern struct {
    is_enabled: Bool,
    use_values: Bool,
    player_character: u8,
    player_costume: u8,
    player_preset: u8,
    opponent_character: u8,
    opponent_costume: u8,
    opponent_preset: u8,
    stage: u8,
    player_side: SelectionSide(.t8),
    is_side_random: Bool,
};

pub fn PlayerSelection(comptime game_id: build_info.Game) type {
    return switch (game_id) {
        .t7 => sdk.memory.StructWithOffsets(null, &.{
            field(0x08, "is_human", Bool, &.false),
            field(0x10, "character_id", u32, &0),
            field(0x14, "previous_character_id", u32, &0),
            field(0x18, "stage_id", u32, &0),
            field(0x68, "player_id", SelectionSide(.t7), &.player_1),
            field(0xC0A4, "customization_character_id", u32, &0),
            field(0xC0A8, "outfit", u32, &0),
        }),
        .t8 => sdk.memory.StructWithOffsets(null, &.{
            field(0x08, "is_human", Bool, &.false),
            field(0x10, "character_id", u32, &0),
            field(0x14, "stage_id", u32, &0),
            field(0x18, "player_id", SelectionSide(.t8), &.player_1),
            field(0x19, "is_side_random", Bool, &.false),
        }),
    };
}

pub fn PlayerSelections(comptime game_id: build_info.Game) type {
    return sdk.memory.CppVector(Pointer(PlayerSelection(game_id)));
}

// UE: FEngineLoop
pub const EngineLoop = opaque {};

// UE: FEngineLoop::Tick
pub const EngineTickFunction = fn (engine_loop: *EngineLoop) callconv(.c) void;

pub fn GameplayTickFunction(comptime game_id: build_info.Game) type {
    return switch (game_id) {
        .t7 => fn (use_fixed_step: Bool, delta_time: f32) callconv(.c) void,
        .t8 => fn (
            owner: Pointer(TickOwner),
            use_fixed_step: Bool,
            delta_time: f32,
            is_last_tick_in_frame: Bool,
        ) callconv(.c) void,
    };
}

pub fn ProcessInputFunction(comptime game_id: build_info.Game) type {
    return switch (game_id) {
        .t7 => fn (
            player: Pointer(Player(.t7)),
            player_side: PlayerSide,
            down_input: Input(.t7),
            pressed_input: Input(.t7),
        ) callconv(.c) void,
        .t8 => fn (
            player: Pointer(Player(.t8)),
            player_side: PlayerSide,
            down_input: Input(.t8),
            pressed_input: Input(.t8),
            param_5: Pointer(sdk.math.Vec2),
            param_6: Pointer(sdk.math.Vec2),
            param_7: u8,
        ) callconv(.c) void,
    };
}

pub const ProcessCancelRequirementFunction = fn (
    param_1: *const CancelRequirement,
    param_2: i64,
    param_3: i64,
) callconv(.c) u64;

// UE: FMemory::Free
pub const UnrealFreeFunction = fn (original: *anyopaque) callconv(.c) void;

// UE: FindObject<UClass>
pub const FindUnrealClassFunction = fn (
    outer: ?*const UnrealObject,
    name: [*:0]const u16,
    exact_class: bool,
) callconv(.c) ?*const UnrealClass;

// UE: GetObjectsOfClass
pub const FindUnrealObjectsOfClassFunction = fn (
    class_to_look_for: *const UnrealClass,
    results: *UnrealArrayList(*UnrealObject),
    b_include_derived_classes: bool,
    exclude_flags: UnrealObjectFlags,
    exclusion_internal_flags: UnrealInternalObjectFlags,
) callconv(.c) void;

// UE: ULocalPlayer::GetViewPoint
pub fn GetViewPointFunction(comptime game_id: build_info.Game) type {
    return switch (game_id) {
        .t7 => fn (this: *const anyopaque, out_view_info: *ViewInfo(.t7), stereo_pass: u32) callconv(.c) void,
        .t8 => fn (this: *const anyopaque, out_view_info: *ViewInfo(.t8)) callconv(.c) void,
    };
}

pub fn TearDownBattleFunction(comptime game_id: build_info.Game) type {
    return switch (game_id) {
        .t7 => fn () callconv(.c) void,
        .t8 => fn (param_1: u64) callconv(.c) void,
    };
}

// UE5: FD3D12DescriptorCache::SetRenderTargets
pub const SetRenderTargetsFunction = fn (this: usize, param_1: usize, param_2: u32, param_3: usize) callconv(.c) void;

// Whether a DLC character can be used. T7: The index is the DLC ID (500 and up). T8: The index is the character ID minus 32.
pub const IsCharacterAllowedFunction = fn (manager: *anyopaque, index: i32) callconv(.c) bool;

// T8
pub const GetGlobalsMapFunction = fn () callconv(.c) *GlobalsMap;

// T8
pub const GetWallColliderRadiusFunction = fn (player: Pointer(Player(.t8)), index: i32) callconv(.c) f32;

// UE: TMap::Find
pub const FindGlobalAddressFunction = fn (map: *const GlobalsMap, key: *const GlobalKey) callconv(.c) usize;

// T8
pub const FindDataTableFunction = fn (
    registry: *const DataTableRegistry,
    key: DataTableKey,
) callconv(.c) ?*const DataTable;

// T8: Gryphon text lookup
pub const FindTextFunction = fn (tables: *const TextTables, key: *const u64) callconv(.c) ?[*:0]const u8;

// T7
pub const GetTextFunction = fn (manager: *const TextManager, key: [*:0]const u8) callconv(.c) [*:0]const u8;

// T8: IsReplayMode
pub const IsReplayFunction = fn (is_replay: *bool, is_pre_calculated: *bool) callconv(.c) void;

pub const ConstructSnapshotRingFunction = fn (ring: *SnapshotRing) callconv(.c) *SnapshotRing;

// Frees the ring itself when bit 0 of flags is set.
pub const DestructSnapshotRingFunction = fn (ring: *SnapshotRing, flags: u32) callconv(.c) void;

pub const ConstructSnapshotFunction = fn (snapshot: *align(16) Snapshot) callconv(.c) *align(16) Snapshot;

pub const AllocateSnapshotBuffersFunction = fn (ring: *SnapshotRing, snapshot: *align(16) Snapshot) callconv(.c) void;

pub fn SaveSnapshotFunction(comptime game_id: build_info.Game) type {
    return switch (game_id) {
        .t7 => fn (ring: *SnapshotRing, snapshot: *align(16) Snapshot) callconv(.c) void,
        .t8 => fn (ring: *SnapshotRing, snapshot: *align(16) Snapshot, param_3: u64) callconv(.c) void,
    };
}

pub const LoadSnapshotFunction = fn (ring: *SnapshotRing, snapshot: *align(16) const Snapshot) callconv(.c) void;

// Does not free the snapshot itself.
pub const DestructSnapshotFunction = fn (snapshot: *align(16) Snapshot) callconv(.c) void;

// T7
pub const GetCharacterVisualFunction = fn (player_index: u32) callconv(.c) ?*CharacterVisual;

// T7
pub const UpdateCharacterVisualFunction = fn (visual: *CharacterVisual) callconv(.c) void;
