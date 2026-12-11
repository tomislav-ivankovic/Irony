const std = @import("std");
const build_info = @import("build_info");
const sdk = @import("../../sdk/root.zig");
const game = @import("root.zig");

pub fn Snapshots(comptime game_id: build_info.Game, comptime capacity: usize) type {
    return struct {
        allocator: std.mem.Allocator,
        functions: Functions,
        ring_size: usize,
        snapshot_size: usize,
        ring: ?[]align(16) u8 = null,
        slots: [capacity]?Slot = @splat(null),
        save_count: u32 = 0,
        next_id: Id = 0,
        battle_generation: ?u64 = null,

        const Self = @This();
        pub const Id = u64;
        const Functions = struct {
            constructSnapshotRing: *const game.ConstructSnapshotRingFunction,
            constructSnapshot: *const game.ConstructSnapshotFunction,
            allocateSnapshotBuffers: *const game.AllocateSnapshotBuffersFunction,
            saveSnapshot: *const game.SaveSnapshotFunction(game_id),
            loadSnapshot: *const game.LoadSnapshotFunction,
            destructSnapshot: *const game.DestructSnapshotFunction,
        };
        const Slot = struct {
            memory: []align(16) u8,
            id: ?Id,
            save_number: u32,
        };
        const max_save_age: ?u32 = switch (game_id) {
            .t7 => null,
            .t8 => 32,
        };

        pub fn init(allocator: std.mem.Allocator, game_memory: *const game.Memory(game_id)) !Self {
            const functions = &game_memory.functions;
            const ring_size = game_memory.snapshot_ring_size orelse {
                sdk.misc.error_context.new("The snapshot ring size was not found.", .{});
                return error.SizeNotFound;
            };
            if (ring_size < @sizeOf(game.SnapshotRing)) {
                sdk.misc.error_context.new("Snapshot ring size {} is too small.", .{ring_size});
                return error.InvalidSize;
            }
            return .{
                .allocator = allocator,
                .functions = .{
                    .constructSnapshotRing = functions.constructSnapshotRing orelse {
                        sdk.misc.error_context.new("The construct snapshot ring function was not found.", .{});
                        return error.FunctionNotFound;
                    },
                    .constructSnapshot = functions.constructSnapshot orelse {
                        sdk.misc.error_context.new("The construct snapshot function was not found.", .{});
                        return error.FunctionNotFound;
                    },
                    .allocateSnapshotBuffers = functions.allocateSnapshotBuffers orelse {
                        sdk.misc.error_context.new("The allocate snapshot buffers function was not found.", .{});
                        return error.FunctionNotFound;
                    },
                    .saveSnapshot = functions.saveSnapshot orelse {
                        sdk.misc.error_context.new("The save snapshot function was not found.", .{});
                        return error.FunctionNotFound;
                    },
                    .loadSnapshot = functions.loadSnapshot orelse {
                        sdk.misc.error_context.new("The load snapshot function was not found.", .{});
                        return error.FunctionNotFound;
                    },
                    .destructSnapshot = functions.destructSnapshot orelse {
                        sdk.misc.error_context.new("The destruct snapshot function was not found.", .{});
                        return error.FunctionNotFound;
                    },
                },
                .ring_size = ring_size,
                .snapshot_size = game_memory.snapshot_size orelse {
                    sdk.misc.error_context.new("The snapshot size was not found.", .{});
                    return error.SizeNotFound;
                },
            };
        }

        pub fn deinit(self: *Self) void {
            self.invalidate();
        }

        pub fn save(self: *Self, battle_generation: u64) !Id {
            if (self.battle_generation != battle_generation) {
                self.invalidate();
            }
            const slot_index = self.findFreeSlot() orelse {
                sdk.misc.error_context.new("All {} snapshot slots are in use.", .{capacity});
                return error.NoFreeSlot;
            };
            const ring = self.getOrCreateRing() catch |err| {
                sdk.misc.error_context.append("Failed to get or create the snapshot ring.", .{});
                return err;
            };
            self.battle_generation = battle_generation;
            const slot = self.getOrCreateSlot(ring, slot_index) catch |err| {
                sdk.misc.error_context.append("Failed to get or create snapshot slot {}.", .{slot_index});
                return err;
            };
            switch (game_id) {
                .t7 => self.functions.saveSnapshot(ring, snapshotPointer(slot.memory)),
                .t8 => self.functions.saveSnapshot(ring, snapshotPointer(slot.memory), 0),
            }
            const id = self.next_id;
            self.next_id += 1;
            self.save_count += 1;
            slot.id = id;
            slot.save_number = self.save_count;
            return id;
        }

        pub fn load(self: *Self, battle_generation: u64, id: Id) !void {
            if (self.battle_generation != battle_generation) {
                self.invalidate();
            }
            const slot = self.findValidSlot(id) orelse {
                sdk.misc.error_context.new("No valid snapshot with ID {}.", .{id});
                return error.InvalidSnapshot;
            };
            self.functions.loadSnapshot(ringPointer(self.ring.?), snapshotPointer(slot.memory));
        }

        pub fn isValid(self: *const Self, battle_generation: u64, id: Id) bool {
            if (self.battle_generation != battle_generation) {
                return false;
            }
            return self.findValidSlot(id) != null;
        }

        pub fn discard(self: *Self, id: Id) void {
            for (&self.slots) |*maybe_slot| {
                const slot = if (maybe_slot.*) |*slot| slot else continue;
                if (slot.id == id) {
                    slot.id = null;
                }
            }
        }

        pub fn invalidate(self: *Self) void {
            for (&self.slots) |*maybe_slot| {
                const slot = maybe_slot.* orelse continue;
                self.functions.destructSnapshot(snapshotPointer(slot.memory));
                self.allocator.free(slot.memory);
                maybe_slot.* = null;
            }
            if (self.ring) |memory| {
                const ring = ringPointer(memory);
                ring.virtual_table.destruct(ring, 0);
                self.allocator.free(memory);
                self.ring = null;
            }
            self.save_count = 0;
            self.battle_generation = null;
        }

        fn findFreeSlot(self: *const Self) ?usize {
            for (self.slots, 0..) |maybe_slot, index| {
                const slot = maybe_slot orelse continue;
                if (slot.id == null) {
                    return index;
                }
            }
            for (self.slots, 0..) |maybe_slot, index| {
                if (maybe_slot == null) {
                    return index;
                }
            }
            return null;
        }

        fn findValidSlot(self: *const Self, id: Id) ?*const Slot {
            for (&self.slots) |*maybe_slot| {
                const slot = if (maybe_slot.*) |*slot| slot else continue;
                if (slot.id != id) {
                    continue;
                }
                if (max_save_age) |max_age| {
                    if (self.save_count - slot.save_number >= max_age) {
                        return null;
                    }
                }
                return slot;
            }
            return null;
        }

        fn getOrCreateRing(self: *Self) !*game.SnapshotRing {
            if (self.ring) |memory| {
                return ringPointer(memory);
            }
            const memory = self.allocator.alignedAlloc(u8, .fromByteUnits(16), self.ring_size) catch |err| {
                sdk.misc.error_context.new("Failed to allocate {} bytes for the snapshot ring.", .{self.ring_size});
                return err;
            };
            _ = self.functions.constructSnapshotRing(ringPointer(memory));
            self.ring = memory;
            return ringPointer(memory);
        }

        fn getOrCreateSlot(self: *Self, ring: *game.SnapshotRing, slot_index: usize) !*Slot {
            if (self.slots[slot_index]) |*slot| {
                return slot;
            }
            const memory = self.allocator.alignedAlloc(u8, .fromByteUnits(16), self.snapshot_size) catch |err| {
                sdk.misc.error_context.new("Failed to allocate {} bytes for the snapshot.", .{self.snapshot_size});
                return err;
            };
            const snapshot = snapshotPointer(memory);
            _ = self.functions.constructSnapshot(snapshot);
            self.functions.allocateSnapshotBuffers(ring, snapshot);
            self.slots[slot_index] = .{ .memory = memory, .id = null, .save_number = 0 };
            return &self.slots[slot_index].?;
        }

        fn ringPointer(memory: []align(16) u8) *game.SnapshotRing {
            return @ptrCast(memory.ptr);
        }

        fn snapshotPointer(memory: []align(16) u8) *align(16) game.Snapshot {
            return @ptrCast(memory.ptr);
        }
    };
}

