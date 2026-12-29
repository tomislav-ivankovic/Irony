const std = @import("std");
const sdk = @import("../../sdk/root.zig");
const core = @import("../core/root.zig");
const game = @import("../game/root.zig");
const model = @import("../model/root.zig");
const mcp = @import("root.zig");

pub const get_tai_state = sdk.mcp.Tool(mcp.Context).from(sdk.mcp.NoArguments, TaiState, .{
    .metadata = .{
        .name = "get_tai_state",
        .title = "Get Tool Assisted Input State",
        .description =
        \\Returns the state of tool assisted input (TAI), which plays a sequence of inputs for both players frame by frame:
        \\whether it is playing and the next row it plays, the length of the sequence, the play settings,
        \\the selected rows of the editor and whether there is an edit to undo or redo.
        \\The same sequence, settings and selection are shown and edited in Irony's TAI window.
        ,
        .annotations = .query,
    },
    .function = mcp.onMainThread(getTaiState),
});

pub const set_tai_settings = sdk.mcp.Tool(mcp.Context).from(SettingsArguments, TaiState, .{
    .metadata = .{
        .name = "set_tai_settings",
        .title = "Set Tool Assisted Input Settings",
        .description =
        \\Changes the given play settings of tool assisted input and keeps the others. Changes apply immediately,
        \\also while playing. Range sequence plays the whole sequence for the enabled players,
        \\range selection plays the selected rows for the selected players. Restore slot is the save state
        \\restored before the first input, or none. Recording mode decides if playing records frames.
        \\Fails without changes when the restore slot is empty. Returns the state after the change.
        ,
        .annotations = .idempotent_change,
    },
    .function = mcp.onMainThread(setTaiSettings),
});

