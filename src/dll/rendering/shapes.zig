const std = @import("std");
const build_info = @import("build_info");
const sdk = @import("../../sdk/root.zig");
const game = @import("../game/root.zig");
const rendering = @import("root.zig");

pub const Shapes = struct {
    allocator: std.mem.Allocator,
    list: std.ArrayList(Shape),

    const Self = @This();
    pub const Shape = union(enum) {
        point: Point,
        line: Line,
        sphere: Sphere,
        cylinder: Cylinder,
        swept_cylinder: SweptCylinder,
        box: Box,

        pub const Point = struct {
            geometry: sdk.math.Vec3,
            color: sdk.math.Vec4,
            thickness: f32,
        };
        pub const Line = struct {
            geometry: sdk.math.LineSegment3,
            color: sdk.math.Vec4,
            thickness: f32,
            is_outline: bool,
        };
        pub const Sphere = struct {
            geometry: sdk.math.Sphere,
            fill_color: sdk.math.Vec4,
            outline_color: sdk.math.Vec4,
            outline_thickness: f32,
        };
        pub const Cylinder = struct {
            geometry: sdk.math.Cylinder,
            fill_color: sdk.math.Vec4,
            outline_color: sdk.math.Vec4,
            outline_thickness: f32,
        };
        pub const Box = struct {
            geometry: sdk.math.Box,
            fill_color: sdk.math.Vec4,
            outline_color: sdk.math.Vec4,
            outline_thickness: f32,
        };
        pub const SweptCylinder = struct {
            geometry: sdk.math.SweptCylinder,
            fill_color: sdk.math.Vec4,
            outline_color: sdk.math.Vec4,
            outline_thickness: f32,
        };
    };

    const circle_segments = 32;

    pub fn init(allocator: std.mem.Allocator) Self {
        return .{
            .allocator = allocator,
            .list = .empty,
        };
    }

    pub fn deinit(self: *Self) void {
        self.list.deinit(self.allocator);
    }

    pub fn clear(self: *Self) void {
        self.list.clearRetainingCapacity();
    }

    pub fn addPoint(self: *Self, point: sdk.math.Vec3, color: sdk.math.Vec4, thickness: f32) void {
        self.add(.{ .point = .{
            .geometry = point,
            .color = color,
            .thickness = thickness,
        } });
    }

    pub fn addLine(self: *Self, line: sdk.math.LineSegment3, color: sdk.math.Vec4, thickness: f32) void {
        self.add(.{ .line = .{
            .geometry = line,
            .color = color,
            .thickness = thickness,
            .is_outline = false,
        } });
    }

    pub fn addOutline(self: *Self, line: sdk.math.LineSegment3, color: sdk.math.Vec4, thickness: f32) void {
        self.add(.{ .line = .{
            .geometry = line,
            .color = color,
            .thickness = thickness,
            .is_outline = true,
        } });
    }

    pub fn addSphere(
        self: *Self,
        sphere: sdk.math.Sphere,
        fill_color: sdk.math.Vec4,
        outline_color: sdk.math.Vec4,
        outline_thickness: f32,
    ) void {
        self.add(.{ .sphere = .{
            .geometry = sphere,
            .fill_color = fill_color,
            .outline_color = outline_color,
            .outline_thickness = outline_thickness,
        } });
    }

    pub fn addCylinder(
        self: *Self,
        cylinder: sdk.math.Cylinder,
        fill_color: sdk.math.Vec4,
        outline_color: sdk.math.Vec4,
        outline_thickness: f32,
    ) void {
        self.add(.{ .cylinder = .{
            .geometry = cylinder,
            .fill_color = fill_color,
            .outline_color = outline_color,
            .outline_thickness = outline_thickness,
        } });
    }

    pub fn addBox(
        self: *Self,
        box: sdk.math.Box,
        fill_color: sdk.math.Vec4,
        outline_color: sdk.math.Vec4,
        outline_thickness: f32,
    ) void {
        self.add(.{ .box = .{
            .geometry = box,
            .fill_color = fill_color,
            .outline_color = outline_color,
            .outline_thickness = outline_thickness,
        } });
    }

    pub fn addSweptCylinder(
        self: *Self,
        swept_cylinder: sdk.math.SweptCylinder,
        fill_color: sdk.math.Vec4,
        outline_color: sdk.math.Vec4,
        outline_thickness: f32,
    ) void {
        self.add(.{ .swept_cylinder = .{
            .geometry = swept_cylinder,
            .fill_color = fill_color,
            .outline_color = outline_color,
            .outline_thickness = outline_thickness,
        } });
    }

    fn add(self: *Self, shape: Shape) void {
        self.list.append(self.allocator, shape) catch |err| {
            sdk.misc.error_context.new("Failed to add the shape to the array list.", .{});
            sdk.misc.error_context.append("Failed to add a shape to shape renderer.", .{});
            sdk.misc.error_context.logError(err);
            return;
        };
    }

    pub fn render(self: *const Self, triangles: anytype, lines: anytype, camera_position: sdk.math.Vec3) void {
        if (@typeInfo(@TypeOf(triangles)) != .pointer) {
            @compileError(
                "Expecting the triangles to be passed by reference but got type: " ++ @typeName(@TypeOf(triangles)),
            );
        }
        if (@typeInfo(@TypeOf(lines)) != .pointer) {
            @compileError(
                "Expecting the lines to be passed by reference but got type: " ++ @typeName(@TypeOf(lines)),
            );
        }
        for (self.list.items) |*shape| {
            switch (shape.*) {
                .point => |*point| {
                    renderPoint(point.geometry, point.color, point.thickness, lines);
                },
                .line => |*line| {
                    renderLine(line.geometry, line.color, line.thickness, line.is_outline, lines);
                },
                .sphere => |*sphere| {
                    renderSphereFill(sphere.geometry, sphere.fill_color, triangles);
                    renderSphereOutline(
                        sphere.geometry,
                        sphere.outline_color,
                        sphere.outline_thickness,
                        lines,
                        camera_position,
                    );
                },
                .cylinder => |*cylinder| {
                    renderCylinderFill(cylinder.geometry, cylinder.fill_color, triangles);
                    renderCylinderOutline(
                        cylinder.geometry,
                        cylinder.outline_color,
                        cylinder.outline_thickness,
                        lines,
                        camera_position,
                    );
                },
                .box => |*box| {
                    renderBoxFill(box.geometry, box.fill_color, triangles);
                    renderBoxOutline(box.geometry, box.outline_color, box.outline_thickness, lines);
                },
                .swept_cylinder => |*swept_cylinder| {
                    renderSweptCylinderFill(swept_cylinder.geometry, swept_cylinder.fill_color, triangles);
                    renderSweptCylinderOutline(
                        swept_cylinder.geometry,
                        swept_cylinder.outline_color,
                        swept_cylinder.outline_thickness,
                        lines,
                        camera_position,
                    );
                },
            }
        }
    }

    fn renderPoint(
        point: sdk.math.Vec3,
        color: sdk.math.Vec4,
        thickness: f32,
        lines: anytype,
    ) void {
        lines.add(.{ .point_1 = point, .point_2 = point }, color, thickness, 1);
    }

    fn renderLine(
        line: sdk.math.LineSegment3,
        color: sdk.math.Vec4,
        thickness: f32,
        is_outline: bool,
        lines: anytype,
    ) void {
        const depth_factor: f16 = if (is_outline) 0.01 else 1;
        lines.add(line, color, thickness, depth_factor);
    }

    fn renderSphereFill(
        sphere: sdk.math.Sphere,
        color: sdk.math.Vec4,
        triangles: anytype,
    ) void {
        const center = sphere.center;
        const radius = sphere.radius;
        const start_index = triangles.getNextIndex() orelse unreachable;

        const latitude_segments = circle_segments / 2;
        for (1..latitude_segments) |latitude_index| {
            const latitude_i: f32 = @floatFromInt(latitude_index);
            const latitude_n: f32 = @floatFromInt(latitude_segments);
            const latitude = std.math.pi * latitude_i / latitude_n;

            const ring_radius = radius * std.math.sin(latitude);
            const z = radius * std.math.cos(latitude);

            for (0..circle_segments) |longitude_index| {
                const longitude_i: f32 = @floatFromInt(longitude_index);
                const longitude_n: f32 = @floatFromInt(circle_segments);
                const angle = 2 * std.math.pi * longitude_i / longitude_n;

                const x = ring_radius * std.math.cos(angle);
                const y = ring_radius * std.math.sin(angle);

                const point = center.add(.fromArray(.{ x, y, z }));
                triangles.addVertex(point, color);
            }
        }
        const top_pole = center.add(.fromArray(.{ 0, 0, radius }));
        const bottom_pole = center.add(.fromArray(.{ 0, 0, -radius }));
        triangles.addVertex(top_pole, color);
        triangles.addVertex(bottom_pole, color);

        const ring_count = latitude_segments - 1;
        const top_pole_index = start_index + ring_count * circle_segments;
        const bottom_pole_index = top_pole_index + 1;

        for (0..ring_count - 1) |ring_index| {
            for (0..circle_segments) |segment_index| {
                const next_segment_index = (segment_index + 1) % circle_segments;
                const current_index: @TypeOf(start_index) = @intCast(
                    start_index + ring_index * circle_segments + segment_index,
                );
                const next_index: @TypeOf(start_index) = @intCast(
                    start_index + ring_index * circle_segments + next_segment_index,
                );
                const next_ring_index: @TypeOf(start_index) = @intCast(
                    start_index + (ring_index + 1) * circle_segments + segment_index,
                );
                const next_ring_next_index: @TypeOf(start_index) = @intCast(
                    start_index + (ring_index + 1) * circle_segments + next_segment_index,
                );
                triangles.addTriangle(current_index, next_index, next_ring_index);
                triangles.addTriangle(next_index, next_ring_next_index, next_ring_index);
            }
        }

        for (0..circle_segments) |segment_index| {
            const next_segment_index = (segment_index + 1) % circle_segments;
            const current_index: @TypeOf(start_index) = @intCast(start_index + segment_index);
            const next_index: @TypeOf(start_index) = @intCast(start_index + next_segment_index);
            triangles.addTriangle(top_pole_index, current_index, next_index);
        }

        const last_ring_start = start_index + (ring_count - 1) * circle_segments;
        for (0..circle_segments) |segment_index| {
            const next_segment_index = (segment_index + 1) % circle_segments;
            const current_index: @TypeOf(start_index) = @intCast(last_ring_start + segment_index);
            const next_index: @TypeOf(start_index) = @intCast(last_ring_start + next_segment_index);
            triangles.addTriangle(current_index, bottom_pole_index, next_index);
        }
    }

    fn renderSphereOutline(
        sphere: sdk.math.Sphere,
        color: sdk.math.Vec4,
        thickness: f32,
        lines: anytype,
        camera_position: sdk.math.Vec3,
    ) void {
        const camera_to_sphere = camera_position.distanceTo(sphere.center);
        const circle_radius, const camera_to_circle = if (sphere.radius != 0) block: {
            if (camera_to_sphere < sphere.radius) {
                return;
            }
            const camera_to_edge = std.math.sqrt(
                (camera_to_sphere * camera_to_sphere) - (sphere.radius * sphere.radius),
            );
            const circle_radius = sphere.radius * camera_to_edge / camera_to_sphere;
            const camera_to_circle = circle_radius * camera_to_edge / sphere.radius;
            break :block .{ circle_radius, camera_to_circle };
        } else .{ 0, camera_to_sphere };

        const forward = sphere.center.subtract(camera_position).normalize();
        const arbitrary: sdk.math.Vec3 = if (forward.z() < 0.999) .plus_z else .plus_x;
        const right = arbitrary.cross(forward).normalize();
        const up = forward.cross(right);
        const circle_center = camera_position.add(forward.scale(camera_to_circle));

        for (0..circle_segments) |index| {
            const i_1: f32 = @floatFromInt(index);
            const i_2: f32 = @floatFromInt(index + 1);
            const n: f32 = @floatFromInt(circle_segments);
            const angle_1 = 2 * std.math.pi * i_1 / n;
            const angle_2 = 2 * std.math.pi * i_2 / n;
            const point_1 = right.scale(std.math.cos(angle_1))
                .add(up.scale(std.math.sin(angle_1)))
                .scale(circle_radius)
                .add(circle_center);
            const point_2 = right.scale(std.math.cos(angle_2))
                .add(up.scale(std.math.sin(angle_2)))
                .scale(circle_radius)
                .add(circle_center);
            lines.add(.{ .point_1 = point_1, .point_2 = point_2 }, color, thickness, 1);
        }
    }

    fn renderCylinderFill(
        cylinder: sdk.math.Cylinder,
        color: sdk.math.Vec4,
        triangles: anytype,
    ) void {
        const center = cylinder.center;
        const radius = cylinder.radius;
        const half_height = cylinder.half_height;
        const start_index = triangles.getNextIndex() orelse unreachable;

        if (half_height == 0) {
            for (0..circle_segments) |index| {
                const i: f32 = @floatFromInt(index);
                const n: f32 = @floatFromInt(circle_segments);
                const angle = 2 * std.math.pi * i / n;
                const x = radius * std.math.cos(angle);
                const y = radius * std.math.sin(angle);
                triangles.addVertex(center.add(.fromArray(.{ x, y, 0 })), color);
            }
            triangles.addVertex(center, color);

            const center_index = start_index + circle_segments;
            for (0..circle_segments) |segment_index| {
                const next_segment_index = (segment_index + 1) % circle_segments;
                const index: @TypeOf(start_index) = @intCast(start_index + segment_index);
                const next_index: @TypeOf(start_index) = @intCast(start_index + next_segment_index);
                triangles.addTriangle(index, next_index, center_index);
            }
            return;
        }

        for (0..circle_segments) |index| {
            const i: f32 = @floatFromInt(index);
            const n: f32 = @floatFromInt(circle_segments);
            const angle = 2 * std.math.pi * i / n;
            const x = radius * std.math.cos(angle);
            const y = radius * std.math.sin(angle);
            const bottom_point = center.add(.fromArray(.{ x, y, -half_height }));
            const top_point = center.add(.fromArray(.{ x, y, half_height }));
            triangles.addVertex(bottom_point, color);
            triangles.addVertex(top_point, color);
        }
        const bottom_center = center.add(.fromArray(.{ 0, 0, -half_height }));
        const top_center = center.add(.fromArray(.{ 0, 0, half_height }));
        triangles.addVertex(bottom_center, color);
        triangles.addVertex(top_center, color);

        const bottom_center_index = start_index + (2 * circle_segments);
        const top_center_index = bottom_center_index + 1;
        for (0..circle_segments) |segment_index| {
            const next_segment_index = (segment_index + 1) % circle_segments;
            const bottom_index: @TypeOf(start_index) = @intCast(start_index + (2 * segment_index));
            const top_index = bottom_index + 1;
            const next_bottom_index: @TypeOf(start_index) = @intCast(start_index + (2 * next_segment_index));
            const next_top_index = next_bottom_index + 1;
            triangles.addTriangle(bottom_index, next_bottom_index, top_index);
            triangles.addTriangle(next_bottom_index, next_top_index, top_index);
            triangles.addTriangle(bottom_center_index, bottom_index, next_bottom_index);
            triangles.addTriangle(top_index, next_top_index, top_center_index);
        }
    }

    fn renderCylinderOutline(
        cylinder: sdk.math.Cylinder,
        color: sdk.math.Vec4,
        thickness: f32,
        lines: anytype,
        camera_position: sdk.math.Vec3,
    ) void {
        const radius = cylinder.radius;
        const center = cylinder.center;
        const half_height = cylinder.half_height;

        const camera_to_center = camera_position.swizzle("xy").distanceTo(center.swizzle("xy"));
        if (half_height != 0 and camera_to_center > radius) {
            const edge_offset, const camera_to_edges_base = if (radius != 0) block: {
                const camera_to_edge = std.math.sqrt(
                    (camera_to_center * camera_to_center) - (radius * radius),
                );
                const edge_offset = radius * camera_to_edge / camera_to_center;
                const camera_to_edges_base = edge_offset * camera_to_edge / radius;
                break :block .{ edge_offset, camera_to_edges_base };
            } else .{ 0, camera_to_center };

            const forward = center.swizzle("xy").subtract(camera_position.swizzle("xy")).normalize();
            const right = sdk.math.Vec2.fromArray(.{ -forward.y(), forward.x() });
            const base = camera_position.swizzle("xy").add(forward.scale(camera_to_edges_base));
            const offset = right.scale(edge_offset);

            const line_1 = sdk.math.LineSegment3{
                .point_1 = base.add(offset).extend(center.z() + half_height),
                .point_2 = base.add(offset).extend(center.z() - half_height),
            };
            const line_2 = sdk.math.LineSegment3{
                .point_1 = base.subtract(offset).extend(center.z() + half_height),
                .point_2 = base.subtract(offset).extend(center.z() - half_height),
            };
            lines.add(line_1, color, thickness, 1);
            lines.add(line_2, color, thickness, 1);
        }

        for (0..circle_segments) |index| {
            const i_1: f32 = @floatFromInt(index);
            const i_2: f32 = @floatFromInt(index + 1);
            const n: f32 = @floatFromInt(circle_segments);
            const angle_1 = 2 * std.math.pi * i_1 / n;
            const angle_2 = 2 * std.math.pi * i_2 / n;
            const line_1 = sdk.math.LineSegment3{
                .point_1 = center.add(.fromArray(.{
                    radius * std.math.cos(angle_1),
                    radius * std.math.sin(angle_1),
                    half_height,
                })),
                .point_2 = center.add(.fromArray(.{
                    radius * std.math.cos(angle_2),
                    radius * std.math.sin(angle_2),
                    half_height,
                })),
            };
            const line_2 = sdk.math.LineSegment3{
                .point_1 = center.add(.fromArray(.{
                    radius * std.math.cos(angle_1),
                    radius * std.math.sin(angle_1),
                    -half_height,
                })),
                .point_2 = center.add(.fromArray(.{
                    radius * std.math.cos(angle_2),
                    radius * std.math.sin(angle_2),
                    -half_height,
                })),
            };
            lines.add(line_1, color, thickness, 1);
            if (half_height != 0) {
                lines.add(line_2, color, thickness, 1);
            }
        }
    }

    fn renderBoxFill(box: sdk.math.Box, color: sdk.math.Vec4, triangles: anytype) void {
        const start_index = triangles.getNextIndex() orelse unreachable;
        for (0..8) |corner_index| {
            triangles.addVertex(getBoxCorner(box, corner_index), color);
        }
        // Corner index bits: 1 = +x, 2 = +y, 4 = +z.
        const faces = [6][4]u8{
            .{ 0, 2, 3, 1 },
            .{ 4, 5, 7, 6 },
            .{ 0, 1, 5, 4 },
            .{ 2, 6, 7, 3 },
            .{ 0, 4, 6, 2 },
            .{ 1, 3, 7, 5 },
        };
        for (faces) |face| {
            triangles.addTriangle(start_index + face[0], start_index + face[1], start_index + face[2]);
            triangles.addTriangle(start_index + face[0], start_index + face[2], start_index + face[3]);
        }
    }

    fn renderBoxOutline(box: sdk.math.Box, color: sdk.math.Vec4, thickness: f32, lines: anytype) void {
        for (0..8) |corner_index| {
            for ([_]usize{ 1, 2, 4 }) |axis_bit| {
                if (corner_index & axis_bit != 0) {
                    continue;
                }
                lines.add(.{
                    .point_1 = getBoxCorner(box, corner_index),
                    .point_2 = getBoxCorner(box, corner_index | axis_bit),
                }, color, thickness, 1);
            }
        }
    }

    fn getBoxCorner(box: sdk.math.Box, corner_index: usize) sdk.math.Vec3 {
        const half_size = box.half_size;
        const x = switch (corner_index & 1 != 0) {
            true => half_size.x(),
            false => -half_size.x(),
        };
        const y = switch (corner_index & 2 != 0) {
            true => half_size.y(),
            false => -half_size.y(),
        };
        const z = switch (corner_index & 4 != 0) {
            true => half_size.z(),
            false => -half_size.z(),
        };
        const horizontal = sdk.math.Vec2.fromArray(.{ x, y }).rotateZ(box.rotation);
        return box.center.add(horizontal.extend(z));
    }

    fn renderSweptCylinderFill(
        swept_cylinder: sdk.math.SweptCylinder,
        color: sdk.math.Vec4,
        triangles: anytype,
    ) void {
        const ends = [2]sdk.math.Vec3{ swept_cylinder.line.point_1, swept_cylinder.line.point_2 };
        const half_height = swept_cylinder.half_height;
        const difference = ends[1].subtract(ends[0]);
        const top_end = getSweptCylinderTopEnd(difference);
        const bottom_end = 1 - top_end;
        const start_index = triangles.getNextIndex() orelse unreachable;
        const Index = @TypeOf(start_index);

        for (0..circle_segments) |segment_index| {
            for (0..ends.len) |end| {
                triangles.addVertex(getSweptCylinderPoint(swept_cylinder, segment_index, end, false), color);
                triangles.addVertex(getSweptCylinderPoint(swept_cylinder, segment_index, end, true), color);
            }
        }
        triangles.addVertex(ends[bottom_end].add(.fromArray(.{ 0, 0, -half_height })), color);
        triangles.addVertex(ends[top_end].add(.fromArray(.{ 0, 0, half_height })), color);

        const vertex = struct {
            fn call(start: Index, segment_index: usize, end: usize, is_top: bool) Index {
                return @intCast(start + (4 * segment_index) + (2 * end) + @intFromBool(is_top));
            }
        }.call;
        const bottom_center_index: Index = @intCast(start_index + (4 * circle_segments));
        const top_center_index = bottom_center_index + 1;
        for (0..circle_segments) |segment_index| {
            const next_segment_index = (segment_index + 1) % circle_segments;
            const end = getSweptCylinderFaceEnd(segment_index, difference);
            const next_end = getSweptCylinderFaceEnd(next_segment_index, difference);

            const face_bottom = vertex(start_index, segment_index, end, false);
            const face_top = vertex(start_index, segment_index, end, true);
            const next_face_bottom = vertex(start_index, next_segment_index, end, false);
            const next_face_top = vertex(start_index, next_segment_index, end, true);
            triangles.addTriangle(face_bottom, next_face_bottom, face_top);
            triangles.addTriangle(next_face_bottom, next_face_top, face_top);

            const bottom_cap = vertex(start_index, segment_index, bottom_end, false);
            const next_bottom_cap = vertex(start_index, next_segment_index, bottom_end, false);
            const top_cap = vertex(start_index, segment_index, top_end, true);
            const next_top_cap = vertex(start_index, next_segment_index, top_end, true);
            triangles.addTriangle(bottom_center_index, bottom_cap, next_bottom_cap);
            triangles.addTriangle(top_cap, next_top_cap, top_center_index);

            const is_top_strip = end != top_end;
            const strip_1 = vertex(start_index, segment_index, 0, is_top_strip);
            const strip_2 = vertex(start_index, segment_index, 1, is_top_strip);
            const next_strip_1 = vertex(start_index, next_segment_index, 0, is_top_strip);
            const next_strip_2 = vertex(start_index, next_segment_index, 1, is_top_strip);
            triangles.addTriangle(strip_1, next_strip_1, strip_2);
            triangles.addTriangle(next_strip_1, next_strip_2, strip_2);

            if (next_end != end) {
                const wall_bottom_1 = vertex(start_index, next_segment_index, 0, false);
                const wall_bottom_2 = vertex(start_index, next_segment_index, 1, false);
                const wall_top_1 = vertex(start_index, next_segment_index, 0, true);
                const wall_top_2 = vertex(start_index, next_segment_index, 1, true);
                triangles.addTriangle(wall_bottom_1, wall_bottom_2, wall_top_1);
                triangles.addTriangle(wall_bottom_2, wall_top_2, wall_top_1);
            }
        }
    }

    fn renderSweptCylinderOutline(
        swept_cylinder: sdk.math.SweptCylinder,
        color: sdk.math.Vec4,
        thickness: f32,
        lines: anytype,
        camera_position: sdk.math.Vec3,
    ) void {
        const ends = [2]sdk.math.Vec3{ swept_cylinder.line.point_1, swept_cylinder.line.point_2 };
        const radius = swept_cylinder.radius;
        const half_height = swept_cylinder.half_height;
        const difference = ends[1].subtract(ends[0]);
        const top_end = getSweptCylinderTopEnd(difference);
        const bottom_end = 1 - top_end;

        if (difference.swizzle("xy").isZero(1e-6)) {
            const bottom = ends[bottom_end].z() - half_height;
            const top = ends[top_end].z() + half_height;
            const cylinder = sdk.math.Cylinder{
                .center = ends[0].swizzle("xy").extend(0.5 * (bottom + top)),
                .radius = radius,
                .half_height = 0.5 * (top - bottom),
            };
            renderCylinderOutline(cylinder, color, thickness, lines, camera_position);
            return;
        }

        const is_same_height = @abs(difference.z()) < 1e-4;

        for (0..circle_segments) |segment_index| {
            const next_segment_index = (segment_index + 1) % circle_segments;
            const end = getSweptCylinderFaceEnd(segment_index, difference);
            const next_end = getSweptCylinderFaceEnd(next_segment_index, difference);

            for ([2]bool{ false, true }) |is_top| {
                lines.add(.{
                    .point_1 = getSweptCylinderPoint(swept_cylinder, segment_index, end, is_top),
                    .point_2 = getSweptCylinderPoint(swept_cylinder, next_segment_index, end, is_top),
                }, color, thickness, 1);
            }

            if (next_end != end) {
                for ([2]bool{ false, true }) |is_top| {
                    lines.add(.{
                        .point_1 = getSweptCylinderPoint(swept_cylinder, next_segment_index, 0, is_top),
                        .point_2 = getSweptCylinderPoint(swept_cylinder, next_segment_index, 1, is_top),
                    }, color, thickness, 1);
                }
            }

            if (!is_same_height) {
                const inner_end = 1 - end;
                const is_top = inner_end == top_end;
                lines.add(.{
                    .point_1 = getSweptCylinderPoint(swept_cylinder, segment_index, inner_end, is_top),
                    .point_2 = getSweptCylinderPoint(swept_cylinder, next_segment_index, inner_end, is_top),
                }, color, thickness, 1);
            }
        }

        const camera_xy = camera_position.swizzle("xy");
        for (ends, 0..) |center, end| {
            const camera_offset = camera_xy.subtract(center.swizzle("xy"));
            const directions = findUnitVectorsWithDot(camera_offset, radius) orelse continue;
            for (directions) |direction| {
                if (getSweptCylinderNormalEnd(direction, difference) != end) {
                    continue;
                }
                const edge = center.add(direction.scale(radius).extend(0));
                lines.add(.{
                    .point_1 = edge.add(.fromArray(.{ 0, 0, half_height })),
                    .point_2 = edge.add(.fromArray(.{ 0, 0, -half_height })),
                }, color, thickness, 1);
            }
        }

        if (is_same_height) {
            return;
        }

        const bottom_to_top = ends[top_end].subtract(ends[bottom_end]);
        for ([2]bool{ false, true }) |is_top| {
            const z = switch (is_top) {
                true => half_height,
                false => -half_height,
            };
            const strip_end = switch (is_top) {
                true => bottom_end,
                false => top_end,
            };
            const base = ends[bottom_end].add(.fromArray(.{ 0, 0, z }));
            const base_offset = base.subtract(camera_position);
            const vector = base_offset.swizzle("xy").scale(bottom_to_top.z())
                .subtract(bottom_to_top.swizzle("xy").scale(base_offset.z()));
            const directions = findUnitVectorsWithDot(vector, -radius * bottom_to_top.z()) orelse continue;
            for (directions) |direction| {
                if (getSweptCylinderNormalEnd(direction, difference) != strip_end) {
                    continue;
                }
                const edge = base.add(direction.scale(radius).extend(0));
                lines.add(.{ .point_1 = edge, .point_2 = edge.add(bottom_to_top) }, color, thickness, 1);
            }
        }
    }

    fn findUnitVectorsWithDot(vector: sdk.math.Vec2, dot: f32) ?[2]sdk.math.Vec2 {
        const length = vector.length();
        if (length <= @abs(dot)) {
            return null;
        }
        const forward = vector.scaleDown(length);
        const right = sdk.math.Vec2.fromArray(.{ -forward.y(), forward.x() });
        const along = dot / length;
        const across = std.math.sqrt(1 - (along * along));
        return .{
            forward.scale(along).add(right.scale(across)),
            forward.scale(along).subtract(right.scale(across)),
        };
    }

    fn getSweptCylinderPoint(
        swept_cylinder: sdk.math.SweptCylinder,
        segment_index: usize,
        end: usize,
        is_top: bool,
    ) sdk.math.Vec3 {
        const i: f32 = @floatFromInt(segment_index);
        const n: f32 = @floatFromInt(circle_segments);
        const difference = swept_cylinder.line.point_2.subtract(swept_cylinder.line.point_1);
        const angle = getSweptCylinderRotation(difference) + (2 * std.math.pi * i / n);
        const radius = swept_cylinder.radius;
        const center = switch (end) {
            0 => swept_cylinder.line.point_1,
            else => swept_cylinder.line.point_2,
        };
        const z = switch (is_top) {
            true => swept_cylinder.half_height,
            false => -swept_cylinder.half_height,
        };
        return center.add(.fromArray(.{ radius * std.math.cos(angle), radius * std.math.sin(angle), z }));
    }

    fn getSweptCylinderRotation(difference: sdk.math.Vec3) f32 {
        const horizontal = difference.swizzle("xy");
        return switch (horizontal.isZero(1e-6)) {
            true => 0,
            false => std.math.atan2(horizontal.y(), horizontal.x()),
        };
    }

    fn getSweptCylinderFaceNormal(segment_index: usize, difference: sdk.math.Vec3) sdk.math.Vec2 {
        const i: f32 = @floatFromInt(segment_index);
        const n: f32 = @floatFromInt(circle_segments);
        const angle = getSweptCylinderRotation(difference) + (2 * std.math.pi * (i + 0.5) / n);
        return .fromArray(.{ std.math.cos(angle), std.math.sin(angle) });
    }

    fn getSweptCylinderFaceEnd(segment_index: usize, difference: sdk.math.Vec3) usize {
        return getSweptCylinderNormalEnd(getSweptCylinderFaceNormal(segment_index, difference), difference);
    }

    fn getSweptCylinderNormalEnd(normal: sdk.math.Vec2, difference: sdk.math.Vec3) usize {
        return switch (normal.dot(difference.swizzle("xy")) > 0) {
            true => 1,
            false => 0,
        };
    }

    fn getSweptCylinderTopEnd(difference: sdk.math.Vec3) usize {
        return switch (difference.z() >= 0) {
            true => 1,
            false => 0,
        };
    }
};