const testing = std.testing;

const MockGame = struct {
    const Call = enum {
        construct_ring,
        destruct_ring,
        construct_snapshot,
        allocate_buffers,
        save,
        load,
        destruct_snapshot,
    };

    var calls: [128]Call = undefined;
    var calls_len: usize = 0;
    var last_saved: ?*anyopaque = null;
    var last_loaded: ?*anyopaque = null;

    const virtual_table = game.SnapshotRingVirtualTable{ .destruct = destructRing };

    fn reset() void {
        calls_len = 0;
        last_saved = null;
        last_loaded = null;
    }

    fn record(call: Call) void {
        calls[calls_len] = call;
        calls_len += 1;
    }

    fn constructRing(ring: *game.SnapshotRing) callconv(.c) *game.SnapshotRing {
        record(.construct_ring);
        ring.virtual_table = &virtual_table;
        return ring;
    }

    fn destructRing(_: *game.SnapshotRing, flags: u32) callconv(.c) void {
        std.debug.assert(flags == 0);
        record(.destruct_ring);
    }

    fn constructSnapshot(snapshot: *align(16) game.Snapshot) callconv(.c) *align(16) game.Snapshot {
        record(.construct_snapshot);
        return snapshot;
    }

    fn allocateBuffers(_: *game.SnapshotRing, _: *align(16) game.Snapshot) callconv(.c) void {
        record(.allocate_buffers);
    }

    fn save(_: *game.SnapshotRing, snapshot: *align(16) game.Snapshot, param_3: u64) callconv(.c) void {
        std.debug.assert(param_3 == 0);
        record(.save);
        last_saved = snapshot;
    }

    fn load(_: *game.SnapshotRing, snapshot: *align(16) const game.Snapshot) callconv(.c) void {
        record(.load);
        last_loaded = @constCast(snapshot);
    }

    fn destructSnapshot(_: *align(16) game.Snapshot) callconv(.c) void {
        record(.destruct_snapshot);
    }

    fn memory() game.Memory(.t8) {
        return .testingInit(.{
            .snapshot_ring_size = 0x98,
            .snapshot_size = 0x100,
            .functions = .{
                .constructSnapshotRing = constructRing,
                .constructSnapshot = constructSnapshot,
                .allocateSnapshotBuffers = allocateBuffers,
                .saveSnapshot = save,
                .loadSnapshot = load,
                .destructSnapshot = destructSnapshot,
            },
        });
    }

    fn expectCalls(expected: []const Call) !void {
        try testing.expectEqualSlices(Call, expected, calls[0..calls_len]);
    }
};

