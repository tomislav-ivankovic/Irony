const std = @import("std");
const build_info = @import("build_info");
const sdk = @import("../../sdk/root.zig");
const game = @import("root.zig");
const cc = std.zig.c_translation.helpers.cast;

const to_unreal_scale = 0.1;
const from_unreal_scale = 1.0 / to_unreal_scale;

pub fn floatCast(comptime From: type, comptime To: type) *const fn (value: From) To {
    return struct {
        fn floatCast(value: From) To {
            if (From == To) {
                return value;
            }
            return @floatCast(value);
        }
    }.floatCast;
}

pub fn intToFloat(comptime From: type, comptime To: type) *const fn (value: From) To {
    return struct {
        fn intToFloat(value: From) To {
            return @floatFromInt(value);
        }
    }.intToFloat;
}

pub fn floatToInt(comptime From: type, comptime To: type) *const fn (value: From) To {
    return struct {
        fn floatToInt(value: From) To {
            return @round(value);
        }
    }.floatToInt;
}

pub fn bitShiftLeft(comptime Type: type, comptime left_shift_bits: comptime_int) *const fn (value: Type) Type {
    return struct {
        fn bitShift(value: Type) Type {
            return value << left_shift_bits;
        }
    }.bitShift;
}

pub fn bitShiftRight(comptime Type: type, comptime left_shift_bits: comptime_int) *const fn (value: Type) Type {
    return struct {
        fn bitShift(value: Type) Type {
            return value >> left_shift_bits;
        }
    }.bitShift;
}

pub fn degreesToRadians(comptime Type: type) *const fn (value: Type) Type {
    return struct {
        fn floatCast(value: Type) Type {
            return std.math.degreesToRadians(value);
        }
    }.floatCast;
}

pub fn radiansToDegrees(comptime Type: type) *const fn (value: Type) Type {
    return struct {
        fn floatCast(value: Type) Type {
            return std.math.radiansToDegrees(value);
        }
    }.floatCast;
}

pub fn negate(comptime Type: type) *const fn (value: Type) Type {
    return struct {
        fn negate(value: Type) Type {
            return -value;
        }
    }.negate;
}

pub fn scaleToUnrealSpace(value: f32) f32 {
    return value * to_unreal_scale;
}

pub fn scaleFromUnrealSpace(value: f32) f32 {
    return value * from_unreal_scale;
}

pub fn pointToUnrealSpace(value: sdk.math.Vec3) sdk.math.Vec3 {
    return sdk.math.Vec3.fromArray(.{
        value.z() * to_unreal_scale,
        -value.x() * to_unreal_scale,
        value.y() * to_unreal_scale,
    });
}

pub fn pointFromUnrealSpace(value: sdk.math.Vec3) sdk.math.Vec3 {
    return sdk.math.Vec3.fromArray(.{
        -value.y() * from_unreal_scale,
        value.z() * from_unreal_scale,
        value.x() * from_unreal_scale,
    });
}

pub fn matrixToUnrealSpace(value: sdk.math.Mat4) sdk.math.Mat4 {
    const conversion_matrix = comptime sdk.math.Mat4.fromArray(.{
        pointToUnrealSpace(sdk.math.Vec3.plus_x).extend(0).array,
        pointToUnrealSpace(sdk.math.Vec3.plus_y).extend(0).array,
        pointToUnrealSpace(sdk.math.Vec3.plus_z).extend(0).array,
        .{ 0, 0, 0, 1 },
    });
    return value.multiply(conversion_matrix);
}

pub fn matrixFromUnrealSpace(value: sdk.math.Mat4) sdk.math.Mat4 {
    const conversion_matrix = comptime sdk.math.Mat4.fromArray(.{
        pointFromUnrealSpace(sdk.math.Vec3.plus_x).extend(0).array,
        pointFromUnrealSpace(sdk.math.Vec3.plus_y).extend(0).array,
        pointFromUnrealSpace(sdk.math.Vec3.plus_z).extend(0).array,
        .{ 0, 0, 0, 1 },
    });
    return value.multiply(conversion_matrix);
}

pub fn u16ToRadians(value: u16) f32 {
    const u16_max: comptime_float = comptime @floatFromInt(std.math.maxInt(u16));
    const two_pi = comptime 2.0 * std.math.pi;
    const conversion_factor = comptime -1.0 * two_pi / (u16_max + 1.0);
    const float_value: f32 = @floatFromInt(value);
    var converted = float_value * conversion_factor;
    if (converted < -std.math.pi) {
        converted += two_pi;
    }
    return converted;
}

