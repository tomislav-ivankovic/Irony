const std = @import("std");
const build_info = @import("build_info");
const sdk = @import("../../sdk/root.zig");
const game = @import("root.zig");

pub const Catalog = struct {
    characters: ?Entities = null,
    stages: ?Entities = null,

    const Self = @This();
    pub const Entities = sdk.misc.BoundedArray(256, Entity, .{}, false);
    pub const Entity = struct {
        id: u32 = 0,
        name: Name = .empty,
        kind: Kind = .special,

        pub const Name = sdk.misc.BoundedArray(63, u8, 0, true);
        pub const Kind = enum {
            regular,
            special,
        };
    };

    pub fn charactersFromMemory(
        comptime game_id: build_info.Game,
        game_memory: *const game.Memory(game_id),
    ) ?Entities {
        return switch (game_id) {
            .t7 => readT7List(game.CharacterListEntry(.t7), &game_memory.specific.character_list, game_memory, t7CharacterKind),
            .t8 => readT8Table(game.CharacterListEntry(.t8), .character_list, game_memory, t8CharacterKind),
        };
    }

    pub fn stagesFromMemory(
        comptime game_id: build_info.Game,
        game_memory: *const game.Memory(game_id),
    ) ?Entities {
        return switch (game_id) {
            .t7 => readT7List(game.StageListEntry(.t7), &game_memory.specific.stage_list, game_memory, t7StageKind),
            .t8 => readT8Table(game.StageListEntry(.t8), .stage_list, game_memory, t8StageKind),
        };
    }

    pub fn findCharacter(self: *const Self, id: u32) ?*const Entity {
        const characters = if (self.characters) |*c| c else return null;
        return findEntity(characters, id);
    }

    pub fn findStage(self: *const Self, id: u32) ?*const Entity {
        const stages = if (self.stages) |*s| s else return null;
        return findEntity(stages, id);
    }

    fn findEntity(entities: *const Entities, id: u32) ?*const Entity {
        for (entities.asSlice()) |*entity| {
            if (entity.id == id) {
                return entity;
            }
        }
        return null;
    }
};

fn readT7List(
    comptime Entry: type,
    list_proxy: *const sdk.memory.Proxy(game.BinaryList),
    game_memory: *const game.Memory(.t7),
    comptime getKind: fn (entry: *const Entry) Catalog.Entity.Kind,
) ?Catalog.Entities {
    const getText = game_memory.functions.getText orelse return null;
    const manager_pointer = game_memory.specific.text_manager.toConstPointer() orelse return null;
    const manager = manager_pointer.* orelse return null;
    const list = list_proxy.toConstPointer() orelse return null;
    if (list.len == 0) {
        return null;
    }
    const entries_address = @intFromPtr(list) + @sizeOf(game.BinaryList);
    if (!sdk.os.isMemoryReadable(entries_address, @as(usize, list.len) * @sizeOf(Entry))) {
        return null;
    }
    const entries: [*]const Entry = @ptrFromInt(entries_address);
    var result = Catalog.Entities.empty;
    for (entries[0..list.len]) |*entry| {
        result.append(.{
            .id = entry.id,
            .name = readT7Name(getText, manager, entry.name_text_key),
            .kind = getKind(entry),
        }) catch break;
    }
    return result;
}

fn readT7Name(
    getText: *const game.GetTextFunction,
    manager: *const game.TextManager,
    key_maybe: ?[*:0]const u8,
) Catalog.Entity.Name {
    const key = key_maybe orelse return .empty;
    if (!sdk.os.isMemoryReadable(@intFromPtr(key), 1) or key[0] == 0) {
        return .empty;
    }
    const text = getText(manager, key);
    return Catalog.Entity.Name.fromSliceTrimmed(std.mem.span(text));
}

