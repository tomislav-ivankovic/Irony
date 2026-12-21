const std = @import("std");
const os = @import("../os/root.zig");

// MSVC: std::vector<Element>
pub fn CppVector(comptime Element: type) type {
    return extern struct {
        begin: usize,
        end: usize,
        capacity_end: usize,

        const Self = @This();
        pub const Child = Element;
        pub const empty = Self{ .begin = 0, .end = 0, .capacity_end = 0 };

        pub fn fromSlice(slice: []const Element) Self {
            const begin = @intFromPtr(slice.ptr);
            const end = begin + slice.len * @sizeOf(Element);
            return .{ .begin = begin, .end = end, .capacity_end = end };
        }

        pub fn toConstSlice(self: *const Self) ?[]const Element {
            const len = self.getLen() orelse return null;
            if (len == 0) {
                return &.{};
            }
            if (!os.isMemoryReadable(self.begin, len * @sizeOf(Element))) {
                return null;
            }
            const pointer: [*]const Element = @ptrFromInt(self.begin);
            return pointer[0..len];
        }

        pub fn toMutableSlice(self: *const Self) ?[]Element {
            const len = self.getLen() orelse return null;
            if (len == 0) {
                return &.{};
            }
            if (!os.isMemoryWriteable(self.begin, len * @sizeOf(Element))) {
                return null;
            }
            const pointer: [*]Element = @ptrFromInt(self.begin);
            return pointer[0..len];
        }

        fn getLen(self: *const Self) ?usize {
            if (self.begin == 0 and self.end == 0) {
                return 0;
            }
            if (self.end < self.begin or self.begin % @alignOf(Element) != 0) {
                return null;
            }
            const size = self.end - self.begin;
            if (size % @sizeOf(Element) != 0) {
                return null;
            }
            return size / @sizeOf(Element);
        }
    };
}

const testing = std.testing;

test "should have the size of three pointers" {
    try testing.expectEqual(3 * @sizeOf(usize), @sizeOf(CppVector(u32)));
}

test "toConstSlice should return the elements" {
    const elements = [_]u32{ 1, 2, 3 };
    const vector = CppVector(u32).fromSlice(&elements);
    try testing.expectEqualSlices(u32, &.{ 1, 2, 3 }, vector.toConstSlice() orelse return error.TestUnexpectedResult);
}

test "toConstSlice should return an empty slice for an empty vector" {
    const vector = CppVector(u32).empty;
    try testing.expectEqual(0, (vector.toConstSlice() orelse return error.TestUnexpectedResult).len);
}

test "toConstSlice should return null when end is before begin" {
    const vector = CppVector(u32){ .begin = 0x1000, .end = 0x0FFC, .capacity_end = 0x1000 };
    try testing.expectEqual(null, vector.toConstSlice());
}

test "toConstSlice should return null when the size is not a multiple of the element size" {
    const elements = [_]u32{ 1, 2 };
    var vector = CppVector(u32).fromSlice(&elements);
    vector.end -= 1;
    try testing.expectEqual(null, vector.toConstSlice());
}

test "toConstSlice should return null when begin is misaligned" {
    const elements = [_]u32{ 1, 2 };
    var vector = CppVector(u32).fromSlice(&elements);
    vector.begin += 1;
    vector.end += 1;
    try testing.expectEqual(null, vector.toConstSlice());
}

test "toConstSlice should return null when memory is not readable" {
    const vector = CppVector(u32){
        .begin = std.math.maxInt(usize) - 7,
        .end = std.math.maxInt(usize) - 3,
        .capacity_end = std.math.maxInt(usize) - 3,
    };
    try testing.expectEqual(null, vector.toConstSlice());
}

test "toMutableSlice should return writeable elements" {
    var elements = [_]u32{ 1, 2 };
    const vector = CppVector(u32).fromSlice(&elements);
    const slice = vector.toMutableSlice() orelse return error.TestUnexpectedResult;
    slice[1] = 5;
    try testing.expectEqual(5, elements[1]);
}

test "toMutableSlice should return null when memory is only readable" {
    const elements = [_]u32{ 1, 2 };
    const vector = CppVector(u32).fromSlice(&elements);
    try testing.expectEqual(null, vector.toMutableSlice());
}