const testing = std.testing;

const MockLines = struct {
    allocator: std.mem.Allocator,
    list: std.ArrayList(Line),

    const Self = @This();
    const Line = struct {
        geometry: sdk.math.LineSegment3,
        color: sdk.math.Vec4,
        thickness: f32,
        depth_factor: f16,
    };

    pub fn init(allocator: std.mem.Allocator) Self {
        return .{
            .allocator = allocator,
            .list = .empty,
        };
    }

    pub fn deinit(self: *Self) void {
        self.list.deinit(self.allocator);
    }

    pub fn add(
        self: *Self,
        line: sdk.math.LineSegment3,
        color: sdk.math.Vec4,
        thickness: f32,
        depth_factor: f16,
    ) void {
        self.list.append(self.allocator, .{
            .geometry = line,
            .color = color,
            .thickness = thickness,
            .depth_factor = depth_factor,
        }) catch @panic("Failed to add line to list.");
    }
};

const MockTriangles = struct {
    allocator: std.mem.Allocator,
    vertices: std.ArrayList(Vertex),
    indices: std.ArrayList(Index),

    const Self = @This();
    const Vertex = extern struct {
        position: sdk.math.Vec3,
        color: sdk.math.Vec4,
    };
    const Index = u16;

    pub fn init(allocator: std.mem.Allocator) Self {
        return .{
            .allocator = allocator,
            .vertices = .empty,
            .indices = .empty,
        };
    }

    pub fn deinit(self: *Self) void {
        self.indices.deinit(self.allocator);
        self.vertices.deinit(self.allocator);
    }

    pub fn addVertex(self: *Self, position: sdk.math.Vec3, color: sdk.math.Vec4) void {
        self.vertices.append(self.allocator, .{ .position = position, .color = color }) catch
            @panic("Failed to add vertex to list.");
    }

    pub fn addTriangle(self: *Self, index_1: Index, index_2: Index, index_3: Index) void {
        self.indices.appendSlice(self.allocator, &.{ index_1, index_2, index_3 }) catch
            @panic("Failed to add indices to list.");
    }

    pub fn getNextIndex(self: *const Self) ?Index {
        return std.math.cast(Index, self.vertices.items.len);
    }
};