fn readT8Table(
    comptime Entry: type,
    key: game.DataTableKey,
    game_memory: *const game.Memory(.t8),
    comptime getKind: fn (entry: *const Entry) Catalog.Entity.Kind,
) ?Catalog.Entities {
    const findDataTable = game_memory.functions.findDataTable orelse return null;
    const findText = game_memory.functions.findText orelse return null;
    const registry_pointer = game_memory.specific.data_table_registry.toConstPointer() orelse return null;
    const registry = registry_pointer.* orelse return null;
    const tables_pointer = game_memory.specific.text_tables.toConstPointer() orelse return null;
    const tables = tables_pointer.* orelse return null;
    const table = findDataTable(registry, key) orelse return null;
    if (table.entries_end <= table.entries_begin) {
        return null;
    }
    const size = table.entries_end - table.entries_begin;
    if (size % @sizeOf(Entry) != 0 or table.entries_begin % @alignOf(Entry) != 0) {
        return null;
    }
    if (!sdk.os.isMemoryReadable(table.entries_begin, size)) {
        return null;
    }
    const entries: [*]const Entry = @ptrFromInt(table.entries_begin);
    var result = Catalog.Entities.empty;
    for (entries[0 .. size / @sizeOf(Entry)]) |*entry| {
        result.append(.{
            .id = entry.id,
            .name = readT8Name(findText, tables, &entry.name_text_id),
            .kind = getKind(entry),
        }) catch break;
    }
    return result;
}

fn readT8Name(
    findText: *const game.FindTextFunction,
    tables: *const game.TextTables,
    text_id: *const game.CppString,
) Catalog.Entity.Name {
    const id = text_id.asSlice() orelse return .empty;
    if (id.len == 0) {
        return .empty;
    }
    const key = textKey(id);
    const text = findText(tables, &key) orelse return .empty;
    return Catalog.Entity.Name.fromSliceTrimmed(std.mem.span(text));
}

fn t7CharacterKind(entry: *const game.CharacterListEntry(.t7)) Catalog.Entity.Kind {
    return switch (entry.category) {
        .playable, .playable_with_story_role => .regular,
        else => .special,
    };
}

fn t7StageKind(entry: *const game.StageListEntry(.t7)) Catalog.Entity.Kind {
    return switch (entry.flags.is_selectable) {
        true => .regular,
        false => .special,
    };
}

fn t8CharacterKind(entry: *const game.CharacterListEntry(.t8)) Catalog.Entity.Kind {
    return t8Kind(entry.is_selectable.toBool());
}

fn t8StageKind(entry: *const game.StageListEntry(.t8)) Catalog.Entity.Kind {
    return t8Kind(entry.is_selectable.toBool());
}

fn t8Kind(is_selectable: ?bool) Catalog.Entity.Kind {
    return switch (is_selectable orelse false) {
        true => .regular,
        false => .special,
    };
}

// T8: Gryphon text key
fn textKey(text_id: []const u8) u64 {
    var crc = TextKeyCrc.init();
    for (text_id) |character| {
        crc.update(&.{std.ascii.toLower(character)});
    }
    const length_byte: u8 = @truncate(text_id.len);
    const high: u64 = CrcTableEntry.hash(&.{length_byte});
    return ((high << 32) ^ 0xCBF4392600000000) | crc.final();
}

const TextKeyCrc = std.hash.crc.Generic(u32, .{
    .polynomial = 0x04C11DB7,
    .initial = @bitReverse(@as(u32, 0x9B96346C)),
    .reflect_input = true,
    .reflect_output = true,
    .xor_output = 0xFFFFFFFF,
});

const CrcTableEntry = std.hash.crc.Generic(u32, .{
    .polynomial = 0x04C11DB7,
    .initial = 0,
    .reflect_input = true,
    .reflect_output = true,
    .xor_output = 0,
});

const testing = std.testing;