pub fn u16FromRadians(value: f32) u16 {
    const u16_max: comptime_float = comptime @floatFromInt(std.math.maxInt(u16));
    const two_pi = comptime 2.0 * std.math.pi;
    const conversion_factor = comptime -1.0 * (u16_max + 1.0) / two_pi;
    var normalized = value;
    while (normalized < -two_pi) {
        normalized += two_pi;
    }
    while (normalized > 0) {
        normalized -= two_pi;
    }
    return @trunc(normalized * conversion_factor);
}

pub fn hitLineToUnrealSpace(
    comptime game_id: build_info.Game,
) *const fn (value: game.HitLine(game_id)) game.HitLine(game_id) {
    return struct {
        fn hitLineToUnrealSpace(value: game.HitLine(game_id)) game.HitLine(game_id) {
            var converted = value;
            converted.point_1.position = pointToUnrealSpace(value.point_1.position);
            converted.point_2.position = pointToUnrealSpace(value.point_2.position);
            converted.sweep_start.position = pointToUnrealSpace(value.sweep_start.position);
            switch (game_id) {
                .t7 => {},
                .t8 => {
                    converted.half_thickness = scaleToUnrealSpace(value.half_thickness);
                    converted.vertical_height = scaleToUnrealSpace(value.vertical_height);
                },
            }
            return converted;
        }
    }.hitLineToUnrealSpace;
}

pub fn hitLineFromUnrealSpace(
    comptime game_id: build_info.Game,
) *const fn (value: game.HitLine(game_id)) game.HitLine(game_id) {
    return struct {
        fn hitLineFromUnrealSpace(value: game.HitLine(game_id)) game.HitLine(game_id) {
            var converted = value;
            converted.point_1.position = pointFromUnrealSpace(value.point_1.position);
            converted.point_2.position = pointFromUnrealSpace(value.point_2.position);
            converted.sweep_start.position = pointFromUnrealSpace(value.sweep_start.position);
            switch (game_id) {
                .t7 => {},
                .t8 => {
                    converted.half_thickness = scaleFromUnrealSpace(value.half_thickness);
                    converted.vertical_height = scaleFromUnrealSpace(value.vertical_height);
                },
            }
            return converted;
        }
    }.hitLineFromUnrealSpace;
}

pub fn hurtCylinderToUnrealSpace(
    comptime game_id: build_info.Game,
) *const fn (value: game.HurtCylinder(game_id)) game.HurtCylinder(game_id) {
    return struct {
        fn hurtCylinderToUnrealSpace(value: game.HurtCylinder(game_id)) game.HurtCylinder(game_id) {
            var converted = value;
            converted.center = pointToUnrealSpace(value.center);
            converted.half_height = scaleToUnrealSpace(value.half_height);
            converted.squared_radius = scaleToUnrealSpace(scaleToUnrealSpace(value.squared_radius));
            converted.radius = scaleToUnrealSpace(value.radius);
            return converted;
        }
    }.hurtCylinderToUnrealSpace;
}

pub fn hurtCylinderFromUnrealSpace(
    comptime game_id: build_info.Game,
) *const fn (value: game.HurtCylinder(game_id)) game.HurtCylinder(game_id) {
    return struct {
        fn hurtCylinderFromUnrealSpace(value: game.HurtCylinder(game_id)) game.HurtCylinder(game_id) {
            var converted = value;
            converted.center = pointFromUnrealSpace(value.center);
            converted.half_height = scaleFromUnrealSpace(value.half_height);
            converted.squared_radius = scaleFromUnrealSpace(scaleFromUnrealSpace(value.squared_radius));
            converted.radius = scaleFromUnrealSpace(value.radius);
            return converted;
        }
    }.hurtCylinderFromUnrealSpace;
}

pub fn playerColliderToUnrealSpace(value: game.PlayerCollider) game.PlayerCollider {
    var converted = value;
    converted.center = pointToUnrealSpace(value.center);
    converted.radius = scaleToUnrealSpace(value.radius);
    return converted;
}

