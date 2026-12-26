const std = @import("std");
const misc = @import("root.zig");

pub const bounded_string_tag = opaque {};

pub fn BoundedString(comptime capacity: usize) type {
    return struct {
        buffer: [buffer_len]u8,
        len: Length,

        const Self = @This();
        pub const Child = u8;
        pub const Length = @Int(.unsigned, switch (capacity) {
            0 => 1,
            else => std.math.log2_int_ceil(usize, capacity + 1),
        });

        pub const max_len = capacity;
        pub const buffer_len = capacity + 1;
        pub const empty = Self{
            .buffer = @splat(0),
            .len = 0,
        };
        pub const tag = bounded_string_tag;

        pub fn fromArray(comptime array: anytype) Self {
            const coerced: [array.len]u8 = array;
            if (coerced.len > capacity) {
                @compileError(std.fmt.comptimePrint(
                    "The provided array with length {} is larger than capacity: {}",
                    .{ coerced.len, capacity },
                ));
            }
            if (!comptime std.unicode.utf8ValidateSlice(&coerced)) {
                @compileError("The provided array is not valid UTF-8.");
            }
            var buffer = Self.empty.buffer;
            @memcpy(buffer[0..coerced.len], &coerced);
            return .{ .buffer = buffer, .len = coerced.len };
        }

        pub fn fromSlice(slice: []const u8) !Self {
            std.debug.assert(std.unicode.utf8ValidateSlice(slice));
            if (slice.len > capacity) {
                misc.error_context.new(
                    "The provided slice with length {} is larger than capacity: {}",
                    .{ slice.len, capacity },
                );
                return error.NoSpaceLeft;
            }
            var buffer = Self.empty.buffer;
            @memcpy(buffer[0..slice.len], slice);
            return .{ .buffer = buffer, .len = @intCast(slice.len) };
        }

        pub fn fromSliceTrimmed(slice: []const u8) Self {
            std.debug.assert(std.unicode.utf8ValidateSlice(slice));
            var len = @min(slice.len, capacity);
            while (len > 0 and len < slice.len and isContinuationByte(slice[len])) {
                len -= 1;
            }
            var buffer = Self.empty.buffer;
            @memcpy(buffer[0..len], slice[0..len]);
            return .{ .buffer = buffer, .len = @intCast(len) };
        }

        pub fn fromUntrusted(slice: []const u8) Self {
            var self = Self.empty;
            var len: usize = 0;
            var index: usize = 0;
            while (index < slice.len) {
                const valid_len = getValidSequenceLen(slice[index..]);
                const sequence: []const u8 = if (valid_len) |sequence_len| block: {
                    break :block slice[index..][0..sequence_len];
                } else block: {
                    break :block &std.unicode.replacement_character_utf8;
                };
                if (len + sequence.len > capacity) {
                    break;
                }
                @memcpy(self.buffer[len..][0..sequence.len], sequence);
                len += sequence.len;
                index += valid_len orelse 1;
            }
            self.len = @intCast(len);
            return self;
        }

        pub fn asSlice(self: anytype) misc.SelfBasedSentinelSlice(@TypeOf(self), Self, u8, 0) {
            return self.buffer[0..self.len :0];
        }

        pub fn sanitize(self: *Self) void {
            const len: usize = @min(@as(usize, self.len), capacity);
            const buffer = self.buffer;
            self.* = fromUntrusted(buffer[0..len]);
        }

        fn isContinuationByte(byte: u8) bool {
            return byte & 0b11000000 == 0b10000000;
        }

        fn getValidSequenceLen(bytes: []const u8) ?usize {
            const sequence_len = std.unicode.utf8ByteSequenceLength(bytes[0]) catch return null;
            if (sequence_len > bytes.len) {
                return null;
            }
            if (!std.unicode.utf8ValidateSlice(bytes[0..sequence_len])) {
                return null;
            }
            return sequence_len;
        }
    };
}

const testing = std.testing;

test "empty should contain a buffer of zeros and have 0 length" {
    const string = BoundedString(3).empty;
    try testing.expectEqual([4]u8{ 0, 0, 0, 0 }, string.buffer);
    try testing.expectEqual(0, string.len);
}

test "fromArray should return a bounded string with bytes from provided array" {
    const string = BoundedString(4).fromArray("ab".*);
    try testing.expectEqual([5]u8{ 'a', 'b', 0, 0, 0 }, string.buffer);
    try testing.expectEqual(2, string.len);
}