test "textKey should return the same key as the game" {
    try testing.expectEqual(0xA629DDCDBFDBDD50, textKey("TEXT_000_UI_STAGE_015"));
    try testing.expectEqual(0xA629DDCDC8DCEDC6, textKey("TEXT_000_UI_STAGE_014"));
    try testing.expectEqual(0xAF9F91E62604FCC8, textKey("TEXT_000_UI_CHARACTER_000"));
    try testing.expectEqual(0x31FB0445FB4ED884, textKey("TEXT_000_UI_CHARACTER_FULL_000"));
    try testing.expectEqual(0x31FB0445EF48E90F, textKey("TEXT_000_UI_CHARACTER_FULL_045"));
    try testing.expectEqual(0xAF9F91E64505FDD5, textKey("TEXT_000_UI_CHARACTER_044"));
}

test "textKey should ignore letter case" {
    try testing.expectEqual(textKey("TEXT_000_UI_STAGE_015"), textKey("text_000_ui_stage_015"));
}


test "charactersFromMemory and stagesFromMemory should read T7 lists with names and kinds" {
    const CharacterList = extern struct {
        header: game.BinaryList,
        entries: [4]game.CharacterListEntry(.t7),
    };
    const StageList = extern struct {
        header: game.BinaryList,
        entries: [3]game.StageListEntry(.t7),
    };
    const Mock = struct {
        fn getText(_: *const game.TextManager, key: [*:0]const u8) callconv(.c) [*:0]const u8 {
            const span = std.mem.span(key);
            if (std.mem.eql(u8, span, "character_key_1")) return "CHARACTER 1";
            if (std.mem.eql(u8, span, "character_key_2")) return "CHARACTER 2";
            if (std.mem.eql(u8, span, "character_key_3")) return "CHARACTER 3";
            if (std.mem.eql(u8, span, "stage_key_1")) return "STAGE 1";
            if (std.mem.eql(u8, span, "stage_key_2")) return "STAGE 2";
            return "";
        }
    };
    const character_list = CharacterList{
        .header = .{ .len = 4 },
        .entries = .{
            .{ .id = 0, .category = .playable, .name_text_key = "character_key_1" },
            .{ .id = 27, .category = .not_playable, .name_text_key = "character_key_2" },
            .{ .id = 36, .category = .playable, .name_text_key = "character_key_3" },
            .{ .id = 50, .category = .playable_with_story_role, .name_text_key = null },
        },
    };
    const stage_list = StageList{
        .header = .{ .len = 3 },
        .entries = .{
            .{ .id = 10, .flags = .{ .is_selectable = false }, .name_text_key = "" },
            .{ .id = 0, .flags = .{ .is_selectable = true }, .name_text_key = "stage_key_1" },
            .{ .id = 51, .flags = .{ .is_selectable = true }, .name_text_key = "stage_key_2" },
        },
    };
    const manager: ?*const game.TextManager = @ptrFromInt(0x10);
    const game_memory = game.Memory(.t7).testingInit(.{
        .specific = .{
            .character_list = &character_list.header,
            .stage_list = &stage_list.header,
            .text_manager = &manager,
        },
        .functions = .{ .getText = Mock.getText },
    });

    const character_entities = Catalog.charactersFromMemory(.t7, &game_memory) orelse
        return error.TestUnexpectedResult;
    const stage_entities = Catalog.stagesFromMemory(.t7, &game_memory) orelse return error.TestUnexpectedResult;

    const characters = character_entities.asSlice();
    try testing.expectEqual(4, characters.len);
    try testing.expectEqual(0, characters[0].id);
    try testing.expectEqualStrings("CHARACTER 1", characters[0].name.asSlice());
    try testing.expectEqual(.regular, characters[0].kind);
    try testing.expectEqual(27, characters[1].id);
    try testing.expectEqualStrings("CHARACTER 2", characters[1].name.asSlice());
    try testing.expectEqual(.special, characters[1].kind);
    try testing.expectEqual(36, characters[2].id);
    try testing.expectEqualStrings("CHARACTER 3", characters[2].name.asSlice());
    try testing.expectEqual(.regular, characters[2].kind);
    try testing.expectEqual(50, characters[3].id);
    try testing.expectEqualStrings("", characters[3].name.asSlice());
    try testing.expectEqual(.regular, characters[3].kind);

    const stages = stage_entities.asSlice();
    try testing.expectEqual(3, stages.len);
    try testing.expectEqual(10, stages[0].id);
    try testing.expectEqualStrings("", stages[0].name.asSlice());
    try testing.expectEqual(.special, stages[0].kind);
    try testing.expectEqual(0, stages[1].id);
    try testing.expectEqualStrings("STAGE 1", stages[1].name.asSlice());
    try testing.expectEqual(.regular, stages[1].kind);
    try testing.expectEqual(51, stages[2].id);
    try testing.expectEqualStrings("STAGE 2", stages[2].name.asSlice());
    try testing.expectEqual(.regular, stages[2].kind);
}

