const std = @import("std");
const sdk = @import("../../sdk/root.zig");
const core = @import("../core/root.zig");
const model = @import("../model/root.zig");
const mcp = @import("root.zig");

pub const get_camera_state = sdk.mcp.Tool(mcp.Context).from(sdk.mcp.NoArguments, CameraState, .{
    .metadata = .{
        .name = "get_camera_state",
        .title = "Get Camera State",
        .description =
        \\Returns whether controlling the camera is allowed, the camera mode and the free look camera.
        \\Mode live shows the game's camera, recording shows the camera of the shown frame
        \\and free_look shows the free look camera, which place_free_look_camera moves.
        \\Outside of the free_look mode, the free look camera follows the camera of the current frame,
        \\which is the recorded camera when a recording is shown (see get_recording_state).
        \\Positions are in the same world coordinates as the frames, with z up. Pitch, yaw and roll are in radians.
        \\Controlling the camera is allowed in practice, replays and offline matches.
        ,
        .annotations = .query,
    },
    .function = mcp.onMainThread(getCameraState),
});

pub const set_camera_mode = sdk.mcp.Tool(mcp.Context).from(SetCameraModeArguments, CameraState, .{
    .metadata = .{
        .name = "set_camera_mode",
        .title = "Set Camera Mode",
        .description =
        \\Sets the camera mode: live, recording or free_look. Switching to free_look starts at the current camera.
        \\Fails when controlling the camera is not allowed. Returns the camera state after the change.
        ,
        .annotations = .idempotent_change,
    },
    .function = mcp.onMainThread(setCameraMode),
});

pub const place_free_look_camera = sdk.mcp.Tool(mcp.Context).from(PlaceArguments, CameraState, .{
    .metadata = .{
        .name = "place_free_look_camera",
        .title = "Place Free Look Camera",
        .description =
        \\Moves the free look camera to the position and switches to the free_look mode, for example to show
        \\the user something from a different angle. The camera looks at the point look_at when it is given,
        \\otherwise in the direction of pitch and yaw, which keep their current values when omitted.
        \\Positions are in the same world coordinates as the frames, with z up, for example near /players/0/root_position.
        \\Pitch, yaw and roll are in radians: yaw 0 looks along x, positive pitch looks up.
        \\Fails when controlling the camera is not allowed. Returns the camera state after the change.
        ,
        .annotations = .idempotent_change,
    },
    .function = mcp.onMainThread(placeFreeLookCamera),
});

const SetCameraModeArguments = struct {
    mode: core.CameraDirector.Mode,
};

const PlaceArguments = struct {
    position: sdk.math.Vec3,
    look_at: ?sdk.math.Vec3 = null,
    pitch: ?f32 = null,
    yaw: ?f32 = null,
    roll: ?f32 = null,
};

const CameraState = struct {
    is_allowed: bool,
    mode: core.CameraDirector.Mode,
    free_look_camera: ?model.Camera,

    const Self = @This();

    fn fromCameraDirector(camera_director: *const core.CameraDirector) Self {
        return .{
            .is_allowed = camera_director.is_allowed,
            .mode = camera_director.mode,
            .free_look_camera = camera_director.free_look_camera,
        };
    }
};

fn getCameraState(context: *mcp.GameContext, _: *const sdk.mcp.NoArguments) anyerror!CameraState {
    return .fromCameraDirector(&context.core.camera_director);
}

fn setCameraMode(context: *mcp.GameContext, arguments: *const SetCameraModeArguments) anyerror!CameraState {
    const camera_director = &context.core.camera_director;
    expectAllowed(camera_director) catch |err| {
        sdk.misc.error_context.append("Failed to set the camera mode.", .{});
        return err;
    };
    camera_director.mode = arguments.mode;
    return .fromCameraDirector(camera_director);
}

fn placeFreeLookCamera(context: *mcp.GameContext, arguments: *const PlaceArguments) anyerror!CameraState {
    const camera_director = &context.core.camera_director;
    expectAllowed(camera_director) catch |err| {
        sdk.misc.error_context.append("Failed to place the free look camera.", .{});
        return err;
    };
    if (arguments.look_at != null and (arguments.pitch != null or arguments.yaw != null)) {
        sdk.misc.error_context.new("Give either look_at or pitch and yaw, not both.", .{});
        return error.ConflictingDirection;
    }
    var camera = camera_director.free_look_camera orelse model.Camera{
        .position = .zero,
        .pitch = 0,
        .yaw = 0,
        .roll = 0,
    };
    camera.position = arguments.position;
    if (arguments.look_at) |target| {
        const direction = target.subtract(arguments.position);
        const horizontal_distance = std.math.hypot(direction.x(), direction.y());
        if (horizontal_distance == 0 and direction.z() == 0) {
            sdk.misc.error_context.new("The camera can not look at its own position.", .{});
            return error.LookAtOwnPosition;
        }
        camera.yaw = std.math.atan2(direction.y(), direction.x());
        camera.pitch = 0;
        camera.rotatePitchYaw(std.math.atan2(direction.z(), horizontal_distance), 0);
    }
    if (arguments.pitch) |pitch| {
        camera.pitch = 0;
        camera.rotatePitchYaw(pitch, 0);
    }
    if (arguments.yaw) |yaw| camera.yaw = yaw;
    if (arguments.roll) |roll| camera.roll = roll;
    camera_director.free_look_camera = camera;
    camera_director.mode = .free_look;
    return .fromCameraDirector(camera_director);
}