pub const get_tai_sequence = sdk.mcp.Tool(mcp.Context).from(GetSequenceArguments, SequenceOutput, .{
    .metadata = .{
        .name = "get_tai_sequence",
        .title = "Get Tool Assisted Input Sequence",
        .description =
        \\Returns the rows of the tool assisted input sequence starting at the row start. Returns at most limit rows,
        \\which defaults to 600 (ten seconds) and has no maximum. Each row is the input of both players for one frame.
        \\The output contains start, total and rows, for example: /rows/*/player_1.
        ,
        .annotations = .query,
        .selectable = true,
    },
    .function = mcp.onMainThread(getTaiSequence),
    .deinit = deinitSequenceOutput,
});

pub const edit_tai_sequence = sdk.mcp.Tool(mcp.Context).from(EditSequenceArguments, EditOutput, .{
    .metadata = .{
        .name = "edit_tai_sequence",
        .title = "Edit Tool Assisted Input Sequence",
        .description =
        \\Deletes delete_count rows of the tool assisted input sequence starting at the row start
        \\and inserts the rows in their place. Start defaults to 0 and delete_count to all rows from start,
        \\so only giving rows replaces the whole sequence. Delete_count 0 inserts, empty rows deletes.
        \\The edit is one step that undo_tai_edit reverts and selects the new rows in Irony's TAI window.
        \\Returns the counts of deleted and inserted rows.
        ,
        .annotations = .destructive_change,
    },
    .raw_function = editTaiSequenceRaw,
});

pub const undo_tai_edit = sdk.mcp.Tool(mcp.Context).from(sdk.mcp.NoArguments, TaiState, .{
    .metadata = .{
        .name = "undo_tai_edit",
        .title = "Undo Tool Assisted Input Edit",
        .description =
        \\Reverts the last edit of the tool assisted input sequence, whether it was made by edit_tai_sequence
        \\or by hand in Irony's TAI window, because both share the same history. Fails when there is nothing to undo.
        \\Returns the state after undoing.
        ,
        .annotations = .destructive_change,
    },
    .function = mcp.onMainThread(undoTaiEdit),
});

pub const redo_tai_edit = sdk.mcp.Tool(mcp.Context).from(sdk.mcp.NoArguments, TaiState, .{
    .metadata = .{
        .name = "redo_tai_edit",
        .title = "Redo Tool Assisted Input Edit",
        .description =
        \\Applies the last undone edit of the tool assisted input sequence again.
        \\Fails when there is nothing to redo. Returns the state after redoing.
        ,
        .annotations = .destructive_change,
    },
    .function = mcp.onMainThread(redoTaiEdit),
});

pub const select_tai_rows = sdk.mcp.Tool(mcp.Context).from(SelectRowsArguments, TaiState, .{
    .metadata = .{
        .name = "select_tai_rows",
        .title = "Select Tool Assisted Input Rows",
        .description =
        \\Selects the rows from first_row to last_row of the tool assisted input sequence for the given players,
        \\which highlights and scrolls to them in Irony's TAI window, for example to show the user a part of the sequence.
        \\With range selection, playing plays only the selected rows and players. Last row defaults to first_row
        \\and players to both. Fails when the rows are outside of the sequence. Returns the state after selecting.
        ,
        .annotations = .idempotent_change,
    },
    .function = mcp.onMainThread(selectTaiRows),
});

pub const clear_tai_sequence = sdk.mcp.Tool(mcp.Context).from(sdk.mcp.NoArguments, TaiState, .{
    .metadata = .{
        .name = "clear_tai_sequence",
        .title = "Clear Tool Assisted Input Sequence",
        .description =
        \\Deletes all rows of the tool assisted input sequence and clears the undo history,
        \\so neither this nor earlier edits can be undone. To delete rows undoably, use edit_tai_sequence.
        \\Returns the state after clearing.
        ,
        .annotations = .destructive_idempotent_change,
    },
    .function = mcp.onMainThread(clearTaiSequence),
});

pub const import_tai_from_recording = sdk.mcp.Tool(mcp.Context).from(sdk.mcp.NoArguments, TaiState, .{
    .metadata = .{
        .name = "import_tai_from_recording",
        .title = "Import Tool Assisted Input From Recording",
        .description =
        \\Replaces the tool assisted input sequence with the inputs of both players from every frame of the recording
        \\and clears the undo history, so neither this nor earlier edits can be undone.
        \\Fails when the recording has no frames. Returns the state after importing.
        ,
        .annotations = .destructive_idempotent_change,
    },
    .function = mcp.onMainThread(importTaiFromRecording),
});

pub const play_tai = sdk.mcp.Tool(mcp.Context).from(PlayArguments, TaiState, .{
    .metadata = .{
        .name = "play_tai",
        .title = "Play Tool Assisted Input",
        .description =
        \\Plays the tool assisted input sequence. The given play settings are changed like with set_tai_settings
        \\before playing and stay changed. Settings that are not given keep their current values, see get_tai_state.
        \\Restore slot defaults to none, so a save state is only restored when it is given.
        \\With wait, returns when playing ends and fails when it did not finish, for example because it was stopped,
        \\the restore failed or tool assisted input is not allowed here. Without wait, returns once playing started.
        \\Repeat never finishes, so it requires wait to be false. Returns the state after playing or starting.
        ,
        .annotations = .change,
    },
    .function = playTai,
});

pub const stop_tai = sdk.mcp.Tool(mcp.Context).from(sdk.mcp.NoArguments, TaiState, .{
    .metadata = .{
        .name = "stop_tai",
        .title = "Stop Tool Assisted Input",
        .description =
        \\Stops playing the tool assisted input sequence. Returns the state after stopping.
        ,
        .annotations = .idempotent_change,
    },
    .function = mcp.onMainThread(stopTai),
});

const Range = core.ToolAssistedInput.PlayConfig.Range;
const RecordingMode = core.TaiRecordingCoordinator.Mode;
const SequenceItem = core.ToolAssistedInput.SequenceItem;

const RestoreSlot = enum {
    none,
    slot_1,
    slot_2,
    slot_3,
    slot_4,
    slot_5,
    slot_6,
    slot_7,
    slot_8,
    slot_9,
    slot_10,

    const Self = @This();

    fn toSaveStateSlot(self: Self) ?core.SaveStateSlot {
        return switch (self) {
            .none => null,
            inline else => |slot| @field(core.SaveStateSlot, @tagName(slot)),
        };
    }

    fn fromSaveStateSlot(slot_maybe: ?core.SaveStateSlot) Self {
        const slot = slot_maybe orelse return .none;
        return switch (slot) {
            inline else => |value| @field(Self, @tagName(value)),
        };
    }
};

const SettingsArguments = struct {
    enable_player_1: ?bool = null,
    enable_player_2: ?bool = null,
    range: ?Range = null,
    repeat: ?bool = null,
    fast_simulation: ?bool = null,
    restore_slot: ?RestoreSlot = null,
    recording_mode: ?RecordingMode = null,
};

const PlayArguments = struct {
    enable_player_1: ?bool = null,
    enable_player_2: ?bool = null,
    range: ?Range = null,
    repeat: ?bool = null,
    fast_simulation: ?bool = null,
    restore_slot: RestoreSlot = .none,
    recording_mode: ?RecordingMode = null,
    wait: bool = true,
};

const GetSequenceArguments = struct {
    start: usize = 0,
    limit: usize = 600,
};

const EditSequenceArguments = struct {
    rows: []const SequenceItem,
    start: usize = 0,
    delete_count: ?usize = null,
};

const EditRangeArguments = struct {
    start: usize = 0,
    delete_count: ?usize = null,
};

const SelectRowsArguments = struct {
    first_row: usize,
    last_row: ?usize = null,
    players: Players = .both,

    const Players = enum {
        player_1,
        player_2,
        both,
    };
};

const TaiState = struct {
    mode: Mode,
    next_row: ?usize,
    sequence_length: usize,
    settings: Settings,
    selection: Selection,
    can_undo: bool,
    can_redo: bool,

    const Self = @This();
    const Mode = enum {
        idle,
        playing,
    };
    const Settings = struct {
        enable_player_1: bool,
        enable_player_2: bool,
        range: Range,
        repeat: bool,
        fast_simulation: bool,
        restore_slot: RestoreSlot,
        recording_mode: RecordingMode,
    };
    const Selection = struct {
        first_row: usize,
        last_row: usize,
        player_1: bool,
        player_2: bool,
    };

    fn fromCore(core_instance: *const core.Core) Self {
        const tai = &core_instance.tool_assisted_input;
        const config = &tai.play_config;
        const selection = &core_instance.tai_editor.selection;
        return .{
            .mode = switch (tai.mode) {
                .idle => .idle,
                .play => .playing,
            },
            .next_row = switch (tai.mode) {
                .idle => null,
                .play => |*play| play.current_index,
            },
            .sequence_length = tai.sequence.items.len,
            .settings = .{
                .enable_player_1 = config.enable_player_1,
                .enable_player_2 = config.enable_player_2,
                .range = config.range,
                .repeat = config.repeat,
                .fast_simulation = config.fast_simulation,
                .restore_slot = .fromSaveStateSlot(config.restore_slot),
                .recording_mode = core_instance.tai_recording_coordinator.mode,
            },
            .selection = .{
                .first_row = selection.getMinIndex(),
                .last_row = selection.getMaxIndex(),
                .player_1 = selection.isPlayerIdInside(.player_1),
                .player_2 = selection.isPlayerIdInside(.player_2),
            },
            .can_undo = core_instance.tai_editor.canUndo(),
            .can_redo = core_instance.tai_editor.canRedo(),
        };
    }
};

const SequenceOutput = struct {
    start: usize,
    total: usize,
    rows: []const SequenceItem,
};

const EditOutput = struct {
    start: usize,
    deleted: usize,
    inserted: usize,
    sequence_length: usize,
};

fn getTaiState(context: *mcp.GameContext, _: *const sdk.mcp.NoArguments) anyerror!TaiState {
    return .fromCore(context.core);
}

fn setTaiSettings(context: *mcp.GameContext, arguments: *const SettingsArguments) anyerror!TaiState {
    applySettings(context.core, arguments) catch |err| {
        sdk.misc.error_context.append("Failed to change the tool assisted input settings.", .{});
        return err;
    };
    return .fromCore(context.core);
}

fn applySettings(core_instance: *core.Core, arguments: *const SettingsArguments) !void {
    if (arguments.restore_slot) |restore_slot| {
        if (restore_slot.toSaveStateSlot()) |slot| {
            if (core_instance.save_states.states.get(slot) == null) {
                sdk.misc.error_context.new("Save state {t} is empty.", .{slot});
                return error.EmptySlot;
            }
        }
    }
    const config = &core_instance.tool_assisted_input.play_config;
    if (arguments.enable_player_1) |value| config.enable_player_1 = value;
    if (arguments.enable_player_2) |value| config.enable_player_2 = value;
    if (arguments.range) |value| config.range = value;
    if (arguments.repeat) |value| config.repeat = value;
    if (arguments.fast_simulation) |value| config.fast_simulation = value;
    if (arguments.restore_slot) |value| config.restore_slot = value.toSaveStateSlot();
    if (arguments.recording_mode) |value| core_instance.tai_recording_coordinator.mode = value;
}

fn getTaiSequence(context: *mcp.GameContext, arguments: *const GetSequenceArguments) anyerror!SequenceOutput {
    const items = context.core.tool_assisted_input.sequence.items;
    const start = @min(arguments.start, items.len);
    const len = @min(arguments.limit, items.len - start);
    const rows = context.allocator.dupe(SequenceItem, items[start..][0..len]) catch |err| {
        sdk.misc.error_context.new("Failed to allocate memory for {} rows.", .{len});
        return err;
    };
    return .{ .start = start, .total = items.len, .rows = rows };
}

fn deinitSequenceOutput(context: *mcp.Context, output: *SequenceOutput) void {
    context.allocator.free(output.rows);
}

fn editTaiSequenceRaw(context: *mcp.Context, body: []const u8) anyerror!EditOutput {
    const range = sdk.mcp.json_rpc.readParams(struct { arguments: EditRangeArguments }, body) catch |err| {
        sdk.misc.error_context.append("Failed to read start and delete_count. ({s})", .{@errorName(err)});
        return error.InvalidArguments;
    };
    var rows = readRows(context.allocator, body) catch |err| {
        sdk.misc.error_context.append("Failed to read rows. ({s})", .{@errorName(err)});
        return error.InvalidArguments;
    };
    defer rows.deinit(context.allocator);
    return mcp.onMainThread(editTaiSequence)(context, &.{
        .rows = rows.items,
        .start = range.arguments.start,
        .delete_count = range.arguments.delete_count,
    });
}

fn readRows(allocator: std.mem.Allocator, body: []const u8) !std.ArrayList(SequenceItem) {
    var reader = std.Io.Reader.fixed(body);
    var scratch_buffer: [1024]u8 = undefined;
    var scratch_allocator = std.heap.FixedBufferAllocator.init(&scratch_buffer);
    var json_reader = std.json.Reader.init(scratch_allocator.allocator(), &reader);
    defer json_reader.deinit();
    sdk.mcp.json_rpc.seekParam(&json_reader, scratch_allocator.allocator(), &.{ "arguments", "rows" }) catch |err| {
        sdk.misc.error_context.append("Failed to find rows.", .{});
        return err;
    };
    return sdk.io.readLargeJsonArrayInner(
        SequenceItem,
        allocator,
        &json_reader,
        scratch_allocator.allocator(),
        null,
        &.strict,
    ) catch |err| {
        sdk.misc.error_context.append("Failed to read the array of rows.", .{});
        return err;
    };
}

fn editTaiSequence(context: *mcp.GameContext, arguments: *const EditSequenceArguments) anyerror!EditOutput {
    const tai = &context.core.tool_assisted_input;
    const editor = &context.core.tai_editor;
    const len = tai.sequence.items.len;
    if (arguments.start > len) {
        sdk.misc.error_context.new(
            "Start {} is after the end of the sequence with {} rows.",
            .{ arguments.start, len },
        );
        return error.StartOutOfRange;
    }
    const delete_count = @min(arguments.delete_count orelse len, len - arguments.start);
    const rows = arguments.rows;
    editor.selection = .{
        .start = .{ .index = arguments.start, .player_id = .player_1 },
        .end = .{ .index = arguments.start + (delete_count -| 1), .player_id = .player_2 },
    };
    const pasted = switch (delete_count) {
        0 => editor.pasteRows(.insert, rows, len),
        else => editor.pasteRows(.replace_selection, rows, len),
    };
    pasted catch |err| {
        sdk.misc.error_context.append("Failed to edit the tool assisted input sequence.", .{});
        return err;
    };
    editor.commit(tai) catch |err| {
        sdk.misc.error_context.append("Failed to commit the edit of the tool assisted input sequence.", .{});
        return err;
    };
    return .{
        .start = arguments.start,
        .deleted = delete_count,
        .inserted = rows.len,
        .sequence_length = tai.sequence.items.len,
    };
}

fn undoTaiEdit(context: *mcp.GameContext, _: *const sdk.mcp.NoArguments) anyerror!TaiState {
    context.core.tai_editor.undo(&context.core.tool_assisted_input) catch |err| {
        sdk.misc.error_context.append("Failed to undo the last tool assisted input edit.", .{});
        return err;
    };
    return .fromCore(context.core);
}

fn redoTaiEdit(context: *mcp.GameContext, _: *const sdk.mcp.NoArguments) anyerror!TaiState {
    context.core.tai_editor.redo(&context.core.tool_assisted_input) catch |err| {
        sdk.misc.error_context.append("Failed to redo the last undone tool assisted input edit.", .{});
        return err;
    };
    return .fromCore(context.core);
}

fn selectTaiRows(context: *mcp.GameContext, arguments: *const SelectRowsArguments) anyerror!TaiState {
    const last_row = arguments.last_row orelse arguments.first_row;
    const len = context.core.tool_assisted_input.sequence.items.len;
    if (arguments.first_row > last_row or last_row >= len) {
        sdk.misc.error_context.new(
            "Rows {} to {} are not inside of the sequence with {} rows.",
            .{ arguments.first_row, last_row, len },
        );
        return error.RowsOutOfRange;
    }
    context.core.tai_editor.selection = .{
        .start = .{
            .index = arguments.first_row,
            .player_id = switch (arguments.players) {
                .player_1, .both => .player_1,
                .player_2 => .player_2,
            },
        },
        .end = .{
            .index = last_row,
            .player_id = switch (arguments.players) {
                .player_1 => .player_1,
                .player_2, .both => .player_2,
            },
        },
    };
    return .fromCore(context.core);
}

fn clearTaiSequence(context: *mcp.GameContext, _: *const sdk.mcp.NoArguments) anyerror!TaiState {
    context.core.tai_editor.clear(&context.core.tool_assisted_input);
    return .fromCore(context.core);
}

fn importTaiFromRecording(context: *mcp.GameContext, _: *const sdk.mcp.NoArguments) anyerror!TaiState {
    const controller = &context.core.controller;
    if (controller.getTotalFrames() == 0) {
        sdk.misc.error_context.new("The recording has no frames to import.", .{});
        return error.EmptyRecording;
    }
    context.core.tai_editor.importFromRecording(&context.core.tool_assisted_input, controller) catch |err| {
        sdk.misc.error_context.append("Failed to import the inputs of the recording.", .{});
        return err;
    };
    return .fromCore(context.core);
}

fn playTai(context: *mcp.Context, arguments: *const PlayArguments) anyerror!TaiState {
    const operation_id = mcp.onMainThread(startPlaying)(context, arguments) catch |err| {
        sdk.misc.error_context.append("Failed to play tool assisted input.", .{});
        return err;
    };
    if (!arguments.wait) {
        return mcp.onMainThread(getTaiState)(context, &.{}) catch |err| {
            sdk.misc.error_context.append("Failed to get the tool assisted input state after starting to play.", .{});
            return err;
        };
    }
    return mcp.waitForOperation(context, operation_id, .tool_assisted_input, getTaiState) catch |err| {
        sdk.misc.error_context.append("Failed to play tool assisted input.", .{});
        return err;
    };
}

fn startPlaying(context: *mcp.GameContext, arguments: *const PlayArguments) anyerror!core.OperationId {
    const tai = &context.core.tool_assisted_input;
    const repeat = arguments.repeat orelse tai.play_config.repeat;
    if (repeat and arguments.wait) {
        sdk.misc.error_context.new("Playing with repeat never finishes. Set wait to false to start without waiting.", .{});
        return error.RepeatWithWait;
    }
    applySettings(context.core, &.{
        .enable_player_1 = arguments.enable_player_1,
        .enable_player_2 = arguments.enable_player_2,
        .range = arguments.range,
        .repeat = arguments.repeat,
        .fast_simulation = arguments.fast_simulation,
        .restore_slot = arguments.restore_slot,
        .recording_mode = arguments.recording_mode,
    }) catch |err| {
        sdk.misc.error_context.append("Failed to change the tool assisted input settings.", .{});
        return err;
    };
    return tai.play(&context.core.tai_editor.selection) catch |err| {
        sdk.misc.error_context.append("Failed to start playing.", .{});
        return err;
    };
}

fn stopTai(context: *mcp.GameContext, _: *const sdk.mcp.NoArguments) anyerror!TaiState {
    context.core.tool_assisted_input.stop();
    return .fromCore(context.core);
}

const testing = std.testing;

test "getTaiState should return the state of tool assisted input" {
    var testing_context = mcp.TestingContext.init(.{});
    defer testing_context.deinit();
    const core_instance = &testing_context.core;
    try core_instance.tool_assisted_input.sequence.appendSlice(testing.allocator, &.{ .{}, .{}, .{} });
    core_instance.tool_assisted_input.play_config.repeat = true;
    core_instance.tai_recording_coordinator.mode = .only_record;
    core_instance.tai_editor.selection = .{
        .start = .{ .index = 2, .player_id = .player_2 },
        .end = .{ .index = 1, .player_id = .player_2 },
    };
    var context = testing_context.getGameContext();

    try testing.expectEqual(TaiState{
        .mode = .idle,
        .next_row = null,
        .sequence_length = 3,
        .settings = .{
            .enable_player_1 = true,
            .enable_player_2 = true,
            .range = .sequence,
            .repeat = true,
            .fast_simulation = false,
            .restore_slot = .none,
            .recording_mode = .only_record,
        },
        .selection = .{ .first_row = 1, .last_row = 2, .player_1 = false, .player_2 = true },
        .can_undo = false,
        .can_redo = false,
    }, try getTaiState(&context, &.{}));
}

test "setTaiSettings should change only the given settings and fail without changes on an empty restore slot" {
    var testing_context = mcp.TestingContext.init(.{});
    defer testing_context.deinit();
    const core_instance = &testing_context.core;
    core_instance.save_states.states.set(.slot_3, .{ .snapshot = .{ .id = 0, .frame_pipeline = .{}, .previous_frame_pipeline = .{} } });
    var context = testing_context.getGameContext();

    const state = try setTaiSettings(&context, &.{ .enable_player_2 = false, .range = .selection, .restore_slot = .slot_3 });
    try testing.expectEqual(TaiState.Settings{
        .enable_player_1 = true,
        .enable_player_2 = false,
        .range = .selection,
        .repeat = false,
        .fast_simulation = false,
        .restore_slot = .slot_3,
        .recording_mode = .do_not_record,
    }, state.settings);

    defer sdk.misc.error_context.clear();
    try testing.expectError(error.EmptySlot, setTaiSettings(&context, &.{ .repeat = true, .restore_slot = .slot_4 }));
    const message = try testing.allocator.print("{f}", .{sdk.misc.error_context});
    defer testing.allocator.free(message);
    try testing.expectEqualStrings(
        \\1) Failed to change the tool assisted input settings.
        \\2) Save state slot_4 is empty.
        \\
    , message);
    try testing.expectEqual(false, core_instance.tool_assisted_input.play_config.repeat);
    try testing.expectEqual(.slot_3, core_instance.tool_assisted_input.play_config.restore_slot);

    _ = try setTaiSettings(&context, &.{ .restore_slot = .none });
    try testing.expectEqual(null, core_instance.tool_assisted_input.play_config.restore_slot);
}

test "getTaiSequence should copy at most limit rows starting at start" {
    var testing_context = mcp.TestingContext.init(.{});
    defer testing_context.deinit();
    try testing_context.core.tool_assisted_input.sequence.appendSlice(testing.allocator, &.{
        .{ .player_1 = .{ .button_1 = true } },
        .{ .player_1 = .{ .button_2 = true } },
        .{ .player_1 = .{ .button_3 = true } },
    });
    var game_context = testing_context.getGameContext();
    var context = testing_context.getContext();

    var output = try getTaiSequence(&game_context, &.{ .start = 1, .limit = 5 });
    defer deinitSequenceOutput(&context, &output);
    try testing.expectEqual(1, output.start);
    try testing.expectEqual(3, output.total);
    try testing.expectEqualSlices(SequenceItem, &.{
        .{ .player_1 = .{ .button_2 = true } },
        .{ .player_1 = .{ .button_3 = true } },
    }, output.rows);
}

test "editTaiSequence should replace, insert and delete rows as one undoable edit each" {
    var testing_context = mcp.TestingContext.init(.{});
    defer testing_context.deinit();
    const sequence = &testing_context.core.tool_assisted_input.sequence;
    try sequence.appendSlice(testing.allocator, &.{ .{}, .{} });
    var context = testing_context.getGameContext();

    try testing.expectEqual(EditOutput{ .start = 0, .deleted = 2, .inserted = 3, .sequence_length = 3 }, try editTaiSequence(&context, &.{
        .rows = &[_]SequenceItem{
            .{ .player_1 = .{ .button_1 = true } },
            .{ .player_1 = .{ .button_2 = true } },
            .{ .player_1 = .{ .button_3 = true } },
        },
    }));
    try testing.expectEqual(EditOutput{ .start = 1, .deleted = 0, .inserted = 1, .sequence_length = 4 }, try editTaiSequence(&context, &.{
        .rows = &[_]SequenceItem{.{ .player_2 = .{ .heat = true } }},
        .start = 1,
        .delete_count = 0,
    }));
    try testing.expectEqual(EditOutput{ .start = 2, .deleted = 2, .inserted = 0, .sequence_length = 2 }, try editTaiSequence(&context, &.{
        .rows = &.{},
        .start = 2,
        .delete_count = 10,
    }));
    try testing.expectEqualSlices(SequenceItem, &.{
        .{ .player_1 = .{ .button_1 = true } },
        .{ .player_2 = .{ .heat = true } },
    }, sequence.items);

    const undone_state = try undoTaiEdit(&context, &.{});
    try testing.expectEqual(4, undone_state.sequence_length);
    try testing.expectEqual(TaiState.Selection{ .first_row = 2, .last_row = 3, .player_1 = true, .player_2 = true }, undone_state.selection);
    const redone_state = try redoTaiEdit(&context, &.{});
    try testing.expectEqual(2, redone_state.sequence_length);
}

test "editTaiSequence should fail without changes when start is after the end of the sequence" {
    var testing_context = mcp.TestingContext.init(.{});
    defer testing_context.deinit();
    try testing_context.core.tool_assisted_input.sequence.appendSlice(testing.allocator, &.{ .{}, .{} });
    var context = testing_context.getGameContext();
    defer sdk.misc.error_context.clear();

    try testing.expectError(error.StartOutOfRange, editTaiSequence(&context, &.{ .rows = &.{}, .start = 3 }));
    const message = try testing.allocator.print("{f}", .{sdk.misc.error_context});
    defer testing.allocator.free(message);
    try testing.expectEqualStrings("1) Start 3 is after the end of the sequence with 2 rows.\n", message);
    try testing.expectEqual(false, testing_context.core.tai_editor.canUndo());
}

test "undoTaiEdit should fail when there is nothing to undo" {
    var testing_context = mcp.TestingContext.init(.{});
    defer testing_context.deinit();
    var context = testing_context.getGameContext();
    defer sdk.misc.error_context.clear();

    try testing.expectError(error.NothingToUndo, undoTaiEdit(&context, &.{}));
}

test "selectTaiRows should select the rows for the players and fail on rows outside of the sequence" {
    var testing_context = mcp.TestingContext.init(.{});
    defer testing_context.deinit();
    try testing_context.core.tool_assisted_input.sequence.appendSlice(testing.allocator, &.{ .{}, .{}, .{} });
    var context = testing_context.getGameContext();

    const state = try selectTaiRows(&context, &.{ .first_row = 1, .last_row = 2, .players = .player_2 });
    try testing.expectEqual(TaiState.Selection{ .first_row = 1, .last_row = 2, .player_1 = false, .player_2 = true }, state.selection);
    try testing.expectEqual(core.TaiEditor.Selection{
        .start = .{ .index = 1, .player_id = .player_2 },
        .end = .{ .index = 2, .player_id = .player_2 },
    }, testing_context.core.tai_editor.selection);

    const single_state = try selectTaiRows(&context, &.{ .first_row = 0 });
    try testing.expectEqual(TaiState.Selection{ .first_row = 0, .last_row = 0, .player_1 = true, .player_2 = true }, single_state.selection);

    defer sdk.misc.error_context.clear();
    try testing.expectError(error.RowsOutOfRange, selectTaiRows(&context, &.{ .first_row = 2, .last_row = 3 }));
    const message = try testing.allocator.print("{f}", .{sdk.misc.error_context});
    defer testing.allocator.free(message);
    try testing.expectEqualStrings("1) Rows 2 to 3 are not inside of the sequence with 3 rows.\n", message);
    try testing.expectError(error.RowsOutOfRange, selectTaiRows(&context, &.{ .first_row = 2, .last_row = 1 }));
}

test "clearTaiSequence should delete all rows and clear the undo history" {
    var testing_context = mcp.TestingContext.init(.{});
    defer testing_context.deinit();
    var context = testing_context.getGameContext();
    _ = try editTaiSequence(&context, &.{ .rows = &[_]SequenceItem{ .{}, .{} } });

    const state = try clearTaiSequence(&context, &.{});
    try testing.expectEqual(0, state.sequence_length);
    try testing.expectEqual(false, state.can_undo);
}

test "importTaiFromRecording should replace the sequence with the inputs of the recording and clear the undo history" {
    var testing_context = mcp.TestingContext.init(.{});
    defer testing_context.deinit();
    const core_instance = &testing_context.core;
    var frame_1 = model.Frame{};
    frame_1.getPlayerById(.player_1).input = .{ .button_1 = true };
    var frame_2 = model.Frame{};
    frame_2.getPlayerById(.player_2).input = .{ .button_2 = true };
    try core_instance.controller.recording.appendSlice(testing.allocator, &.{ frame_1, frame_2 });
    var context = testing_context.getGameContext();
    _ = try editTaiSequence(&context, &.{ .rows = &[_]SequenceItem{.{}} });

    const state = try importTaiFromRecording(&context, &.{});
    try testing.expectEqual(false, state.can_undo);
    try testing.expectEqualSlices(SequenceItem, &.{
        .{ .player_1 = .{ .button_1 = true } },
        .{ .player_2 = .{ .button_2 = true } },
    }, core_instance.tool_assisted_input.sequence.items);
}

test "importTaiFromRecording should fail without changes when the recording has no frames" {
    var testing_context = mcp.TestingContext.init(.{});
    defer testing_context.deinit();
    var context = testing_context.getGameContext();
    _ = try editTaiSequence(&context, &.{ .rows = &[_]SequenceItem{.{}} });
    defer sdk.misc.error_context.clear();

    try testing.expectError(error.EmptyRecording, importTaiFromRecording(&context, &.{}));
    try testing.expectEqual(1, testing_context.core.tool_assisted_input.sequence.items.len);
    try testing.expectEqual(true, testing_context.core.tai_editor.canUndo());
}

test "startPlaying should apply the settings and play and fail without changes for repeat with wait" {
    var testing_context = mcp.TestingContext.init(.{});
    defer testing_context.deinit();
    const tai = &testing_context.core.tool_assisted_input;
    try tai.sequence.appendSlice(testing.allocator, &.{.{}});
    tai.play_config.restore_slot = .slot_1;
    var context = testing_context.getGameContext();

    defer sdk.misc.error_context.clear();
    try testing.expectError(error.RepeatWithWait, startPlaying(&context, &.{ .repeat = true }));
    try testing.expectEqual(false, tai.play_config.repeat);
    try testing.expect(tai.mode == .idle);

    _ = try startPlaying(&context, &.{ .repeat = true, .fast_simulation = true, .wait = false });
    try testing.expect(tai.mode == .play);
    try testing.expectEqual(true, tai.play_config.repeat);
    try testing.expectEqual(true, tai.play_config.fast_simulation);
    try testing.expectEqual(null, tai.play_config.restore_slot);
}

test "playTai should wait until playing ends and return the state" {
    const PlayTick = struct {
        input_override: game.InputOverride = .{},
        played_frames: usize = 0,

        fn tick(self: *@This(), testing_context: *mcp.TestingContext) !void {
            const core_instance = &testing_context.core;
            if (core_instance.tool_assisted_input.mode != .play) {
                return;
            }
            core_instance.tool_assisted_input.processFrame(
                &self.input_override,
                .practice,
                false,
                &core_instance.save_states,
                &core_instance.tai_editor.selection,
            );
            self.played_frames += 1;
        }
    };
    var testing_context = mcp.TestingContext.init(.{});
    defer testing_context.deinit();
    try testing_context.core.tool_assisted_input.sequence.appendSlice(testing.allocator, &.{ .{}, .{} });

    var play_tick = PlayTick{};
    const playing = try testing_context.runOnServerThread(playTai, &.{}, &play_tick, PlayTick.tick);
    const state = try playing.result;
    try testing.expectEqual(.idle, state.mode);
    try testing.expectEqual(3, play_tick.played_frames);
}

test "playTai should fail with the reason when playing does not finish" {
    const Functions = struct {
        fn stopPlaying(_: void, testing_context: *mcp.TestingContext) !void {
            testing_context.core.tool_assisted_input.stop();
        }
    };
    var testing_context = mcp.TestingContext.init(.{});
    defer testing_context.deinit();
    try testing_context.core.tool_assisted_input.sequence.appendSlice(testing.allocator, &.{ .{}, .{} });

    const playing = try testing_context.runOnServerThread(playTai, &.{}, {}, Functions.stopPlaying);
    try testing.expectError(error.Canceled, playing.result);
    const message = try testing.allocator.print("{f}", .{playing.error_context});
    defer testing.allocator.free(message);
    try testing.expectEqualStrings(
        \\1) Failed to play tool assisted input.
        \\2) Failed to complete the operation.
        \\3) Playing was stopped.
        \\
    , message);
}

test "editTaiSequenceRaw should read any number of rows and the range from the request body" {
    const Body = struct { text: []const u8 };
    const Functions = struct {
        fn edit(context: *mcp.Context, body: *const Body) anyerror!EditOutput {
            return editTaiSequenceRaw(context, body.text);
        }
    };
    var body = std.Io.Writer.Allocating.init(testing.allocator);
    defer body.deinit();
    try body.writer.writeAll(
        \\{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"edit_tai_sequence","arguments":{"start":0,"rows":[
    );
    for (0..5000) |index| {
        try body.writer.writeAll(if (index == 0) "" else ",");
        try body.writer.writeAll(
            \\{"player_1":"df1+2"}
        );
    }
    try body.writer.writeAll("]}}}");
    var testing_context = mcp.TestingContext.init(.{});
    defer testing_context.deinit();

    const run = try testing_context.runOnServerThread(Functions.edit, &.{ .text = body.written() }, {}, null);
    try testing.expectEqual(EditOutput{ .start = 0, .deleted = 0, .inserted = 5000, .sequence_length = 5000 }, try run.result);
    try testing.expectEqual(
        SequenceItem{ .player_1 = .{ .down = true, .forward = true, .button_1 = true, .button_2 = true } },
        testing_context.core.tool_assisted_input.sequence.items[4999],
    );
}

test "editTaiSequenceRaw should fail with invalid arguments when a row can not be read" {
    const Body = struct { text: []const u8 };
    const Functions = struct {
        fn edit(context: *mcp.Context, body: *const Body) anyerror!EditOutput {
            return editTaiSequenceRaw(context, body.text);
        }
    };
    var testing_context = mcp.TestingContext.init(.{});
    defer testing_context.deinit();

    const run = try testing_context.runOnServerThread(Functions.edit, &.{
        .text =
        \\{"params":{"arguments":{"rows":[{"player_1":"df+x"}]}}}
        ,
    }, {}, null);
    try testing.expectError(error.InvalidArguments, run.result);
    try testing.expectEqual(0, testing_context.core.tool_assisted_input.sequence.items.len);
}
