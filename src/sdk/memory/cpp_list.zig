const std = @import("std");
const Pointer = @import("pointer.zig").Pointer;

// MSVC: std::list<Element>
pub fn CppList(comptime Element: type) type {
    return extern struct {
        head: usize,
        len: usize,

        const Self = @This();
        pub const Child = Element;
        pub const empty = Self{ .head = 0, .len = 0 };

        pub const Node = extern struct {
            next: usize,
            previous: usize,
            value: Element,
        };

        pub fn iterator(self: *const Self) Iterator {
            return .{ .head = self.head, .current = self.head, .remaining = self.len };
        }

        pub const Iterator = struct {
            head: usize,
            current: usize,
            remaining: usize,

            pub fn next(self: *Iterator) ?*const Element {
                if (self.remaining == 0) {
                    return null;
                }
                const current = Pointer(Node){ .address = self.current };
                const current_node = current.toConstPointer() orelse return null;
                if (current_node.next == self.head) {
                    return null;
                }
                const next_pointer = Pointer(Node){ .address = current_node.next };
                const next_node = next_pointer.toConstPointer() orelse return null;
                self.current = current_node.next;
                self.remaining -= 1;
                return &next_node.value;
            }
        };
    };
}

const testing = std.testing;

test "iterator should return the elements in order" {
    const List = CppList(u32);
    var head = List.Node{ .next = 0, .previous = 0, .value = 0 };
    var first = List.Node{ .next = 0, .previous = 0, .value = 1 };
    var second = List.Node{ .next = 0, .previous = 0, .value = 2 };
    head.next = @intFromPtr(&first);
    first.next = @intFromPtr(&second);
    second.next = @intFromPtr(&head);
    const list = List{ .head = @intFromPtr(&head), .len = 2 };

    var iterator = list.iterator();
    try testing.expectEqual(1, (iterator.next() orelse return error.TestUnexpectedResult).*);
    try testing.expectEqual(2, (iterator.next() orelse return error.TestUnexpectedResult).*);
    try testing.expectEqual(null, iterator.next());
}

test "iterator should return nothing for an empty list" {
    var iterator = CppList(u32).empty.iterator();
    try testing.expectEqual(null, iterator.next());
}

test "iterator should stop after len elements when the sentinel is never reached" {
    const List = CppList(u32);
    var head = List.Node{ .next = 0, .previous = 0, .value = 0 };
    var looping = List.Node{ .next = 0, .previous = 0, .value = 1 };
    head.next = @intFromPtr(&looping);
    looping.next = @intFromPtr(&looping);
    const list = List{ .head = @intFromPtr(&head), .len = 3 };

    var iterator = list.iterator();
    for (0..3) |_| {
        try testing.expectEqual(1, (iterator.next() orelse return error.TestUnexpectedResult).*);
    }
    try testing.expectEqual(null, iterator.next());
}

test "iterator should stop at a node that is not readable" {
    const List = CppList(u32);
    var head = List.Node{ .next = std.math.maxInt(usize) - 7, .previous = 0, .value = 0 };
    const list = List{ .head = @intFromPtr(&head), .len = 1 };

    var iterator = list.iterator();
    try testing.expectEqual(null, iterator.next());
}
