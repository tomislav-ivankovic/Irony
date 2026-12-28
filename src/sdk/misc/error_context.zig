const std = @import("std");
const builtin = @import("builtin");
const math = @import("../math/root.zig");
const misc = @import("root.zig");

pub const ErrorContextConfig = struct {
    buffer_size: usize = 4096,
    max_items: usize = 64,
};

pub const ErrorContextMessage = union(enum) {
    compile_time: []const u8,
    runtime: ErrorContextBufferRegion,

    const Self = @This();

    pub fn toSlice(self: *const Self, buffer: []const u8) []const u8 {
        return switch (self.*) {
            .compile_time => |message| message,
            .runtime => |*region| region.toSlice(buffer),
        };
    }
};

pub const ErrorContextBufferRegion = struct {
    start: usize,
    len: usize,

    const Self = @This();

    pub fn fromSlice(buffer: []const u8, slice: []const u8) Self {
        return .{ .start = @intFromPtr(slice.ptr) - @intFromPtr(buffer.ptr), .len = slice.len };
    }

    pub fn toSlice(self: *const Self, buffer: []const u8) []const u8 {
        return buffer[self.start..][0..self.len];
    }
};

pub const ErrorContextItem = struct {
    message: ErrorContextMessage,

    const Self = @This();

    pub fn getBufferRegion(self: *const Self) ?ErrorContextBufferRegion {
        return switch (self.message) {
            .compile_time => null,
            .runtime => |region| region,
        };
    }
};

pub fn ErrorContext(comptime config: ErrorContextConfig) type {
    return struct {
        items: misc.CircularBuffer(config.max_items, ErrorContextItem) = .{},
        buffer: [config.buffer_size]u8 = undefined,

        const Self = @This();

        pub inline fn new(self: *Self, comptime fmt: []const u8, args: anytype) void {
            self.clear();
            @call(.always_inline, append, .{ self, fmt, args });
        }

        pub inline fn append(self: *Self, comptime fmt: []const u8, args: anytype) void {
            if (@typeInfo(@TypeOf(.{args})).@"struct".field_attrs[0].@"comptime") {
                self.comptimeAppend(fmt, args);
            } else {
                self.runtimeAppend(fmt, args);
            }
        }

        inline fn comptimeAppend(
            self: *Self,
            comptime fmt: []const u8,
            comptime args: anytype,
        ) void {
            const message = comptime std.fmt.comptimePrint(fmt, args);
            self.addItem(.{ .message = .{ .compile_time = message } });
        }

        const Print = *const fn (buffer: []u8, args: *const anyopaque) std.mem.PrintError![]u8;

        fn runtimeAppend(self: *Self, comptime fmt: []const u8, args: anytype) void {
            const print = struct {
                fn call(buffer: []u8, args_pointer: *const anyopaque) std.mem.PrintError![]u8 {
                    const typed_args_pointer: *const @TypeOf(args) = @ptrCast(@alignCast(args_pointer));
                    return std.mem.print(buffer, fmt, typed_args_pointer.*);
                }
            }.call;
            self.runtimeAppendOpaque(print, &args);
        }

        fn runtimeAppendOpaque(self: *Self, print: Print, args: *const anyopaque) void {
            var last_buffer_region: ?ErrorContextBufferRegion = null;
            var index = self.items.len;
            while (index > 0 and last_buffer_region == null) {
                index -= 1;
                const item = self.items.get(index) catch unreachable;
                last_buffer_region = item.getBufferRegion();
            }
            if (last_buffer_region) |region| {
                const start_index = region.start + region.len;
                if (self.addRuntimeItem(self.buffer[start_index..], print, args) catch null) |_| {
                    return;
                }
            }
            self.addRuntimeItem(&self.buffer, print, args) catch {
                if (!builtin.is_test) {
                    std.log.err("Failed to add item to error context. Error message is larger than the buffer.", .{});
                }
            };
        }

        fn addRuntimeItem(self: *Self, write_region: []u8, print: Print, args: *const anyopaque) !void {
            const message = print(write_region, args) catch |err| {
                self.clearBufferRegion(write_region);
                return err;
            };
            if (message.len == 0) {
                self.addItem(.{ .message = .{ .compile_time = "" } });
                return;
            }
            self.clearBufferRegion(message);
            self.addItem(.{ .message = .{ .runtime = .fromSlice(&self.buffer, message) } });
        }

        fn addItem(self: *Self, item: ErrorContextItem) void {
            const removed_item = self.items.addToBack(item);
            if (removed_item != null and !builtin.is_test) {
                std.log.warn("Discarded the earliest item from the error context because max items was exceeded.", .{});
            }
        }

        fn clearBufferRegion(self: *Self, region: []const u8) void {
            var elements_to_remove: usize = 0;
            for (0..self.items.len) |index| {
                const item = self.items.get(index) catch unreachable;
                const item_region = item.getBufferRegion() orelse continue;
                if (math.doSlicesIntersect(u8, item_region.toSlice(&self.buffer), region)) {
                    elements_to_remove = index + 1;
                } else {
                    break;
                }
            }
            for (0..elements_to_remove) |_| {
                _ = self.items.removeFirst() catch unreachable;
                if (!builtin.is_test) {
                    std.log.warn("Discarded the earliest item from the error context because buffer was full.", .{});
                }
            }
        }

        pub fn clear(self: *Self) void {
            self.items.clear();
        }

        pub fn save(self: *const Self) Self {
            return self.*;
        }

        pub fn restore(self: *Self, snapshot: *const Self) void {
            self.* = snapshot.*;
        }

        pub fn logError(self: *const Self, err: anyerror) void {
            if (self.items.getLast() catch null) |last_item| {
                const message = last_item.message.toSlice(&self.buffer);
                std.log.err("{s} [{}]\nCausation chain:\n{f}", .{ message, err, self });
            } else {
                std.log.err("No items inside the error context. [{}]", .{err});
            }
        }

        pub fn logWarning(self: *const Self, err: anyerror) void {
            if (self.items.getLast() catch null) |last_item| {
                const message = last_item.message.toSlice(&self.buffer);
                std.log.warn("{s} [{}]\nCausation chain:\n{f}", .{ message, err, self });
            } else {
                std.log.warn("No items inside the error context. [{}]", .{err});
            }
        }

        pub fn format(self: Self, writer: *std.Io.Writer) std.Io.Writer.Error!void {
            if (self.items.len == 0) {
                try writer.writeAll("No items inside the error context.");
                return;
            }
            for (1..(self.items.len + 1)) |ordinal_number| {
                const item = self.items.get(self.items.len - ordinal_number) catch unreachable;
                try writer.print("{}) {s}\n", .{ ordinal_number, item.message.toSlice(&self.buffer) });
            }
        }
    };
}