test "should render point correctly" {
    var triangles = MockTriangles.init(testing.allocator);
    defer triangles.deinit();
    var lines = MockLines.init(testing.allocator);
    defer lines.deinit();
    var shapes = Shapes.init(testing.allocator);
    defer shapes.deinit();

    shapes.addPoint(.fromArray(.{ 1, 2, 3 }), .fromArray(.{ 0.1, 0.2, 0.3, 0.4 }), 10);
    shapes.render(&triangles, &lines, .zero);

    try testing.expectEqual(0, triangles.vertices.items.len);
    try testing.expectEqual(0, triangles.indices.items.len);
    try testing.expectEqual(1, lines.list.items.len);
    const line = &lines.list.items[0];
    try testing.expectEqual(sdk.math.LineSegment3{
        .point_1 = .fromArray(.{ 1, 2, 3 }),
        .point_2 = .fromArray(.{ 1, 2, 3 }),
    }, line.geometry);
    try testing.expectEqual(sdk.math.Vec4.fromArray(.{ 0.1, 0.2, 0.3, 0.4 }), line.color);
    try testing.expectEqual(10, line.thickness);
    try testing.expectEqual(1, line.depth_factor);
}

test "should render normal line correctly" {
    var triangles = MockTriangles.init(testing.allocator);
    defer triangles.deinit();
    var lines = MockLines.init(testing.allocator);
    defer lines.deinit();
    var shapes = Shapes.init(testing.allocator);
    defer shapes.deinit();

    shapes.addLine(
        .{ .point_1 = .fromArray(.{ 1, 2, 3 }), .point_2 = .fromArray(.{ 4, 5, 6 }) },
        .fromArray(.{ 0.1, 0.2, 0.3, 0.4 }),
        10,
    );
    shapes.render(&triangles, &lines, .zero);

    try testing.expectEqual(0, triangles.vertices.items.len);
    try testing.expectEqual(0, triangles.indices.items.len);
    try testing.expectEqual(1, lines.list.items.len);
    const line = &lines.list.items[0];
    try testing.expectEqual(sdk.math.LineSegment3{
        .point_1 = .fromArray(.{ 1, 2, 3 }),
        .point_2 = .fromArray(.{ 4, 5, 6 }),
    }, line.geometry);
    try testing.expectEqual(sdk.math.Vec4.fromArray(.{ 0.1, 0.2, 0.3, 0.4 }), line.color);
    try testing.expectEqual(10, line.thickness);
    try testing.expectEqual(1, line.depth_factor);
}