test "charactersFromMemory and stagesFromMemory should read T8 lists with names and kinds" {
    const Mock = struct {
        var characters = [4]game.CharacterListEntry(.t8){
            .{ .id = 0, .is_selectable = .true, .name_text_id = inlineString("CHAR_TEXT_1") },
            .{ .id = 32, .is_selectable = .false, .name_text_id = inlineString("CHAR_TEXT_2") },
            .{ .id = 33, .is_selectable = .true, .name_text_id = inlineString("CHAR_TEXT_3") },
            .{ .id = 128, .is_selectable = .false, .name_text_id = .empty },
        };
        var stages = [3]game.StageListEntry(.t8){
            .{ .id = 0, .is_selectable = .true, .name_text_id = inlineString("STAGE_TEXT_1") },
            .{ .id = 2, .is_selectable = .false, .name_text_id = inlineString("STAGE_TEXT_2") },
            .{ .id = 38, .is_selectable = .true, .name_text_id = inlineString("STAGE_TEXT_3") },
        };
        var character_table: game.DataTable = .{};
        var stage_table: game.DataTable = .{};

        fn findDataTable(_: *const game.DataTableRegistry, key: game.DataTableKey) callconv(.c) ?*const game.DataTable {
            switch (key) {
                .character_list => {
                    character_table = .{
                        .entries_begin = @intFromPtr(&characters),
                        .entries_end = @intFromPtr(&characters) + @sizeOf(@TypeOf(characters)),
                    };
                    return &character_table;
                },
                .stage_list => {
                    stage_table = .{
                        .entries_begin = @intFromPtr(&stages),
                        .entries_end = @intFromPtr(&stages) + @sizeOf(@TypeOf(stages)),
                    };
                    return &stage_table;
                },
                else => return null,
            }
        }

        fn findText(_: *const game.TextTables, key: *const u64) callconv(.c) ?[*:0]const u8 {
            if (key.* == textKey("CHAR_TEXT_1")) return "CHARACTER 1";
            if (key.* == textKey("CHAR_TEXT_2")) return "CHARACTER 2";
            if (key.* == textKey("CHAR_TEXT_3")) return "CHARACTER 3";
            if (key.* == textKey("STAGE_TEXT_1")) return "STAGE 1";
            if (key.* == textKey("STAGE_TEXT_2")) return "STAGE 2";
            if (key.* == textKey("STAGE_TEXT_3")) return "STAGE 3";
            return null;
        }
    };
    const registry: ?*const game.DataTableRegistry = @ptrFromInt(0x10);
    const tables: ?*const game.TextTables = @ptrFromInt(0x20);
    const game_memory = game.Memory(.t8).testingInit(.{
        .specific = .{
            .data_table_registry = &registry,
            .text_tables = &tables,
        },
        .functions = .{ .findDataTable = Mock.findDataTable, .findText = Mock.findText },
    });

    const character_entities = Catalog.charactersFromMemory(.t8, &game_memory) orelse
        return error.TestUnexpectedResult;
    const stage_entities = Catalog.stagesFromMemory(.t8, &game_memory) orelse return error.TestUnexpectedResult;

    const characters = character_entities.asSlice();
    try testing.expectEqual(4, characters.len);
    try testing.expectEqual(0, characters[0].id);
    try testing.expectEqualStrings("CHARACTER 1", characters[0].name.asSlice());
    try testing.expectEqual(.regular, characters[0].kind);
    try testing.expectEqual(32, characters[1].id);
    try testing.expectEqualStrings("CHARACTER 2", characters[1].name.asSlice());
    try testing.expectEqual(.special, characters[1].kind);
    try testing.expectEqual(33, characters[2].id);
    try testing.expectEqualStrings("CHARACTER 3", characters[2].name.asSlice());
    try testing.expectEqual(.regular, characters[2].kind);
    try testing.expectEqual(128, characters[3].id);
    try testing.expectEqualStrings("", characters[3].name.asSlice());
    try testing.expectEqual(.special, characters[3].kind);

    const stages = stage_entities.asSlice();
    try testing.expectEqual(3, stages.len);
    try testing.expectEqual(0, stages[0].id);
    try testing.expectEqualStrings("STAGE 1", stages[0].name.asSlice());
    try testing.expectEqual(.regular, stages[0].kind);
    try testing.expectEqual(2, stages[1].id);
    try testing.expectEqualStrings("STAGE 2", stages[1].name.asSlice());
    try testing.expectEqual(.special, stages[1].kind);
    try testing.expectEqual(38, stages[2].id);
    try testing.expectEqualStrings("STAGE 3", stages[2].name.asSlice());
    try testing.expectEqual(.regular, stages[2].kind);
}