pub fn playerColliderFromUnrealSpace(value: game.PlayerCollider) game.PlayerCollider {
    var converted = value;
    converted.center = pointFromUnrealSpace(value.center);
    converted.radius = scaleFromUnrealSpace(value.radius);
    return converted;
}

pub fn wallColliderCenterToUnrealSpace(value: game.WallColliderCenter) game.WallColliderCenter {
    var converted = value;
    converted.center = pointToUnrealSpace(value.center);
    return converted;
}

pub fn wallColliderCenterFromUnrealSpace(value: game.WallColliderCenter) game.WallColliderCenter {
    var converted = value;
    converted.center = pointFromUnrealSpace(value.center);
    return converted;
}

const max_int_heat_gauge = 23039456;

pub fn decryptHeatGauge(value: u32) f32 {
    const int_value = std.math.rotl(u32, value, @as(usize, 8));
    const float_value: f32 = @floatFromInt(int_value);
    return float_value / max_int_heat_gauge;
}

pub fn encryptHeatGauge(value: f32) u32 {
    const float_value = value * max_int_heat_gauge;
    const int_value: u32 = @trunc(float_value);
    return std.math.rotr(u32, int_value, @as(usize, 8));
}

pub fn decryptHealth(value: game.Health) game.Health {
    var converted = value;
    converted.value = cc(u32, decryptHealthInner(cc(i32, converted.value), cc(i64, converted.encryption_key)));
    converted.value = converted.value >> 16;
    return converted;
}

pub fn encryptHealth(value: game.Health) game.Health {
    var converted = value;
    converted.value = converted.value << 16;
    converted.value = cc(u32, encryptHealthInner(cc(i32, converted.value), cc(i64, converted.encryption_key)));
    return converted;
}

fn decryptHealthInner(encrypted_value: i32, encryption_key: i64) i64 {
    var v2: i64 = undefined; // rbx
    var v3: i32 = undefined; // edi
    var v4: i32 = undefined; // edi
    var v5: i64 = undefined; // rcx

    v2 = encryption_key;
    v3 = encrypted_value;
    if (cc(u32, decryptHealthInnerInner(encrypted_value, encryption_key)) != cc(u32, encrypted_value)) {
        return 0;
    }
    v4 = v3 ^ 0x1D;
    if (v4 & 0x1F != 0) {
        v5 = cc(i64, (v4 & 0x1F));
        while (true) {
            v2 = (if (v2 < 0) cc(i64, 1) else cc(i64, 0)) +% (v2 *% 2);
            v5 -%= 1;
            if (v5 == 0) {
                break;
            }
        }
    }
    return cc(i64, cc(u32, @divFloor(cc(i32, 16 *% (cc(i64, v4) ^ v2 & 0xFFFFFFE0)), 16)));
}

fn decryptHealthInnerInner(a1: i32, a2: i64) i64 {
    var v2: i32 = undefined; // er8
    var v3: i64 = undefined; // r11
    var v4: i32 = undefined; // er10
    var i: u32 = undefined; // er9
    var v6: i64 = undefined; // rax
    var v7: i64 = undefined; // rdx
    var v8: i32 = undefined; // er8

    v2 = 0;
    v3 = a2;
    v4 = a1 & 0xFFFFFFF;
    i = 0;
    while (i < 0x1C) {
        v6 = v3;
        v7 = cc(i64, i +% 4);
        v7 = v7 & 0xFF;
        v7 = cc(i64, cc(u8, v7));
        while (true) {
            v6 = (if (v6 < 0) cc(i64, 1) else cc(i64, 0)) +% (v6 *% 2);
            v7 -= 1;
            if (v7 == 0) {
                break;
            }
        }
        v2 = cc(i32, cc(i64, v2) ^ (cc(i64, v4) ^ v6));
        v4 >>= 4;

        i +%= 4;
    }
    v8 = v2 & 0xF;
    if (v8 == 0) {
        v8 = 1;
    }

    return cc(i64, (a1 & 0xFFFFFFF) + (v8 << 28));
}