test "fromSlice should return a bounded string with bytes from provided slice" {
    const string = try BoundedString(4).fromSlice("ab");
    try testing.expectEqual([5]u8{ 'a', 'b', 0, 0, 0 }, string.buffer);
    try testing.expectEqual(2, string.len);
}

test "fromSlice should error when slice length exceeds bounded string capacity" {
    try testing.expectError(error.NoSpaceLeft, BoundedString(2).fromSlice("abc"));
}

test "fromSliceTrimmed should return a bounded string with bytes from provided slice trimmed to capacity if exceeded" {
    const string_1 = BoundedString(4).fromSliceTrimmed("ab");
    try testing.expectEqual([5]u8{ 'a', 'b', 0, 0, 0 }, string_1.buffer);
    try testing.expectEqual(2, string_1.len);
    const string_2 = BoundedString(4).fromSliceTrimmed("abcdef");
    try testing.expectEqual([5]u8{ 'a', 'b', 'c', 'd', 0 }, string_2.buffer);
    try testing.expectEqual(4, string_2.len);
}

test "fromSliceTrimmed should not split multi byte characters when trimming" {
    try testing.expectEqualStrings("a", BoundedString(3).fromSliceTrimmed("a\xE6\x97\xA5").asSlice());
    try testing.expectEqualStrings("a\xE6\x97\xA5", BoundedString(4).fromSliceTrimmed("a\xE6\x97\xA5b").asSlice());
    try testing.expectEqualStrings("", BoundedString(3).fromSliceTrimmed("\xF0\x9F\x98\x80").asSlice());
}

test "fromUntrusted should keep valid UTF-8 unchanged" {
    const string = BoundedString(16).fromUntrusted("a\xC5\xBE\xE6\x97\xA5\xF0\x9F\x98\x80");
    try testing.expectEqualStrings("a\xC5\xBE\xE6\x97\xA5\xF0\x9F\x98\x80", string.asSlice());
}

test "fromUntrusted should replace every invalid byte with the replacement character" {
    try testing.expectEqualStrings("a\xEF\xBF\xBDb", BoundedString(16).fromUntrusted("a\xFFb").asSlice());
    try testing.expectEqualStrings("\xEF\xBF\xBD\xEF\xBF\xBD", BoundedString(16).fromUntrusted("\xE2\x82").asSlice());
    try testing.expectEqualStrings("\xEF\xBF\xBD\xEF\xBF\xBD", BoundedString(16).fromUntrusted("\xC0\xAF").asSlice());
    try testing.expectEqualStrings("\xEF\xBF\xBD\xEF\xBF\xBD\xEF\xBF\xBD", BoundedString(16).fromUntrusted("\xED\xA0\x80").asSlice());
}

test "fromUntrusted should trim to capacity without splitting characters" {
    try testing.expectEqualStrings("ab", BoundedString(4).fromUntrusted("ab\xFF").asSlice());
    try testing.expectEqualStrings("a", BoundedString(3).fromUntrusted("a\xE6\x97\xA5").asSlice());
    try testing.expectEqualStrings("abcd", BoundedString(4).fromUntrusted("abcdef").asSlice());
}

test "fromUntrusted should fill the buffer after length with zeros" {
    const string = BoundedString(8).fromUntrusted("a\xFF");
    try testing.expectEqual([9]u8{ 'a', 0xEF, 0xBF, 0xBD, 0, 0, 0, 0, 0 }, string.buffer);
    try testing.expectEqual(4, string.len);
}

test "asSlice should return slice that points to the string bytes inside the buffer" {
    const string = BoundedString(4).fromArray("ab".*);
    try testing.expectEqual(string.buffer[0..2 :0], string.asSlice());
}

test "sanitize should clamp length to capacity" {
    var string = BoundedString(4).fromArray("abcd".*);
    string.len = 7;
    string.sanitize();
    try testing.expectEqual(4, string.len);
    try testing.expectEqualStrings("abcd", string.asSlice());
}

test "sanitize should fill the buffer after length with zeros including the sentinel" {
    const String = BoundedString(4);
    var string = String{ .buffer = "abXYZ".*, .len = 2 };
    string.sanitize();
    try testing.expectEqual(String{ .buffer = .{ 'a', 'b', 0, 0, 0 }, .len = 2 }, string);
}

test "sanitize should replace invalid UTF-8 and trim to capacity without splitting characters" {
    const String = BoundedString(4);
    var string = String{ .buffer = .{ 'a', 'b', 0xFF, 'c', 0 }, .len = 4 };
    string.sanitize();
    try testing.expectEqual(String{ .buffer = .{ 'a', 'b', 0, 0, 0 }, .len = 2 }, string);
}