const testing = std.testing;

test "should correctly format error message" {
    var context = ErrorContext(.{
        .buffer_size = 4096,
        .max_items = 64,
    }){};

    context.new("Error 1.", .{});
    context.append("Error 2 with context: {}", .{123});
    const message_1 = try testing.allocator.print("{f}", .{context});
    defer testing.allocator.free(message_1);
    try testing.expectEqualStrings("1) Error 2 with context: 123\n2) Error 1.\n", message_1);

    context.new("Error 3 with context: {}", .{456});
    context.append("Error 4.", .{});
    const message_2 = try testing.allocator.print("{f}", .{context});
    defer testing.allocator.free(message_2);
    try testing.expectEqualStrings("1) Error 4.\n2) Error 3 with context: 456\n", message_2);

    context.clear();
    const message_3 = try testing.allocator.print("{f}", .{context});
    defer testing.allocator.free(message_3);
    try testing.expectEqualStrings("No items inside the error context.", message_3);
}

test "restore should bring back the state captured by save" {
    var context = ErrorContext(.{
        .buffer_size = 32,
        .max_items = 64,
    }){};
    var number: i32 = 0;

    number = 1;
    context.new("Error: {}", .{number});
    context.append("Comptime error.", .{});
    number = 2;
    context.append("Error: {}", .{number});
    const saved = context.save();

    number = 3;
    context.new("Error: {}", .{number});
    number = 4;
    context.append("Error: {}", .{number});
    number = 5;
    context.append("Error: {}", .{number});
    context.restore(&saved);

    const message = try testing.allocator.print("{f}", .{context});
    defer testing.allocator.free(message);
    try testing.expectEqualStrings("1) Error: 2\n2) Comptime error.\n3) Error: 1\n", message);
}