fn encryptHealthInner(decrypted_value: i32, encryption_key: i64) i64 {
    var v2: i64 = undefined; // rbx
    var v3: i64 = undefined; // r10
    var v4: i64 = undefined; // r8
    var v5: i32 = undefined; // er8
    var v6: i32 = undefined; // er10
    var v7: i32 = undefined; // er11
    var i: u32 = undefined; // er9
    var v9: i64 = undefined; // rax
    var v10: i64 = undefined; // rdx
    var v11: i32 = undefined; // er8

    v2 = encryption_key;
    v3 = encryption_key;
    if (decrypted_value & 0x1F != 0) {
        v4 = cc(i64, decrypted_value & 0x1F);
        while (true) {
            v3 = (if (v3 < 0) cc(i64, 1) else cc(i64, 0)) +% (v3 *% 2);
            v4 -%= 1;
            if (v4 == 0) {
                break;
            }
        }
    }
    v5 = 0;
    v6 = cc(i32, (cc(i64, decrypted_value) ^ v3 & 0xFFFFFFE0 ^ 0x1D) & 0xFFFFFFF);
    v7 = v6;

    i = 0;
    while (i < 0x1C) {
        v9 = v2;
        v10 = cc(i64, cc(u8, i +% 4));
        while (true) {
            v9 = (if (v9 < 0) cc(i64, 1) else cc(i64, 0)) +% (v9 *% 2);
            v10 -%= 1;
            if (v10 == 0) {
                break;
            }
        }
        v5 = cc(i32, (cc(i64, v5) ^ (cc(i64, v7) ^ v9)));
        v7 >>= 4;

        i += 4;
    }
    v11 = v5 & 0xF;
    if (v11 == 0) {
        v11 = 1;
    }

    return cc(i64, v6 +% (v11 << 28));
}

pub fn composeConversions(comptime steps: anytype) *const ComposedFunction(@TypeOf(steps)) {
    const Steps = @TypeOf(steps);
    const types = Composition(Steps);
    const fields_len = switch (@typeInfo(Steps)) {
        .@"struct" => |*info| info.field_names.len,
        else => @compileError("Expected steps to be a tuple struct but got: " ++ @typeName(Steps)),
    };
    return struct {
        fn composeConversions(value: types[0]) types[fields_len] {
            var current_value_pointer: *const anyopaque = &value;
            inline for (0..fields_len) |index| {
                const casted: *const types[index] = @ptrCast(@alignCast(current_value_pointer));
                const intermediate_value = steps[index](casted.*);
                current_value_pointer = &intermediate_value;
            }
            const casted: *const types[fields_len] = @ptrCast(@alignCast(current_value_pointer));
            return casted.*;
        }
    }.composeConversions;
}

fn ComposedFunction(comptime Steps: type) type {
    const types = Composition(Steps);
    return fn (value: types[0]) types[types.len - 1];
}

fn Composition(comptime Steps: type) [@typeInfo(Steps).@"struct".field_types.len + 1]type {
    const tuple_info = switch (@typeInfo(Steps)) {
        .@"struct" => |*info| info,
        else => @compileError("Expected steps to be a tuple struct but got: " ++ @typeName(Steps)),
    };
    if (!tuple_info.is_tuple) {
        @compileError("Expected steps to be a tuple struct but got: " ++ @typeName(Steps));
    }
    if (tuple_info.field_types.len == 0) {
        @compileError("Expected steps to contain at least one element but found empty tuple.");
    }
    var types: [tuple_info.field_types.len + 1]type = undefined;
    for (tuple_info.field_types, 0..) |Field, index| {
        const function_info: *const std.lang.Type.Fn = switch (@typeInfo(Field)) {
            .@"fn" => |*info| info,
            .pointer => |*pointer_info| switch (@typeInfo(pointer_info.child)) {
                .@"fn" => |*info| info,
                else => @compileError(std.fmt.comptimePrint(
                    "Expecting steps at index {} to be a pointer to a function with 1 parameter but got: {s}",
                    .{ index, @typeName(Field) },
                )),
            },
            else => @compileError(std.fmt.comptimePrint(
                "Expecting steps at index {} to be a pointer to a function with 1 parameter but got: {s}",
                .{ index, @typeName(Field) },
            )),
        };
        if (function_info.param_types.len != 1) {
            @compileError(std.fmt.comptimePrint(
                "Expecting steps at index {} to be a pointer to a function with 1 parameter but got: {s}",
                .{ index, @typeName(Field) },
            ));
        }
        const Parameter = function_info.param_types[0] orelse void;
        if (index == 0) {
            types[0] = Parameter;
        } else {
            const LastReturn = types[index];
            if (Parameter != LastReturn) {
                @compileError(std.fmt.comptimePrint(
                    "Step at index {} takes a parameter of type \"{s}\" while previous step returns a value of type: {s}",
                    .{ index, @typeName(Parameter), @typeName(LastReturn) },
                ));
            }
        }
        types[index + 1] = function_info.return_type orelse void;
    }
    return types;
}