fn expectAllowed(camera_director: *const core.CameraDirector) !void {
    if (!camera_director.is_allowed) {
        sdk.misc.error_context.new(
            "Controlling the camera is not allowed here. It is allowed in practice, replays and offline matches.",
            .{},
        );
        return error.CameraControlNotAllowed;
    }
}

const testing = std.testing;

test "setCameraMode should set the mode and fail when controlling the camera is not allowed" {
    var testing_context = mcp.TestingContext.init(.{});
    defer testing_context.deinit();
    var context = testing_context.getGameContext();
    const camera_director = &testing_context.core.camera_director;

    defer sdk.misc.error_context.clear();
    try testing.expectError(error.CameraControlNotAllowed, setCameraMode(&context, &.{ .mode = .free_look }));
    try testing.expectEqual(.live, camera_director.mode);

    camera_director.is_allowed = true;
    const state = try setCameraMode(&context, &.{ .mode = .recording });
    try testing.expectEqual(.recording, state.mode);
    try testing.expectEqual(.recording, camera_director.mode);
}

test "placeFreeLookCamera should move the camera so that it looks at look_at and switch to free look" {
    var testing_context = mcp.TestingContext.init(.{});
    defer testing_context.deinit();
    testing_context.core.camera_director.is_allowed = true;
    var context = testing_context.getGameContext();

    const state = try placeFreeLookCamera(&context, &.{
        .position = .fromArray(.{ 100, 200, 300 }),
        .look_at = .fromArray(.{ 100, 500, 0 }),
    });
    try testing.expectEqual(.free_look, state.mode);
    const camera = state.free_look_camera orelse return error.TestUnexpectedResult;
    try testing.expectEqual(sdk.math.Vec3.fromArray(.{ 100, 200, 300 }), camera.position);
    const forward = camera.localToWorldTranslation(.plus_x);
    const expected = sdk.math.Vec3.fromArray(.{ 0, 300, -300 }).normalize();
    try testing.expectApproxEqAbs(expected.x(), forward.x(), 0.0001);
    try testing.expectApproxEqAbs(expected.y(), forward.y(), 0.0001);
    try testing.expectApproxEqAbs(expected.z(), forward.z(), 0.0001);
}

test "placeFreeLookCamera should keep the current angles unless pitch, yaw or roll are given" {
    var testing_context = mcp.TestingContext.init(.{});
    defer testing_context.deinit();
    const camera_director = &testing_context.core.camera_director;
    camera_director.is_allowed = true;
    camera_director.free_look_camera = .{ .position = .zero, .pitch = 0.1, .yaw = 0.2, .roll = 0.3, .horizontal_fov = 70 };
    var context = testing_context.getGameContext();

    const kept_state = try placeFreeLookCamera(&context, &.{ .position = .fromArray(.{ 1, 2, 3 }) });
    try testing.expectEqual(model.Camera{
        .position = .fromArray(.{ 1, 2, 3 }),
        .pitch = 0.1,
        .yaw = 0.2,
        .roll = 0.3,
        .horizontal_fov = 70,
    }, kept_state.free_look_camera);

    const changed_state = try placeFreeLookCamera(&context, &.{ .position = .fromArray(.{ 1, 2, 3 }), .yaw = 1 });
    try testing.expectEqual(model.Camera{
        .position = .fromArray(.{ 1, 2, 3 }),
        .pitch = 0.1,
        .yaw = 1,
        .roll = 0.3,
        .horizontal_fov = 70,
    }, changed_state.free_look_camera);
}

test "placeFreeLookCamera should fail without changes for conflicting or impossible directions" {
    var testing_context = mcp.TestingContext.init(.{});
    defer testing_context.deinit();
    const camera_director = &testing_context.core.camera_director;
    camera_director.is_allowed = true;
    var context = testing_context.getGameContext();
    defer sdk.misc.error_context.clear();

    try testing.expectError(error.ConflictingDirection, placeFreeLookCamera(&context, &.{
        .position = .zero,
        .look_at = .fromArray(.{ 1, 0, 0 }),
        .yaw = 1,
    }));
    try testing.expectError(error.LookAtOwnPosition, placeFreeLookCamera(&context, &.{
        .position = .fromArray(.{ 1, 2, 3 }),
        .look_at = .fromArray(.{ 1, 2, 3 }),
    }));
    try testing.expectEqual(.live, camera_director.mode);
    try testing.expectEqual(null, camera_director.free_look_camera);
}
