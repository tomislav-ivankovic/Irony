const std = @import("std");
const build_info = @import("build_info");
const sdk = @import("../../sdk/root.zig");
const game = @import("root.zig");

pub const SnapshotId = u64;

pub fn Snapshots(comptime game_id: build_info.Game, comptime capacity: usize) type {
    return struct {
        allocator: std.mem.Allocator,
        functions: Functions,
        character_visuals: CharacterVisuals,
        players: [2]sdk.memory.Proxy(game.Player(game_id)),
        ring_size: usize,
        snapshot_size: usize,
        ring: ?[]align(16) u8 = null,
        slots: [capacity]?Slot = @splat(null),
        save_count: u32 = 0,
        next_id: SnapshotId = 0,
        battle_generation: ?u64 = null,

        const Self = @This();
        const Functions = struct {
            constructSnapshotRing: *const game.ConstructSnapshotRingFunction,
            constructSnapshot: *const game.ConstructSnapshotFunction,
            allocateSnapshotBuffers: *const game.AllocateSnapshotBuffersFunction,
            saveSnapshot: *const game.SaveSnapshotFunction(game_id),
            loadSnapshot: *const game.LoadSnapshotFunction,
            destructSnapshot: *const game.DestructSnapshotFunction,
        };
        const CharacterVisuals = switch (game_id) {
            .t7 => struct {
                getA: ?*const game.GetCharacterVisualFunction,
                getB: ?*const game.GetCharacterVisualFunction,
                update: ?*const game.UpdateCharacterVisualFunction,
            },
            .t8 => struct {
                tick_owner: sdk.memory.Proxy(game.TickOwner),
            },
        };
        const Slot = struct {
            memory: []align(16) u8,
            id: ?SnapshotId,
            save_number: u32,
            character_ids: [2]u32,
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
                .character_visuals = switch (game_id) {
                    .t7 => .{
                        .getA = functions.getCharacterVisualA,
                        .getB = functions.getCharacterVisualB,
                        .update = functions.updateCharacterVisual,
                    },
                    .t8 => .{ .tick_owner = game_memory.specific.tick_owner },
                },
                .players = .{ game_memory.player_1, game_memory.player_2 },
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

        pub fn save(self: *Self, battle_generation: u64) !SnapshotId {
            if (self.battle_generation != battle_generation) {
                self.invalidate();
            }
            const slot_index = self.findFreeSlot() orelse {
                sdk.misc.error_context.new("All {} snapshot slots are in use.", .{capacity});
                return error.NoFreeSlot;
            };
            const character_ids = self.readCharacterIds() catch |err| {
                sdk.misc.error_context.append("Failed to read the character IDs.", .{});
                return err;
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
            std.log.debug("Saving snapshot into snapshot slot {}...", .{slot_index});
            switch (game_id) {
                .t7 => self.functions.saveSnapshot(ring, snapshotPointer(slot.memory)),
                .t8 => self.functions.saveSnapshot(ring, snapshotPointer(slot.memory), 0),
            }
            std.log.debug("Snapshot saved.", .{});
            const id = self.next_id;
            self.next_id += 1;
            self.save_count += 1;
            slot.id = id;
            slot.save_number = self.save_count;
            slot.character_ids = character_ids;
            return id;
        }

        pub fn load(self: *Self, battle_generation: u64, id: SnapshotId) !void {
            if (self.battle_generation != battle_generation) {
                self.invalidate();
            }
            const slot = self.findValidSlot(id) orelse {
                sdk.misc.error_context.new("No valid snapshot with ID {}.", .{id});
                return error.InvalidSnapshot;
            };
            const character_ids = self.readCharacterIds() catch |err| {
                sdk.misc.error_context.append("Failed to read the character IDs.", .{});
                return err;
            };
            if (!std.mem.eql(u32, &slot.character_ids, &character_ids)) {
                sdk.misc.error_context.new(
                    "The snapshot was taken with characters {} and {}, but the current characters are {} and {}.",
                    .{ slot.character_ids[0], slot.character_ids[1], character_ids[0], character_ids[1] },
                );
                return error.CharactersChanged;
            }
            std.log.debug("Loading snapshot {}...", .{id});
            self.functions.loadSnapshot(ringPointer(self.ring.?), snapshotPointer(slot.memory));
            self.refreshCharacterVisuals();
            std.log.debug("Snapshot loaded.", .{});
        }

        pub fn isValid(self: *const Self, battle_generation: u64, id: SnapshotId) bool {
            if (self.battle_generation != battle_generation) {
                return false;
            }
            return self.findValidSlot(id) != null;
        }

        pub fn discard(self: *Self, id: SnapshotId) void {
            for (&self.slots) |*maybe_slot| {
                const slot = if (maybe_slot.*) |*slot| slot else continue;
                if (slot.id == id) {
                    slot.id = null;
                }
            }
        }

        pub fn invalidate(self: *Self) void {
            defer {
                self.save_count = 0;
                self.battle_generation = null;
            }
            if (self.ring == null) {
                return;
            }
            std.log.info("Invalidating snapshots...", .{});
            for (&self.slots, 0..) |*maybe_slot, index| {
                const slot = maybe_slot.* orelse continue;
                std.log.debug("Destructing the snapshot in snapshot slot {}...", .{index});
                self.functions.destructSnapshot(snapshotPointer(slot.memory));
                self.allocator.free(slot.memory);
                maybe_slot.* = null;
            }
            if (self.ring) |memory| {
                std.log.debug("Destructing the snapshot ring...", .{});
                const ring = ringPointer(memory);
                ring.virtual_table.destruct(ring, 0);
                self.allocator.free(memory);
                self.ring = null;
            }
            std.log.info("Snapshots invalidated.", .{});
        }

        fn readCharacterIds(self: *const Self) ![2]u32 {
            var character_ids: [2]u32 = undefined;
            for (&self.players, &character_ids, 0..) |*proxy, *character_id, index| {
                const player = proxy.toConstPointer() orelse {
                    sdk.misc.error_context.new("Player {} is not readable.", .{index + 1});
                    return error.NotReadable;
                };
                character_id.* = player.character_id;
            }
            return character_ids;
        }

        fn refreshCharacterVisuals(self: *const Self) void {
            switch (game_id) {
                .t7 => {
                    const getA = self.character_visuals.getA orelse return;
                    const getB = self.character_visuals.getB orelse return;
                    const update = self.character_visuals.update orelse return;
                    for (0..2) |player_index| {
                        if (getA(@intCast(player_index))) |visual| {
                            update(visual);
                        }
                        if (getB(@intCast(player_index))) |visual| {
                            update(visual);
                        }
                    }
                },
                .t8 => {
                    const tick_owner = self.character_visuals.tick_owner.toMutablePointer() orelse return;
                    tick_owner.has_ticked_this_frame = .true;
                },
            }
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

        fn findValidSlot(self: *const Self, id: SnapshotId) ?*const Slot {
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
            std.log.debug("Constructing the snapshot ring...", .{});
            _ = self.functions.constructSnapshotRing(ringPointer(memory));
            self.ring = memory;
            std.log.info("Snapshot ring created. ({} bytes)", .{self.ring_size});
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
            std.log.debug("Constructing the snapshot for snapshot slot {}...", .{slot_index});
            _ = self.functions.constructSnapshot(snapshot);
            std.log.debug("Allocating snapshot buffers...", .{});
            self.functions.allocateSnapshotBuffers(ring, snapshot);
            self.slots[slot_index] = .{ .memory = memory, .id = null, .save_number = 0, .character_ids = .{ 0, 0 } };
            std.log.info("Snapshot slot {} created. ({} bytes)", .{ slot_index, self.snapshot_size });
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
    const Call = union(enum) {
        construct_ring: *game.SnapshotRing,
        destruct_ring: *game.SnapshotRing,
        construct_snapshot: *align(16) game.Snapshot,
        allocate_buffers: struct { ring: *game.SnapshotRing, snapshot: *align(16) game.Snapshot },
        save: struct { ring: *game.SnapshotRing, snapshot: *align(16) game.Snapshot },
        load: struct { ring: *game.SnapshotRing, snapshot: *align(16) const game.Snapshot },
        destruct_snapshot: *align(16) game.Snapshot,
        update_character_visual: *game.CharacterVisual,
    };

    var calls: sdk.misc.BoundedArray(128, Call, undefined, false) = .empty;

    const virtual_table = game.SnapshotRingVirtualTable{ .destruct = destructRing };

    fn reset() void {
        calls = .empty;
    }

    fn record(call: Call) void {
        calls.append(call) catch @panic("Too many calls recorded.");
    }

    fn constructRing(ring: *game.SnapshotRing) callconv(.c) *game.SnapshotRing {
        record(.{ .construct_ring = ring });
        ring.virtual_table = &virtual_table;
        return ring;
    }

    fn destructRing(ring: *game.SnapshotRing, flags: u32) callconv(.c) void {
        std.debug.assert(flags == 0);
        record(.{ .destruct_ring = ring });
    }

    fn constructSnapshot(snapshot: *align(16) game.Snapshot) callconv(.c) *align(16) game.Snapshot {
        record(.{ .construct_snapshot = snapshot });
        return snapshot;
    }

    fn allocateBuffers(ring: *game.SnapshotRing, snapshot: *align(16) game.Snapshot) callconv(.c) void {
        record(.{ .allocate_buffers = .{ .ring = ring, .snapshot = snapshot } });
    }

    fn save(ring: *game.SnapshotRing, snapshot: *align(16) game.Snapshot, param_3: u64) callconv(.c) void {
        std.debug.assert(param_3 == 0);
        record(.{ .save = .{ .ring = ring, .snapshot = snapshot } });
    }

    fn load(ring: *game.SnapshotRing, snapshot: *align(16) const game.Snapshot) callconv(.c) void {
        record(.{ .load = .{ .ring = ring, .snapshot = snapshot } });
    }

    fn destructSnapshot(snapshot: *align(16) game.Snapshot) callconv(.c) void {
        record(.{ .destruct_snapshot = snapshot });
    }

    var character_visuals_a: [2]u8 = .{ 0, 0 };
    var character_visuals_b: [2]u8 = .{ 0, 0 };

    fn getCharacterVisualA(player_index: u32) callconv(.c) ?*game.CharacterVisual {
        return @ptrCast(&character_visuals_a[player_index]);
    }

    fn getCharacterVisualB(player_index: u32) callconv(.c) ?*game.CharacterVisual {
        return @ptrCast(&character_visuals_b[player_index]);
    }

    fn updateCharacterVisual(visual: *game.CharacterVisual) callconv(.c) void {
        record(.{ .update_character_visual = visual });
    }

    fn saveT7(ring: *game.SnapshotRing, snapshot: *align(16) game.Snapshot) callconv(.c) void {
        record(.{ .save = .{ .ring = ring, .snapshot = snapshot } });
    }

    fn t7Memory() game.Memory(.t7) {
        return .testingInit(.{
            .player_1 = &.{ .character_id = 1 },
            .player_2 = &.{ .character_id = 2 },
            .snapshot_ring_size = 0x38,
            .snapshot_size = 0x100,
            .functions = .{
                .constructSnapshotRing = constructRing,
                .constructSnapshot = constructSnapshot,
                .allocateSnapshotBuffers = allocateBuffers,
                .saveSnapshot = saveT7,
                .loadSnapshot = load,
                .destructSnapshot = destructSnapshot,
                .getCharacterVisualA = getCharacterVisualA,
                .getCharacterVisualB = getCharacterVisualB,
                .updateCharacterVisual = updateCharacterVisual,
            },
        });
    }

    fn memory() game.Memory(.t8) {
        return .testingInit(.{
            .player_1 = &.{ .character_id = 1 },
            .player_2 = &.{ .character_id = 2 },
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

    fn argument(
        comptime tag: std.meta.Tag(Call),
        index: usize,
    ) !@FieldType(Call, @tagName(tag)) {
        try testing.expect(index < calls.len);
        try testing.expectEqual(tag, std.meta.activeTag(calls.asSlice()[index]));
        return @field(calls.asSlice()[index], @tagName(tag));
    }

    fn expectCalls(expected: []const Call) !void {
        try testing.expectEqualSlices(Call, expected, calls.asSlice());
    }
};

test "save should create the ring once and a snapshot for every new slot" {
    MockGame.reset();
    const game_memory = MockGame.memory();
    var snapshots = try Snapshots(.t8, 8).init(testing.allocator, &game_memory);
    defer snapshots.deinit();

    _ = try snapshots.save(0);
    _ = try snapshots.save(0);
    const ring = try MockGame.argument(.construct_ring, 0);
    const snapshot_1 = try MockGame.argument(.construct_snapshot, 1);
    const snapshot_2 = try MockGame.argument(.construct_snapshot, 4);
    try testing.expect(snapshot_1 != snapshot_2);
    try MockGame.expectCalls(&.{
        .{ .construct_ring = ring },
        .{ .construct_snapshot = snapshot_1 },
        .{ .allocate_buffers = .{ .ring = ring, .snapshot = snapshot_1 } },
        .{ .save = .{ .ring = ring, .snapshot = snapshot_1 } },
        .{ .construct_snapshot = snapshot_2 },
        .{ .allocate_buffers = .{ .ring = ring, .snapshot = snapshot_2 } },
        .{ .save = .{ .ring = ring, .snapshot = snapshot_2 } },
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
    const ring = try MockGame.argument(.construct_ring, 0);
    const snapshot_1 = try MockGame.argument(.construct_snapshot, 1);
    snapshots.discard(id_1);
    MockGame.reset();
    _ = try snapshots.save(0);
    try MockGame.expectCalls(&.{.{ .save = .{ .ring = ring, .snapshot = snapshot_1 } }});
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
    const ring = try MockGame.argument(.construct_ring, 0);
    const snapshot_1 = try MockGame.argument(.construct_snapshot, 1);
    _ = try snapshots.save(0);
    MockGame.reset();
    try snapshots.load(0, id_1);
    try MockGame.expectCalls(&.{.{ .load = .{ .ring = ring, .snapshot = snapshot_1 } }});
}

test "load should update the A and B character visuals of both players after loading in T7" {
    MockGame.reset();
    const game_memory = MockGame.t7Memory();
    var snapshots = try Snapshots(.t7, 8).init(testing.allocator, &game_memory);
    defer snapshots.deinit();

    const id = try snapshots.save(0);
    const ring = try MockGame.argument(.construct_ring, 0);
    const snapshot = try MockGame.argument(.construct_snapshot, 1);
    MockGame.reset();
    try snapshots.load(0, id);
    try MockGame.expectCalls(&.{
        .{ .load = .{ .ring = ring, .snapshot = snapshot } },
        .{ .update_character_visual = @ptrCast(&MockGame.character_visuals_a[0]) },
        .{ .update_character_visual = @ptrCast(&MockGame.character_visuals_b[0]) },
        .{ .update_character_visual = @ptrCast(&MockGame.character_visuals_a[1]) },
        .{ .update_character_visual = @ptrCast(&MockGame.character_visuals_b[1]) },
    });
}

test "load should mark the tick owner as ticked this frame in T8" {
    MockGame.reset();
    var tick_owner = game.TickOwner{ .has_ticked_this_frame = .false };
    var game_memory = MockGame.memory();
    game_memory.specific.tick_owner = .fromPointer(&tick_owner);
    var snapshots = try Snapshots(.t8, 8).init(testing.allocator, &game_memory);
    defer snapshots.deinit();

    const id = try snapshots.save(0);
    try testing.expectEqual(.false, tick_owner.has_ticked_this_frame);
    try snapshots.load(0, id);
    try testing.expectEqual(.true, tick_owner.has_ticked_this_frame);
}

test "load should fail when the snapshot was discarded" {
    MockGame.reset();
    const game_memory = MockGame.memory();
    var snapshots = try Snapshots(.t8, 8).init(testing.allocator, &game_memory);
    defer snapshots.deinit();

    const id = try snapshots.save(0);
    snapshots.discard(id);
    _ = try snapshots.save(0);
    MockGame.reset();
    try testing.expectError(error.InvalidSnapshot, snapshots.load(0, id));
    try MockGame.expectCalls(&.{});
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
    const ring = try MockGame.argument(.construct_ring, 0);
    const snapshot_1 = try MockGame.argument(.construct_snapshot, 1);
    const snapshot_2 = try MockGame.argument(.construct_snapshot, 4);
    snapshots.discard(id_1);
    MockGame.reset();
    snapshots.invalidate();
    try MockGame.expectCalls(&.{
        .{ .destruct_snapshot = snapshot_1 },
        .{ .destruct_snapshot = snapshot_2 },
        .{ .destruct_ring = ring },
    });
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
    const ring = try MockGame.argument(.construct_ring, 0);
    const snapshot = try MockGame.argument(.construct_snapshot, 1);
    try MockGame.expectCalls(&.{
        .{ .construct_ring = ring },
        .{ .construct_snapshot = snapshot },
        .{ .allocate_buffers = .{ .ring = ring, .snapshot = snapshot } },
        .{ .save = .{ .ring = ring, .snapshot = snapshot } },
    });
}

test "deinit should destruct all snapshots before the ring" {
    MockGame.reset();
    const game_memory = MockGame.memory();
    var snapshots = try Snapshots(.t8, 8).init(testing.allocator, &game_memory);

    _ = try snapshots.save(0);
    _ = try snapshots.save(0);
    const ring = try MockGame.argument(.construct_ring, 0);
    const snapshot_1 = try MockGame.argument(.construct_snapshot, 1);
    const snapshot_2 = try MockGame.argument(.construct_snapshot, 4);
    MockGame.reset();
    snapshots.deinit();
    try MockGame.expectCalls(&.{
        .{ .destruct_snapshot = snapshot_1 },
        .{ .destruct_snapshot = snapshot_2 },
        .{ .destruct_ring = ring },
    });
}

test "save should destruct old snapshots and save into a new ring when the battle generation changed" {
    MockGame.reset();
    const game_memory = MockGame.memory();
    var snapshots = try Snapshots(.t8, 8).init(testing.allocator, &game_memory);
    defer snapshots.deinit();

    const old_id = try snapshots.save(0);
    const old_ring = try MockGame.argument(.construct_ring, 0);
    const old_snapshot = try MockGame.argument(.construct_snapshot, 1);
    MockGame.reset();
    const new_id = try snapshots.save(1);
    const new_ring = try MockGame.argument(.construct_ring, 2);
    const new_snapshot = try MockGame.argument(.construct_snapshot, 3);
    try MockGame.expectCalls(&.{
        .{ .destruct_snapshot = old_snapshot },
        .{ .destruct_ring = old_ring },
        .{ .construct_ring = new_ring },
        .{ .construct_snapshot = new_snapshot },
        .{ .allocate_buffers = .{ .ring = new_ring, .snapshot = new_snapshot } },
        .{ .save = .{ .ring = new_ring, .snapshot = new_snapshot } },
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
    const ring = try MockGame.argument(.construct_ring, 0);
    const snapshot = try MockGame.argument(.construct_snapshot, 1);
    MockGame.reset();
    try testing.expectError(error.InvalidSnapshot, snapshots.load(1, id));
    try MockGame.expectCalls(&.{
        .{ .destruct_snapshot = snapshot },
        .{ .destruct_ring = ring },
    });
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

test "load should fail without loading when the characters changed after the save" {
    MockGame.reset();
    const player_1 = game.Player(.t8){ .character_id = 1 };
    var player_2 = game.Player(.t8){ .character_id = 2 };
    var game_memory = MockGame.memory();
    game_memory.player_1 = .fromPointer(&player_1);
    game_memory.player_2 = .fromPointer(&player_2);
    var snapshots = try Snapshots(.t8, 8).init(testing.allocator, &game_memory);
    defer snapshots.deinit();

    const id = try snapshots.save(0);
    player_2.character_id = 3;
    MockGame.reset();
    try testing.expectError(error.CharactersChanged, snapshots.load(0, id));
    try MockGame.expectCalls(&.{});
    try testing.expectEqual(true, snapshots.isValid(0, id));
}

test "load should succeed after the characters changed back to the ones of the save" {
    MockGame.reset();
    var player_1 = game.Player(.t8){ .character_id = 1 };
    const player_2 = game.Player(.t8){ .character_id = 2 };
    var game_memory = MockGame.memory();
    game_memory.player_1 = .fromPointer(&player_1);
    game_memory.player_2 = .fromPointer(&player_2);
    var snapshots = try Snapshots(.t8, 8).init(testing.allocator, &game_memory);
    defer snapshots.deinit();

    const id = try snapshots.save(0);
    const ring = try MockGame.argument(.construct_ring, 0);
    const snapshot = try MockGame.argument(.construct_snapshot, 1);
    player_1.character_id = 3;
    try testing.expectError(error.CharactersChanged, snapshots.load(0, id));
    player_1.character_id = 1;
    MockGame.reset();
    try snapshots.load(0, id);
    try MockGame.expectCalls(&.{.{ .load = .{ .ring = ring, .snapshot = snapshot } }});
}

test "save should fail without calling game functions when a player is not readable" {
    MockGame.reset();
    var game_memory = MockGame.memory();
    game_memory.player_2 = .fromPointer(null);
    var snapshots = try Snapshots(.t8, 8).init(testing.allocator, &game_memory);
    defer snapshots.deinit();

    try testing.expectError(error.NotReadable, snapshots.save(0));
    try MockGame.expectCalls(&.{});
}