pub fn convertEachVectorElement(
    comptime size: usize,
    convertElement: anytype,
) block: {
    const Parameter = ParameterOf(@TypeOf(convertElement));
    const Return = ReturnValueOf(@TypeOf(convertElement));
    break :block fn (value: sdk.math.Vector(size, Parameter)) sdk.math.Vector(size, Return);
} {
    const Parameter = ParameterOf(@TypeOf(convertElement));
    const Return = ReturnValueOf(@TypeOf(convertElement));
    return struct {
        fn convertVectorElements(value: sdk.math.Vector(size, Parameter)) sdk.math.Vector(size, Return) {
            var array: [size]Return = undefined;
            for (value.array, 0..) |element, index| {
                array[index] = convertElement(element);
            }
            return .fromArray(array);
        }
    }.convertVectorElements;
}

fn ParameterOf(comptime Function: type) type {
    const info: *const std.lang.Type.Fn = switch (@typeInfo(Function)) {
        .@"fn" => |*info| info,
        .pointer => |*pointer_info| switch (@typeInfo(pointer_info.child)) {
            .@"fn" => |*info| info,
            else => @compileError(
                "Expecting a function type or a function pointer type but got: " ++ @typeName(Function),
            ),
        },
        else => @compileError(
            "Expecting a function type or a function pointer type but got: " ++ @typeName(Function),
        ),
    };
    if (info.param_types.len != 1) {
        @compileError("Expecting a function with exactly one parameter but got: " ++ @typeName(Function));
    }
    return info.param_types[0] orelse void;
}

fn ReturnValueOf(comptime Function: type) type {
    const info: *const std.lang.Type.Fn = switch (@typeInfo(Function)) {
        .@"fn" => |*info| info,
        .pointer => |*pointer_info| switch (@typeInfo(pointer_info.child)) {
            .@"fn" => |*info| info,
            else => @compileError(
                "Expecting a function type or a function pointer type but got: " ++ @typeName(Function),
            ),
        },
        else => @compileError(
            "Expecting a function type or a function pointer type but got: " ++ @typeName(Function),
        ),
    };
    return info.return_type orelse void;
}

const testing = std.testing;

test "floatCast should return the same value as a different float type" {
    try testing.expectEqual(@as(f64, 123), floatCast(f32, f64)(@as(f32, 123)));
    try testing.expectEqual(@as(f32, 456), floatCast(f64, f32)(@as(f64, 456)));
    try testing.expectEqual(@as(f32, 789), floatCast(f32, f32)(@as(f64, 789)));
}

test "intToFloat should return the same value as a float" {
    try testing.expectEqual(@as(f32, 123), intToFloat(i32, f32)(123));
    try testing.expectEqual(@as(f64, -456), intToFloat(i64, f64)(-456));
}

test "floatToInt should return the value rounded to the nearest integer" {
    try testing.expectEqual(@as(i32, 123), floatToInt(f32, i32)(123.4));
    try testing.expectEqual(@as(i32, 124), floatToInt(f32, i32)(123.6));
    try testing.expectEqual(@as(i64, -457), floatToInt(f64, i64)(-456.6));
}

test "bitShiftLeft and bitShiftRight should cancel out" {
    try testing.expectEqual(0xFF, bitShiftRight(i32, 16)(bitShiftLeft(i32, 16)(0xFF)));
    try testing.expectEqual(0xFF0000, bitShiftLeft(i32, 16)(bitShiftRight(i32, 16)(0xFF0000)));
}

test "degreesToRadians and radiansToDegrees should cancel out" {
    try testing.expectApproxEqAbs(123, degreesToRadians(f32)(radiansToDegrees(f32)(123)), 0.000001);
    try testing.expectApproxEqAbs(456, radiansToDegrees(f64)(degreesToRadians(f64)(456)), 0.000001);
}

test "negate should return the value with the opposite sign" {
    try testing.expectEqual(-0.5, negate(f32)(0.5));
    try testing.expectEqual(123, negate(f64)(-123));
}