test "restore should bring back the state captured by save after the snapshot was moved to another context" {
    const Context = ErrorContext(.{
        .buffer_size = 32,
        .max_items = 64,
    });
    var number: i32 = 0;
    var source = Context{};

    number = 1;
    source.new("Error: {}", .{number});
    source.append("Comptime error.", .{});
    number = 2;
    source.append("Error: {}", .{number});
    const saved = source.save();
    var moved = saved;

    number = 3;
    source.new("Error: {}", .{number});
    number = 4;
    source.append("Error: {}", .{number});
    var destination = Context{};
    destination.restore(&moved);

    const message = try testing.allocator.print("{f}", .{destination});
    defer testing.allocator.free(message);
    try testing.expectEqualStrings("1) Error: 2\n2) Comptime error.\n3) Error: 1\n", message);
}

test "should format empty runtime message" {
    var context = ErrorContext(.{
        .buffer_size = 32,
        .max_items = 64,
    }){};
    var number: i32 = 0;
    var empty: []const u8 = "";
    _ = &empty;

    number = 1;
    context.new("Error: {}", .{number});
    context.append("{s}", .{empty});
    number = 2;
    context.append("Error: {}", .{number});

    const message = try testing.allocator.print("{f}", .{context});
    defer testing.allocator.free(message);
    try testing.expectEqualStrings("1) Error: 2\n2) \n3) Error: 1\n", message);
}

test "should discard items overwritten after an empty runtime message when exceeding buffer size" {
    var context = ErrorContext(.{
        .buffer_size = 16,
        .max_items = 64,
    }){};
    var number: i32 = 0;
    var empty: []const u8 = "";
    _ = &empty;

    context.new("{s}", .{empty});
    number = 1;
    context.append("Error: {}", .{number});
    number = 22;
    context.append("Error: {}", .{number});

    const message = try testing.allocator.print("{f}", .{context});
    defer testing.allocator.free(message);
    try testing.expectEqualStrings("1) Error: 22\n", message);
}

test "should discard earliest items when exceeding max items" {
    var context = ErrorContext(.{
        .buffer_size = 4096,
        .max_items = 2,
    }){};

    context.new("Error: {}", .{1});
    context.append("Error: {}", .{2});
    const message_1 = try testing.allocator.print("{f}", .{context});
    defer testing.allocator.free(message_1);
    try testing.expectEqualStrings("1) Error: 2\n2) Error: 1\n", message_1);

    context.append("Error: {}", .{3});
    const message_2 = try testing.allocator.print("{f}", .{context});
    defer testing.allocator.free(message_2);
    try testing.expectEqualStrings("1) Error: 3\n2) Error: 2\n", message_2);

    context.append("Error: {}", .{4});
    const message_3 = try testing.allocator.print("{f}", .{context});
    defer testing.allocator.free(message_3);
    try testing.expectEqualStrings("1) Error: 4\n2) Error: 3\n", message_3);
}

test "should discard earliest items when exceeding buffer size" {
    var context = ErrorContext(.{
        .buffer_size = 16,
        .max_items = 64,
    }){};
    var number: i32 = 0;

    number = 1;
    context.new("Error: {}", .{number});
    number = 2;
    context.append("Error: {}", .{number});
    const message_1 = try testing.allocator.print("{f}", .{context});
    defer testing.allocator.free(message_1);
    try testing.expectEqualStrings("1) Error: 2\n2) Error: 1\n", message_1);

    number = 3;
    context.append("Error: {}", .{number});
    const message_2 = try testing.allocator.print("{f}", .{context});
    defer testing.allocator.free(message_2);
    try testing.expectEqualStrings("1) Error: 3\n2) Error: 2\n", message_2);

    number = 123;
    context.append("Error: {}", .{number});
    const message_3 = try testing.allocator.print("{f}", .{context});
    defer testing.allocator.free(message_3);
    try testing.expectEqualStrings("1) Error: 123\n", message_3);
}

test "should discard all items when message is larger than the buffer" {
    var context = ErrorContext(.{
        .buffer_size = 16,
        .max_items = 64,
    }){};
    var number: i32 = 0;

    number = 1;
    context.new("Error: {}", .{number});
    number = 2;
    context.append("Error: {}", .{number});
    const message_1 = try testing.allocator.print("{f}", .{context});
    defer testing.allocator.free(message_1);
    try testing.expectEqualStrings("1) Error: 2\n2) Error: 1\n", message_1);

    number = 1234567890;
    context.append("Error: {}", .{number});
    const message_2 = try testing.allocator.print("{f}", .{context});
    defer testing.allocator.free(message_2);
    try testing.expectEqualStrings("No items inside the error context.", message_2);
}