test "should render outline correctly" {
    var triangles = MockTriangles.init(testing.allocator);
    defer triangles.deinit();
    var lines = MockLines.init(testing.allocator);
    defer lines.deinit();
    var shapes = Shapes.init(testing.allocator);
    defer shapes.deinit();

    shapes.addOutline(
        .{ .point_1 = .fromArray(.{ 1, 2, 3 }), .point_2 = .fromArray(.{ 4, 5, 6 }) },
        .fromArray(.{ 0.1, 0.2, 0.3, 0.4 }),
        10,
    );
    shapes.render(&triangles, &lines, .zero);

    try testing.expectEqual(0, triangles.vertices.items.len);
    try testing.expectEqual(0, triangles.indices.items.len);
    try testing.expectEqual(1, lines.list.items.len);
    const line = lines.list.items[0];
    try testing.expectEqual(sdk.math.LineSegment3{
        .point_1 = .fromArray(.{ 1, 2, 3 }),
        .point_2 = .fromArray(.{ 4, 5, 6 }),
    }, line.geometry);
    try testing.expectEqual(sdk.math.Vec4.fromArray(.{ 0.1, 0.2, 0.3, 0.4 }), line.color);
    try testing.expectEqual(10, line.thickness);
    try testing.expectEqual(0.01, line.depth_factor);
}