test "save should create the ring once and a snapshot for every new slot" {
    MockGame.reset();
    const game_memory = MockGame.memory();
    var snapshots = try Snapshots(.t8, 8).init(testing.allocator, &game_memory);
    defer snapshots.deinit();

    _ = try snapshots.save(0);
    _ = try snapshots.save(0);
    try MockGame.expectCalls(&.{
        .construct_ring,
        .construct_snapshot,
        .allocate_buffers,
        .save,
        .construct_snapshot,
        .allocate_buffers,
        .save,
    });
}

test "save should return a different ID every time" {
    MockGame.reset();
    const game_memory = MockGame.memory();
    var snapshots = try Snapshots(.t8, 8).init(testing.allocator, &game_memory);
    defer snapshots.deinit();

    const id_1 = try snapshots.save(0);
    const id_2 = try snapshots.save(0);
    snapshots.discard(id_2);
    const id_3 = try snapshots.save(0);
    snapshots.invalidate();
    const id_4 = try snapshots.save(0);
    try testing.expect(id_1 != id_2);
    try testing.expect(id_1 != id_3);
    try testing.expect(id_1 != id_4);
    try testing.expect(id_2 != id_3);
    try testing.expect(id_2 != id_4);
    try testing.expect(id_3 != id_4);
}