test "scaleToUnrealSpace and scaleFromUnrealSpace should cancel out" {
    const value: f32 = 123;
    try testing.expectEqual(value, scaleToUnrealSpace(scaleFromUnrealSpace(value)));
    try testing.expectEqual(value, scaleFromUnrealSpace(scaleToUnrealSpace(value)));
}

test "pointToUnrealSpace and pointFromUnrealSpace should cancel out" {
    const value = sdk.math.Vec3.fromArray(.{ 1, 2, 3 });
    try testing.expectEqual(value, pointToUnrealSpace(pointFromUnrealSpace(value)));
    try testing.expectEqual(value, pointFromUnrealSpace(pointToUnrealSpace(value)));
}

test "matrixToUnrealSpace and matrixFromUnrealSpace should cancel out" {
    const value = sdk.math.Mat4.fromArray(.{
        .{ 1, 2, 3, 4 },
        .{ 5, 6, 7, 8 },
        .{ 8, 10, 11, 12 },
        .{ 13, 14, 15, 16 },
    });
    const result_1 = matrixToUnrealSpace(matrixFromUnrealSpace(value));
    const result_2 = matrixFromUnrealSpace(matrixToUnrealSpace(value));
    for (0..4) |i| {
        for (0..4) |j| {
            try testing.expectApproxEqAbs(value.array[i][j], result_1.array[i][j], 0.0001);
            try testing.expectApproxEqAbs(value.array[i][j], result_2.array[i][j], 0.0001);
        }
    }
}

test "u16ToRadians and u16FromRadians should cancel out" {
    try testing.expectApproxEqAbs(-0.5 * std.math.pi, u16ToRadians(u16FromRadians(-0.5 * std.math.pi)), 0.000001);
    try testing.expectEqual(0xAAAA, u16FromRadians(u16ToRadians(0xAAAA)));
}

test "hitLineToUnrealSpace and hitLineFromUnrealSpace should cancel out in T7" {
    const value = game.HitLine(.t7){
        .point_1 = .{ .position = .fromArray(.{ 1, 2, 3 }), ._padding = undefined },
        .point_2 = .{ .position = .fromArray(.{ 4, 5, 6 }), ._padding = undefined },
        .sweep_start = .{ .position = .fromArray(.{ 7, 8, 9 }), ._padding = undefined },
    };
    try testing.expectEqual(value, hitLineToUnrealSpace(.t7)(hitLineFromUnrealSpace(.t7)(value)));
    try testing.expectEqual(value, hitLineFromUnrealSpace(.t7)(hitLineToUnrealSpace(.t7)(value)));
}

test "hitLineToUnrealSpace and hitLineFromUnrealSpace should cancel out in T8" {
    const value = game.HitLine(.t8){
        .point_1 = .{ .position = .fromArray(.{ 1, 2, 3 }), ._padding = undefined },
        .point_2 = .{ .position = .fromArray(.{ 4, 5, 6 }), ._padding = undefined },
        .sweep_start = .{ .position = .fromArray(.{ 7, 8, 9 }), ._padding = undefined },
        .half_thickness = 10,
        .vertical_height = 11,
        .ignore = .true,
        ._padding = undefined,
    };
    try testing.expectEqual(value, hitLineToUnrealSpace(.t8)(hitLineFromUnrealSpace(.t8)(value)));
    try testing.expectEqual(value, hitLineFromUnrealSpace(.t8)(hitLineToUnrealSpace(.t8)(value)));
}

test "hurtCylinderToUnrealSpace and hurtCylinderFromUnrealSpace should cancel out in T7" {
    const value = game.HurtCylinder(.t7){
        .center = .fromArray(.{ 1, 2, 3 }),
        .multiplier = 4,
        .half_height = 5,
        .squared_radius = 6,
        .radius = 7,
        ._padding = undefined,
    };
    try testing.expectEqual(value, hurtCylinderToUnrealSpace(.t7)(hurtCylinderFromUnrealSpace(.t7)(value)));
    try testing.expectEqual(value, hurtCylinderFromUnrealSpace(.t7)(hurtCylinderToUnrealSpace(.t7)(value)));
}