test "should render sphere correctly" {
    var triangles = MockTriangles.init(testing.allocator);
    defer triangles.deinit();
    var lines = MockLines.init(testing.allocator);
    defer lines.deinit();
    var shapes = Shapes.init(testing.allocator);
    defer shapes.deinit();

    const center = sdk.math.Vec3.fromArray(.{ 1, 2, 3 });
    const camera = sdk.math.Vec3.fromArray(.{ 3, 4, 3 });
    shapes.addSphere(
        .{ .center = center, .radius = 2 },
        .fromArray(.{ 0.1, 0.2, 0.3, 0.4 }),
        .fromArray(.{ 0.5, 0.6, 0.7, 0.8 }),
        10,
    );
    shapes.render(&triangles, &lines, camera);

    const expected_vertex_count = ((Shapes.circle_segments / 2 - 1) * Shapes.circle_segments) + 2;
    try testing.expectEqual(expected_vertex_count, triangles.vertices.items.len);
    for (triangles.vertices.items) |*vertex| {
        try testing.expectApproxEqAbs(2, vertex.position.distanceTo(center), 0.0001);
        try testing.expectEqual(sdk.math.Vec4.fromArray(.{ 0.1, 0.2, 0.3, 0.4 }), vertex.color);
    }

    try testing.expectEqual(Shapes.circle_segments, lines.list.items.len);
    for (lines.list.items) |*line| {
        try testing.expectApproxEqAbs(2, line.geometry.point_1.distanceTo(center), 0.0001);
        try testing.expectApproxEqAbs(2, line.geometry.point_2.distanceTo(center), 0.0001);
        try testing.expectApproxEqAbs(2, line.geometry.point_1.distanceTo(camera), 0.0001);
        try testing.expectApproxEqAbs(2, line.geometry.point_2.distanceTo(camera), 0.0001);
        try testing.expectEqual(sdk.math.Vec4.fromArray(.{ 0.5, 0.6, 0.7, 0.8 }), line.color);
        try testing.expectEqual(10, line.thickness);
        try testing.expectEqual(1, line.depth_factor);
    }
}

test "should render no lines when camera is inside sphere" {
    var triangles = MockTriangles.init(testing.allocator);
    defer triangles.deinit();
    var lines = MockLines.init(testing.allocator);
    defer lines.deinit();
    var shapes = Shapes.init(testing.allocator);
    defer shapes.deinit();

    shapes.addSphere(
        .{ .center = .zero, .radius = 2 },
        .fromArray(.{ 0.1, 0.2, 0.3, 0.4 }),
        .fromArray(.{ 0.5, 0.6, 0.7, 0.8 }),
        10,
    );
    shapes.render(&triangles, &lines, .plus_x);

    try testing.expectEqual(0, lines.list.items.len);
}