test "stagesFromMemory should return null when the list is not loaded yet" {
    const Mock = struct {
        fn getText(_: *const game.TextManager, _: [*:0]const u8) callconv(.c) [*:0]const u8 {
            return "STAGE 1";
        }
    };
    const stage_list = game.BinaryList{ .len = 0 };
    const manager: ?*const game.TextManager = @ptrFromInt(0x10);
    const game_memory = game.Memory(.t7).testingInit(.{
        .specific = .{
            .stage_list = &stage_list,
            .text_manager = &manager,
        },
        .functions = .{ .getText = Mock.getText },
    });
    try testing.expectEqual(null, Catalog.stagesFromMemory(.t7, &game_memory));
}

test "findCharacter should return the character with the provided ID" {
    var characters = Catalog.Entities.empty;
    try characters.append(.{ .id = 3, .name = .fromSliceTrimmed("CHARACTER 1"), .kind = .regular });
    try characters.append(.{ .id = 7, .name = .fromSliceTrimmed("CHARACTER 2"), .kind = .special });
    const catalog = Catalog{ .characters = characters };

    const character = catalog.findCharacter(7) orelse return error.TestUnexpectedResult;
    try testing.expectEqual(7, character.id);
    try testing.expectEqualStrings("CHARACTER 2", character.name.asSlice());
    try testing.expectEqual(null, catalog.findCharacter(5));
}

test "findStage should return the stage with the provided ID" {
    var stages = Catalog.Entities.empty;
    try stages.append(.{ .id = 1, .name = .fromSliceTrimmed("STAGE 1"), .kind = .regular });
    try stages.append(.{ .id = 2, .name = .fromSliceTrimmed("STAGE 2"), .kind = .regular });
    const catalog = Catalog{ .stages = stages };

    const stage = catalog.findStage(1) orelse return error.TestUnexpectedResult;
    try testing.expectEqual(1, stage.id);
    try testing.expectEqualStrings("STAGE 1", stage.name.asSlice());
    try testing.expectEqual(null, catalog.findStage(3));
}

test "findCharacter and findStage should return null when the lists are not loaded" {
    const catalog = Catalog{};
    try testing.expectEqual(null, catalog.findCharacter(0));
    try testing.expectEqual(null, catalog.findStage(0));
}

fn inlineString(comptime text: []const u8) game.CppString {
    if (text.len > 15) {
        @compileError("Text does not fit into the inline buffer: " ++ text);
    }
    var buffer: [16]u8 = @splat(0);
    @memcpy(buffer[0..text.len], text);
    return .{ .data = .{ .buffer = buffer }, .len = text.len, .capacity = 15 };
}