test "save should reuse the slot of a discarded snapshot without creating a new one" {
    MockGame.reset();
    const game_memory = MockGame.memory();
    var snapshots = try Snapshots(.t8, 8).init(testing.allocator, &game_memory);
    defer snapshots.deinit();

    const id_1 = try snapshots.save(0);
    const snapshot_1 = MockGame.last_saved;
    snapshots.discard(id_1);
    MockGame.reset();
    _ = try snapshots.save(0);
    try MockGame.expectCalls(&.{.save});
    try testing.expectEqual(snapshot_1, MockGame.last_saved);
}

test "save should fail when all slots are in use" {
    MockGame.reset();
    const game_memory = MockGame.memory();
    var snapshots = try Snapshots(.t8, 2).init(testing.allocator, &game_memory);
    defer snapshots.deinit();

    _ = try snapshots.save(0);
    _ = try snapshots.save(0);
    try testing.expectError(error.NoFreeSlot, snapshots.save(0));
}

test "init should fail when a game function is missing" {
    var game_memory = MockGame.memory();
    game_memory.functions.loadSnapshot = null;
    try testing.expectError(error.FunctionNotFound, Snapshots(.t8, 8).init(testing.allocator, &game_memory));
}

test "init should fail when a size is missing" {
    var game_memory = MockGame.memory();
    game_memory.snapshot_size = null;
    try testing.expectError(error.SizeNotFound, Snapshots(.t8, 8).init(testing.allocator, &game_memory));
}

test "init should fail when the snapshot ring size is smaller than the snapshot ring type" {
    var game_memory = MockGame.memory();
    game_memory.snapshot_ring_size = 8;
    try testing.expectError(error.InvalidSize, Snapshots(.t8, 8).init(testing.allocator, &game_memory));
}

test "init should not call game functions" {
    MockGame.reset();
    const game_memory = MockGame.memory();
    var snapshots = try Snapshots(.t8, 8).init(testing.allocator, &game_memory);
    defer snapshots.deinit();

    try MockGame.expectCalls(&.{});
}

test "load should load the snapshot that was saved with the same ID" {
    MockGame.reset();
    const game_memory = MockGame.memory();
    var snapshots = try Snapshots(.t8, 8).init(testing.allocator, &game_memory);
    defer snapshots.deinit();

    const id_1 = try snapshots.save(0);
    const snapshot_1 = MockGame.last_saved;
    _ = try snapshots.save(0);
    try snapshots.load(0, id_1);
    try testing.expectEqual(snapshot_1, MockGame.last_loaded);
}

test "load should fail when the snapshot was discarded" {
    MockGame.reset();
    const game_memory = MockGame.memory();
    var snapshots = try Snapshots(.t8, 8).init(testing.allocator, &game_memory);
    defer snapshots.deinit();

    const id = try snapshots.save(0);
    snapshots.discard(id);
    _ = try snapshots.save(0);
    try testing.expectError(error.InvalidSnapshot, snapshots.load(0, id));
    try testing.expectEqual(null, MockGame.last_loaded);
}

test "isValid should be true only for IDs of saved snapshots that were not discarded or invalidated" {
    MockGame.reset();
    const game_memory = MockGame.memory();
    var snapshots = try Snapshots(.t8, 8).init(testing.allocator, &game_memory);
    defer snapshots.deinit();

    const id_1 = try snapshots.save(0);
    const id_2 = try snapshots.save(0);
    try testing.expectEqual(true, snapshots.isValid(0, id_1));
    try testing.expectEqual(true, snapshots.isValid(0, id_2));
    try testing.expectEqual(false, snapshots.isValid(0, id_2 + 1));
    snapshots.discard(id_1);
    try testing.expectEqual(false, snapshots.isValid(0, id_1));
    try testing.expectEqual(true, snapshots.isValid(0, id_2));
    snapshots.invalidate();
    try testing.expectEqual(false, snapshots.isValid(0, id_2));
}