test "should render cylinder correctly" {
    var triangles = MockTriangles.init(testing.allocator);
    defer triangles.deinit();
    var lines = MockLines.init(testing.allocator);
    defer lines.deinit();
    var shapes = Shapes.init(testing.allocator);
    defer shapes.deinit();

    shapes.addCylinder(
        .{ .center = .fromArray(.{ 1, 2, 3 }), .radius = 2, .half_height = 1 },
        .fromArray(.{ 0.1, 0.2, 0.3, 0.4 }),
        .fromArray(.{ 0.5, 0.6, 0.7, 0.8 }),
        10,
    );
    shapes.render(&triangles, &lines, .fromArray(.{ 3, 4, 3 }));

    try testing.expectEqual(2 * Shapes.circle_segments + 2, triangles.vertices.items.len);
    try testing.expectEqual(3 * 4 * Shapes.circle_segments, triangles.indices.items.len);
    for (triangles.vertices.items[0..(triangles.vertices.items.len - 2)]) |*vertex| {
        try testing.expectApproxEqAbs(2, @min(
            vertex.position.distanceTo(.fromArray(.{ 1, 2, 4 })),
            vertex.position.distanceTo(.fromArray(.{ 1, 2, 2 })),
        ), 0.0001);
        try testing.expectApproxEqAbs(2, @min(
            vertex.position.distanceTo(.fromArray(.{ 1, 2, 4 })),
            vertex.position.distanceTo(.fromArray(.{ 1, 2, 2 })),
        ), 0.0001);
        try testing.expectEqual(sdk.math.Vec4.fromArray(.{ 0.1, 0.2, 0.3, 0.4 }), vertex.color);
    }
    for (triangles.vertices.items[(triangles.vertices.items.len - 2)..]) |*vertex| {
        try testing.expectApproxEqAbs(0, @min(
            vertex.position.distanceTo(.fromArray(.{ 1, 2, 4 })),
            vertex.position.distanceTo(.fromArray(.{ 1, 2, 2 })),
        ), 0.0001);
        try testing.expectApproxEqAbs(0, @min(
            vertex.position.distanceTo(.fromArray(.{ 1, 2, 4 })),
            vertex.position.distanceTo(.fromArray(.{ 1, 2, 2 })),
        ), 0.0001);
        try testing.expectEqual(sdk.math.Vec4.fromArray(.{ 0.1, 0.2, 0.3, 0.4 }), vertex.color);
    }

    try testing.expectEqual(2 * Shapes.circle_segments + 2, lines.list.items.len);
    for (lines.list.items[0..2]) |*line| {
        try testing.expectApproxEqAbs(2, line.geometry.point_1.distanceTo(.fromArray(.{ 1, 2, 4 })), 0.0001);
        try testing.expectApproxEqAbs(2, line.geometry.point_2.distanceTo(.fromArray(.{ 1, 2, 2 })), 0.0001);
        try testing.expectApproxEqAbs(2, line.geometry.point_1.distanceTo(.fromArray(.{ 3, 4, 4 })), 0.0001);
        try testing.expectApproxEqAbs(2, line.geometry.point_2.distanceTo(.fromArray(.{ 3, 4, 2 })), 0.0001);
        try testing.expectEqual(sdk.math.Vec4.fromArray(.{ 0.5, 0.6, 0.7, 0.8 }), line.color);
        try testing.expectEqual(10, line.thickness);
        try testing.expectEqual(1, line.depth_factor);
    }
    for (lines.list.items[2..]) |*line| {
        try testing.expectApproxEqAbs(2, @min(
            line.geometry.point_1.distanceTo(.fromArray(.{ 1, 2, 4 })),
            line.geometry.point_1.distanceTo(.fromArray(.{ 1, 2, 2 })),
        ), 0.0001);
        try testing.expectApproxEqAbs(2, @min(
            line.geometry.point_2.distanceTo(.fromArray(.{ 1, 2, 4 })),
            line.geometry.point_2.distanceTo(.fromArray(.{ 1, 2, 2 })),
        ), 0.0001);
        try testing.expectEqual(sdk.math.Vec4.fromArray(.{ 0.5, 0.6, 0.7, 0.8 }), line.color);
        try testing.expectEqual(10, line.thickness);
        try testing.expectEqual(1, line.depth_factor);
    }
}

test "should not render cylinder side lines when camera 2D projection is inside cylinder 2D projection" {
    var triangles = MockTriangles.init(testing.allocator);
    defer triangles.deinit();
    var lines = MockLines.init(testing.allocator);
    defer lines.deinit();
    var shapes = Shapes.init(testing.allocator);
    defer shapes.deinit();

    shapes.addCylinder(
        .{ .center = .zero, .radius = 2, .half_height = 1 },
        .fromArray(.{ 0.1, 0.2, 0.3, 0.4 }),
        .fromArray(.{ 0.5, 0.6, 0.7, 0.8 }),
        10,
    );
    shapes.render(&triangles, &lines, .fromArray(.{ 1, 0, 3 }));

    const items = lines.list.items;
    try testing.expectEqual(2 * Shapes.circle_segments, items.len);
    for (items) |*item| {
        try testing.expectApproxEqAbs(2, @min(
            item.geometry.point_1.distanceTo(.fromArray(.{ 0, 0, 1 })),
            item.geometry.point_1.distanceTo(.fromArray(.{ 0, 0, -1 })),
        ), 0.0001);
        try testing.expectApproxEqAbs(2, @min(
            item.geometry.point_2.distanceTo(.fromArray(.{ 0, 0, 1 })),
            item.geometry.point_2.distanceTo(.fromArray(.{ 0, 0, -1 })),
        ), 0.0001);
        try testing.expectEqual(sdk.math.Vec4.fromArray(.{ 0.5, 0.6, 0.7, 0.8 }), item.color);
        try testing.expectEqual(10, item.thickness);
        try testing.expectEqual(1, item.depth_factor);
    }
}

test "should render zero height cylinder as a single circle" {
    var triangles = MockTriangles.init(testing.allocator);
    defer triangles.deinit();
    var lines = MockLines.init(testing.allocator);
    defer lines.deinit();
    var shapes = Shapes.init(testing.allocator);
    defer shapes.deinit();

    shapes.addCylinder(
        .{ .center = .fromArray(.{ 1, 2, 3 }), .radius = 2, .half_height = 0 },
        .fromArray(.{ 0.1, 0.2, 0.3, 0.4 }),
        .fromArray(.{ 0.5, 0.6, 0.7, 0.8 }),
        10,
    );
    shapes.render(&triangles, &lines, .fromArray(.{ 3, 4, 3 }));

    try testing.expectEqual(Shapes.circle_segments + 1, triangles.vertices.items.len);
    try testing.expectEqual(3 * Shapes.circle_segments, triangles.indices.items.len);
    for (triangles.vertices.items[0..(triangles.vertices.items.len - 1)]) |*vertex| {
        try testing.expectApproxEqAbs(2, vertex.position.distanceTo(.fromArray(.{ 1, 2, 3 })), 0.0001);
        try testing.expectEqual(3, vertex.position.z());
        try testing.expectEqual(sdk.math.Vec4.fromArray(.{ 0.1, 0.2, 0.3, 0.4 }), vertex.color);
    }
    const center_vertex = &triangles.vertices.items[triangles.vertices.items.len - 1];
    try testing.expectEqual(sdk.math.Vec3.fromArray(.{ 1, 2, 3 }), center_vertex.position);
    try testing.expectEqual(sdk.math.Vec4.fromArray(.{ 0.1, 0.2, 0.3, 0.4 }), center_vertex.color);

    try testing.expectEqual(Shapes.circle_segments, lines.list.items.len);
    for (lines.list.items) |*line| {
        try testing.expectApproxEqAbs(2, line.geometry.point_1.distanceTo(.fromArray(.{ 1, 2, 3 })), 0.0001);
        try testing.expectApproxEqAbs(2, line.geometry.point_2.distanceTo(.fromArray(.{ 1, 2, 3 })), 0.0001);
        try testing.expectEqual(3, line.geometry.point_1.z());
        try testing.expectEqual(3, line.geometry.point_2.z());
        try testing.expectEqual(sdk.math.Vec4.fromArray(.{ 0.5, 0.6, 0.7, 0.8 }), line.color);
        try testing.expectEqual(10, line.thickness);
        try testing.expectEqual(1, line.depth_factor);
    }
}