test "hurtCylinderToUnrealSpace and hurtCylinderFromUnrealSpace should cancel out in T8" {
    const value = game.HurtCylinder(.t8){
        .center = .fromArray(.{ 1, 2, 3 }),
        .multiplier = 4,
        .half_height = 5,
        .squared_radius = 6,
        .radius = 7,
        ._padding = undefined,
    };
    try testing.expectEqual(value, hurtCylinderToUnrealSpace(.t8)(hurtCylinderFromUnrealSpace(.t8)(value)));
    try testing.expectEqual(value, hurtCylinderFromUnrealSpace(.t8)(hurtCylinderToUnrealSpace(.t8)(value)));
}

test "playerColliderToUnrealSpace and playerColliderFromUnrealSpace should cancel out" {
    const value = game.PlayerCollider{
        .center = .fromArray(.{ 1, 2, 3 }),
        .multiplier = 4,
        .radius = 5,
        ._padding = undefined,
    };
    try testing.expectEqual(value, playerColliderToUnrealSpace(playerColliderFromUnrealSpace(value)));
    try testing.expectEqual(value, playerColliderFromUnrealSpace(playerColliderToUnrealSpace(value)));
}

test "wallColliderCenterToUnrealSpace and wallColliderCenterFromUnrealSpace should cancel out" {
    const value = game.WallColliderCenter{
        .center = .fromArray(.{ 1, 2, 3 }),
        ._padding = undefined,
    };
    try testing.expectEqual(value, wallColliderCenterToUnrealSpace(wallColliderCenterFromUnrealSpace(value)));
    try testing.expectEqual(value, wallColliderCenterFromUnrealSpace(wallColliderCenterToUnrealSpace(value)));
}

test "decryptHeatGauge and encryptHeatGauge should cancel out" {
    try testing.expectEqual(0.12345, decryptHeatGauge(encryptHeatGauge(0.12345)));
    try testing.expectEqual(12345, encryptHeatGauge(decryptHeatGauge(12345)));
}

test "encryptHealth and decryptHealth should return correct value" {
    const clear_text = game.Health{
        .value = 175,
        .encryption_key = 0xBD20A1539B61342F,
    };
    const encrypted = game.Health{
        .value = @bitCast(@as(u32, 0xABCE343D)),
        .encryption_key = 0xBD20A1539B61342F,
    };
    try testing.expectEqual(encrypted, encryptHealth(clear_text));
    try testing.expectEqual(clear_text, decryptHealth(encrypted));
}

test "composeConversions should create a conversion function that is the composition of provided conversion functions" {
    const Step1 = struct {
        var times_called: usize = 0;
        var last_argument: i32 = 0;
        fn call(value: i32) u64 {
            times_called += 1;
            last_argument = value;
            return @intCast(value * 2);
        }
    };
    const Step2 = struct {
        var times_called: usize = 0;
        var last_argument: u64 = 0;
        fn call(value: u64) f32 {
            times_called += 1;
            last_argument = value;
            return @floatFromInt(@divFloor(value, 4));
        }
    };
    const Step3 = struct {
        var times_called: usize = 0;
        var last_argument: f32 = 0;
        fn call(value: f32) f64 {
            times_called += 1;
            last_argument = value;
            return @floatCast(value * 8);
        }
    };

    const composition = composeConversions(.{ Step1.call, Step2.call, Step3.call });
    const result = composition(10);

    try testing.expectEqual(1, Step1.times_called);
    try testing.expectEqual(1, Step2.times_called);
    try testing.expectEqual(1, Step3.times_called);
    try testing.expectEqual(10, Step1.last_argument);
    try testing.expectEqual(20, Step2.last_argument);
    try testing.expectEqual(5, Step3.last_argument);
    try testing.expectEqual(40, result);
}

test "convertEachVectorElement create a conversion function that applies the provided conversion for each vector element" {
    const ConvertElement = struct {
        var times_called: usize = 0;
        var last_argument: f32 = 0;
        fn call(value: f32) f64 {
            times_called += 1;
            last_argument = value;
            return @floatCast(value * 2);
        }
    };

    const convertVector = convertEachVectorElement(3, ConvertElement.call);
    const result = convertVector(.fromArray(.{ 2, 4, 6 }));

    try testing.expectEqual(3, ConvertElement.times_called);
    try testing.expectEqual(6, ConvertElement.last_argument);
    try testing.expectEqual(sdk.math.Vector(3, f64).fromArray(.{ 4, 8, 12 }), result);
}