test "isValid should be false in T8 when 32 saves happened after the save" {
    MockGame.reset();
    const game_memory = MockGame.memory();
    var snapshots = try Snapshots(.t8, 2).init(testing.allocator, &game_memory);
    defer snapshots.deinit();

    const id = try snapshots.save(0);
    for (0..31) |_| {
        snapshots.discard(try snapshots.save(0));
    }
    try testing.expectEqual(true, snapshots.isValid(0, id));
    _ = try snapshots.save(0);
    try testing.expectEqual(false, snapshots.isValid(0, id));
}

test "invalidate should destruct all snapshots before the ring" {
    MockGame.reset();
    const game_memory = MockGame.memory();
    var snapshots = try Snapshots(.t8, 8).init(testing.allocator, &game_memory);
    defer snapshots.deinit();

    const id_1 = try snapshots.save(0);
    _ = try snapshots.save(0);
    snapshots.discard(id_1);
    MockGame.reset();
    snapshots.invalidate();
    try MockGame.expectCalls(&.{ .destruct_snapshot, .destruct_snapshot, .destruct_ring });
}

test "save after invalidate should create the ring and the snapshot again" {
    MockGame.reset();
    const game_memory = MockGame.memory();
    var snapshots = try Snapshots(.t8, 8).init(testing.allocator, &game_memory);
    defer snapshots.deinit();

    _ = try snapshots.save(0);
    snapshots.invalidate();
    MockGame.reset();
    _ = try snapshots.save(0);
    try MockGame.expectCalls(&.{ .construct_ring, .construct_snapshot, .allocate_buffers, .save });
}

test "deinit should destruct all snapshots before the ring" {
    MockGame.reset();
    const game_memory = MockGame.memory();
    var snapshots = try Snapshots(.t8, 8).init(testing.allocator, &game_memory);

    _ = try snapshots.save(0);
    _ = try snapshots.save(0);
    MockGame.reset();
    snapshots.deinit();
    try MockGame.expectCalls(&.{ .destruct_snapshot, .destruct_snapshot, .destruct_ring });
}

test "save should destruct old snapshots and save into a new ring when the battle generation changed" {
    MockGame.reset();
    const game_memory = MockGame.memory();
    var snapshots = try Snapshots(.t8, 8).init(testing.allocator, &game_memory);
    defer snapshots.deinit();

    const old_id = try snapshots.save(0);
    MockGame.reset();
    const new_id = try snapshots.save(1);
    try MockGame.expectCalls(&.{
        .destruct_snapshot,
        .destruct_ring,
        .construct_ring,
        .construct_snapshot,
        .allocate_buffers,
        .save,
    });
    try testing.expectEqual(false, snapshots.isValid(1, old_id));
    try testing.expectEqual(true, snapshots.isValid(1, new_id));
}

test "load should fail and destruct all snapshots when the battle generation changed" {
    MockGame.reset();
    const game_memory = MockGame.memory();
    var snapshots = try Snapshots(.t8, 8).init(testing.allocator, &game_memory);
    defer snapshots.deinit();

    const id = try snapshots.save(0);
    MockGame.reset();
    try testing.expectError(error.InvalidSnapshot, snapshots.load(1, id));
    try MockGame.expectCalls(&.{ .destruct_snapshot, .destruct_ring });
    try testing.expectEqual(null, MockGame.last_loaded);
}

test "isValid should be false when the battle generation changed" {
    MockGame.reset();
    const game_memory = MockGame.memory();
    var snapshots = try Snapshots(.t8, 8).init(testing.allocator, &game_memory);
    defer snapshots.deinit();

    const id = try snapshots.save(0);
    try testing.expectEqual(true, snapshots.isValid(0, id));
    try testing.expectEqual(false, snapshots.isValid(1, id));
}