test "should render box correctly" {
    var triangles = MockTriangles.init(testing.allocator);
    defer triangles.deinit();
    var lines = MockLines.init(testing.allocator);
    defer lines.deinit();
    var shapes = Shapes.init(testing.allocator);
    defer shapes.deinit();

    shapes.addBox(
        .{ .center = .fromArray(.{ 1, 2, 3 }), .half_size = .fromArray(.{ 4, 1, 2 }), .rotation = 0.5 * std.math.pi },
        .fromArray(.{ 0.1, 0.2, 0.3, 0.4 }),
        .fromArray(.{ 0.5, 0.6, 0.7, 0.8 }),
        10,
    );
    shapes.render(&triangles, &lines, .zero);

    try testing.expectEqual(8, triangles.vertices.items.len);
    try testing.expectEqual(3 * 12, triangles.indices.items.len);
    for (triangles.vertices.items) |*vertex| {
        // Rotated by a quarter turn, the box spans 1 along x and 4 along y around the center.
        try testing.expectApproxEqAbs(1, @abs(vertex.position.x() - 1), 0.0001);
        try testing.expectApproxEqAbs(4, @abs(vertex.position.y() - 2), 0.0001);
        try testing.expectApproxEqAbs(2, @abs(vertex.position.z() - 3), 0.0001);
        try testing.expectEqual(sdk.math.Vec4.fromArray(.{ 0.1, 0.2, 0.3, 0.4 }), vertex.color);
    }
    var face_area: f32 = 0;
    var index: usize = 0;
    while (index < triangles.indices.items.len) : (index += 3) {
        const a = triangles.vertices.items[triangles.indices.items[index]].position;
        const b = triangles.vertices.items[triangles.indices.items[index + 1]].position;
        const c = triangles.vertices.items[triangles.indices.items[index + 2]].position;
        face_area += 0.5 * b.subtract(a).cross(c.subtract(a)).length();
    }
    try testing.expectApproxEqAbs(2 * ((2 * 8) + (2 * 4) + (8 * 4)), face_area, 0.001);

    try testing.expectEqual(12, lines.list.items.len);
    var edge_length: f32 = 0;
    for (lines.list.items) |*line| {
        edge_length += line.geometry.point_1.distanceTo(line.geometry.point_2);
        try testing.expectEqual(sdk.math.Vec4.fromArray(.{ 0.5, 0.6, 0.7, 0.8 }), line.color);
        try testing.expectEqual(10, line.thickness);
        try testing.expectEqual(1, line.depth_factor);
    }
    try testing.expectApproxEqAbs(4 * (8 + 2 + 4), edge_length, 0.001);
}

test "should render swept cylinder correctly" {
    // Projected area of a closed convex surface without overlaps is double the area of its shadow.
    const findProjectedAreas = struct {
        fn call(triangles: *const MockTriangles) sdk.math.Vec3 {
            var areas = sdk.math.Vec3.zero;
            var index: usize = 0;
            while (index < triangles.indices.items.len) : (index += 3) {
                const a = triangles.vertices.items[triangles.indices.items[index]].position;
                const b = triangles.vertices.items[triangles.indices.items[index + 1]].position;
                const c = triangles.vertices.items[triangles.indices.items[index + 2]].position;
                const cross = b.subtract(a).cross(c.subtract(a));
                const area = sdk.math.Vec3.fromArray(.{ @abs(cross.x()), @abs(cross.y()), @abs(cross.z()) });
                areas = areas.add(area.scale(0.5));
            }
            return areas;
        }
    }.call;
    const n: f32 = @floatFromInt(Shapes.circle_segments);
    const polygon_area = 0.5 * n * std.math.sin(2 * std.math.pi / n);
    const Case = struct {
        line: sdk.math.LineSegment3,
        shadow_areas: sdk.math.Vec3,
    };
    const cases = [_]Case{
        .{
            .line = .{ .point_1 = .fromArray(.{ 0, 0, 0 }), .point_2 = .fromArray(.{ 4, 0, 0 }) },
            .shadow_areas = .fromArray(.{ 2, 6, polygon_area + 8 }),
        },
        .{
            .line = .{ .point_1 = .fromArray(.{ 1, 2, 3 }), .point_2 = .fromArray(.{ 5, 2, 5 }) },
            .shadow_areas = .fromArray(.{ 6, 10, polygon_area + 8 }),
        },
        .{
            .line = .{ .point_1 = .fromArray(.{ 5, 2, 5 }), .point_2 = .fromArray(.{ 1, 2, 3 }) },
            .shadow_areas = .fromArray(.{ 6, 10, polygon_area + 8 }),
        },
        .{
            .line = .{ .point_1 = .fromArray(.{ 1, 2, 3 }), .point_2 = .fromArray(.{ 1, 2, 6 }) },
            .shadow_areas = .fromArray(.{ 8, 8, polygon_area }),
        },
        .{
            .line = .{ .point_1 = .fromArray(.{ 1, 2, 3 }), .point_2 = .fromArray(.{ 1, 2, 3 }) },
            .shadow_areas = .fromArray(.{ 2, 2, polygon_area }),
        },
    };
    for (cases) |case| {
        var triangles = MockTriangles.init(testing.allocator);
        defer triangles.deinit();
        var lines = MockLines.init(testing.allocator);
        defer lines.deinit();
        var shapes = Shapes.init(testing.allocator);
        defer shapes.deinit();

        shapes.addSweptCylinder(
            .{ .line = case.line, .radius = 1, .half_height = 0.5 },
            .fromArray(.{ 0.1, 0.2, 0.3, 0.4 }),
            .fromArray(.{ 0.5, 0.6, 0.7, 0.8 }),
            10,
        );
        shapes.render(&triangles, &lines, .fromArray(.{ 3, 20, 4 }));

        try testing.expectEqual(4 * Shapes.circle_segments + 2, triangles.vertices.items.len);
        for (triangles.vertices.items) |*vertex| {
            try testing.expectEqual(sdk.math.Vec4.fromArray(.{ 0.1, 0.2, 0.3, 0.4 }), vertex.color);
        }
        const areas = findProjectedAreas(&triangles);
        try testing.expectApproxEqAbs(2 * case.shadow_areas.x(), areas.x(), 0.0001);
        try testing.expectApproxEqAbs(2 * case.shadow_areas.y(), areas.y(), 0.0001);
        try testing.expectApproxEqAbs(2 * case.shadow_areas.z(), areas.z(), 0.0001);
    }
}

test "should render swept cylinder outline correctly" {
    // Plane going through the camera and a silhouette line touches the shape without cutting through it.
    const expectSilhouette = struct {
        fn call(line: sdk.math.LineSegment3, camera: sdk.math.Vec3, triangles: *const MockTriangles) !void {
            const normal = line.point_1.subtract(camera).cross(line.point_2.subtract(camera)).normalize();
            var min = std.math.inf(f32);
            var max = -std.math.inf(f32);
            for (triangles.vertices.items) |*vertex| {
                const distance = normal.dot(vertex.position.subtract(camera));
                min = @min(min, distance);
                max = @max(max, distance);
            }
            try testing.expect(min >= -0.0001 or max <= 0.0001);
            try testing.expectApproxEqAbs(0, @min(@abs(min), @abs(max)), 0.01);
        }
    }.call;
    const n: f32 = @floatFromInt(Shapes.circle_segments);
    const polygon_perimeter = 2 * n * std.math.sin(std.math.pi / n);
    const Case = struct {
        line: sdk.math.LineSegment3,
        camera: sdk.math.Vec3,
        crease_count: usize,
        crease_length: f32,
        silhouette_count: usize,
    };
    const same_height = sdk.math.LineSegment3{ .point_1 = .fromArray(.{ 0, 0, 0 }), .point_2 = .fromArray(.{ 4, 0, 0 }) };
    const different_height = sdk.math.LineSegment3{ .point_1 = .fromArray(.{ 0, 0, 0 }), .point_2 = .fromArray(.{ 4, 0, 2 }) };
    const reversed = sdk.math.LineSegment3{ .point_1 = .fromArray(.{ 4, 0, 2 }), .point_2 = .fromArray(.{ 0, 0, 0 }) };
    const cases = [_]Case{
        .{
            .line = same_height,
            .camera = .fromArray(.{ 2, 0, 20 }),
            .crease_count = 2 * Shapes.circle_segments + 4,
            .crease_length = (2 * polygon_perimeter) + (4 * 4),
            .silhouette_count = 0,
        },
        .{
            .line = same_height,
            .camera = .fromArray(.{ 2, 20, 0 }),
            .crease_count = 2 * Shapes.circle_segments + 4,
            .crease_length = (2 * polygon_perimeter) + (4 * 4),
            .silhouette_count = 2,
        },
        .{
            .line = different_height,
            .camera = .fromArray(.{ 2, 0, 100 }),
            .crease_count = 3 * Shapes.circle_segments + 4,
            .crease_length = (3 * polygon_perimeter) + (4 * std.math.sqrt(20.0)),
            .silhouette_count = 2,
        },
        .{
            .line = different_height,
            .camera = .fromArray(.{ 2, 0, -100 }),
            .crease_count = 3 * Shapes.circle_segments + 4,
            .crease_length = (3 * polygon_perimeter) + (4 * std.math.sqrt(20.0)),
            .silhouette_count = 2,
        },
        .{
            .line = different_height,
            .camera = .fromArray(.{ 2, 20, 1 }),
            .crease_count = 3 * Shapes.circle_segments + 4,
            .crease_length = (3 * polygon_perimeter) + (4 * std.math.sqrt(20.0)),
            .silhouette_count = 4,
        },
        .{
            .line = reversed,
            .camera = .fromArray(.{ 2, 20, 1 }),
            .crease_count = 3 * Shapes.circle_segments + 4,
            .crease_length = (3 * polygon_perimeter) + (4 * std.math.sqrt(20.0)),
            .silhouette_count = 4,
        },
        .{
            .line = different_height,
            .camera = .fromArray(.{ 2, 0, 1 }),
            .crease_count = 3 * Shapes.circle_segments + 4,
            .crease_length = (3 * polygon_perimeter) + (4 * std.math.sqrt(20.0)),
            .silhouette_count = 0,
        },
    };
    for (cases) |case| {
        var triangles = MockTriangles.init(testing.allocator);
        defer triangles.deinit();
        var lines = MockLines.init(testing.allocator);
        defer lines.deinit();
        var shapes = Shapes.init(testing.allocator);
        defer shapes.deinit();

        shapes.addSweptCylinder(
            .{ .line = case.line, .radius = 1, .half_height = 0.5 },
            .fromArray(.{ 0.1, 0.2, 0.3, 0.4 }),
            .fromArray(.{ 0.5, 0.6, 0.7, 0.8 }),
            10,
        );
        shapes.render(&triangles, &lines, case.camera);

        try testing.expectEqual(case.crease_count + case.silhouette_count, lines.list.items.len);
        for (lines.list.items) |*line| {
            try testing.expectEqual(sdk.math.Vec4.fromArray(.{ 0.5, 0.6, 0.7, 0.8 }), line.color);
            try testing.expectEqual(10, line.thickness);
            try testing.expectEqual(1, line.depth_factor);
        }
        var crease_length: f32 = 0;
        for (lines.list.items[0..case.crease_count]) |*line| {
            crease_length += line.geometry.point_1.distanceTo(line.geometry.point_2);
        }
        try testing.expectApproxEqAbs(case.crease_length, crease_length, 0.001);
        for (lines.list.items[case.crease_count..]) |*line| {
            try expectSilhouette(line.geometry, case.camera, &triangles);
        }
    }
}

test "should render swept cylinder outline as cylinder outline when ends are stacked vertically" {
    var triangles = MockTriangles.init(testing.allocator);
    defer triangles.deinit();
    var lines = MockLines.init(testing.allocator);
    defer lines.deinit();
    var shapes = Shapes.init(testing.allocator);
    defer shapes.deinit();

    shapes.addSweptCylinder(
        .{
            .line = .{ .point_1 = .fromArray(.{ 1, 2, 6 }), .point_2 = .fromArray(.{ 1, 2, 3 }) },
            .radius = 2,
            .half_height = 0.5,
        },
        .fromArray(.{ 0.1, 0.2, 0.3, 0.4 }),
        .fromArray(.{ 0.5, 0.6, 0.7, 0.8 }),
        10,
    );
    shapes.render(&triangles, &lines, .fromArray(.{ 3, 4, 3 }));

    try testing.expectEqual(2 * Shapes.circle_segments + 2, lines.list.items.len);
    for (lines.list.items[0..2]) |*line| {
        try testing.expectApproxEqAbs(2, line.geometry.point_1.distanceTo(.fromArray(.{ 1, 2, 6.5 })), 0.0001);
        try testing.expectApproxEqAbs(2, line.geometry.point_2.distanceTo(.fromArray(.{ 1, 2, 2.5 })), 0.0001);
        try testing.expectApproxEqAbs(2, line.geometry.point_1.distanceTo(.fromArray(.{ 3, 4, 6.5 })), 0.0001);
        try testing.expectApproxEqAbs(2, line.geometry.point_2.distanceTo(.fromArray(.{ 3, 4, 2.5 })), 0.0001);
    }
    for (lines.list.items[2..]) |*line| {
        try testing.expectApproxEqAbs(2, @min(
            line.geometry.point_1.distanceTo(.fromArray(.{ 1, 2, 6.5 })),
            line.geometry.point_1.distanceTo(.fromArray(.{ 1, 2, 2.5 })),
        ), 0.0001);
        try testing.expectApproxEqAbs(2, @min(
            line.geometry.point_2.distanceTo(.fromArray(.{ 1, 2, 6.5 })),
            line.geometry.point_2.distanceTo(.fromArray(.{ 1, 2, 2.5 })),
        ), 0.0001);
    }
}

test "should render swept cylinder walls tangent to both ends" {
    const lines_to_test = [_]sdk.math.LineSegment3{
        .{ .point_1 = .fromArray(.{ 1, 2, 3 }), .point_2 = .fromArray(.{ 4, 6, 3 }) },
        .{ .point_1 = .fromArray(.{ 1, 2, 3 }), .point_2 = .fromArray(.{ -2, 6, 5 }) },
    };
    for (lines_to_test) |line| {
        var triangles = MockTriangles.init(testing.allocator);
        defer triangles.deinit();
        var lines = MockLines.init(testing.allocator);
        defer lines.deinit();
        var shapes = Shapes.init(testing.allocator);
        defer shapes.deinit();

        shapes.addSweptCylinder(
            .{ .line = line, .radius = 1, .half_height = 0.5 },
            .fromArray(.{ 0.1, 0.2, 0.3, 0.4 }),
            .fromArray(.{ 0.5, 0.6, 0.7, 0.8 }),
            10,
        );
        // Camera inside the shape produces no silhouettes, which would also be parallel to the line.
        const camera = line.point_1.add(line.point_2).scale(0.5);
        shapes.render(&triangles, &lines, camera);

        const direction = line.point_2.subtract(line.point_1).swizzle("xy").normalize();
        var wall_count: usize = 0;
        for (lines.list.items) |*item| {
            const offset_1 = item.geometry.point_1.subtract(line.point_1);
            const offset_2 = item.geometry.point_2.subtract(line.point_2);
            if (!offset_1.equals(offset_2, 0.0001)) {
                continue;
            }
            wall_count += 1;
            try testing.expectApproxEqAbs(0, offset_1.swizzle("xy").dot(direction), 0.0001);
            try testing.expectApproxEqAbs(1, offset_1.swizzle("xy").length(), 0.0001);
        }
        try testing.expectEqual(4, wall_count);
    }
}
