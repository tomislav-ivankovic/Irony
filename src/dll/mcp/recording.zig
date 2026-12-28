const std = @import("std");
const build_info = @import("build_info");
const sdk = @import("../../sdk/root.zig");
const core = @import("../core/root.zig");
const game = @import("../game/root.zig");
const model = @import("../model/root.zig");
const mcp = @import("root.zig");

pub const get_recording_state = sdk.mcp.Tool(mcp.Context).from(NoArguments, RecordingState, .{
    .metadata = .{
        .name = "get_recording_state",
        .title = "Get Recording State",
        .description =
        \\Returns the state of the recording: what is happening to it, its length in frames,
        \\the current frame, the playback speed, its file and whether it has unsaved changes.
        \\Mode live shows the game as it happens, recording inserts the frames of the game into the recording,
        \\and the other modes show frames from the recording.
        ,
        .annotations = .query,
    },
    .function = mcp.onMainThread(getRecordingState),
});

pub const start_recording = sdk.mcp.Tool(mcp.Context).from(NoArguments, RecordingState, .{
    .metadata = .{
        .name = "start_recording",
        .title = "Start Recording",
        .description =
        \\Starts recording frames of the game.
        \\New frames are inserted after the current frame, or before it when it is the first frame.
        \\Without a current frame, they are appended.
        \\Returns the recording state after the change.
        ,
        .annotations = .idempotent_change,
    },
    .function = mcp.onMainThread(startRecording),
});

pub const play_recording = sdk.mcp.Tool(mcp.Context).from(NoArguments, RecordingState, .{
    .metadata = .{
        .name = "play_recording",
        .title = "Play Recording",
        .description =
        \\Plays the recording from the current frame. When live, plays from the start.
        \\When recording, plays from where the recording started. When paused at the last frame, plays from the start.
        \\With a negative playback speed, start and end are swapped.
        \\Fails when the recording is empty. Returns the recording state after the change.
        ,
        .annotations = .idempotent_change,
    },
    .function = mcp.onMainThread(playRecording),
});

pub const pause_recording = sdk.mcp.Tool(mcp.Context).from(NoArguments, RecordingState, .{
    .metadata = .{
        .name = "pause_recording",
        .title = "Pause Recording",
        .description =
        \\Pauses the recording at the current frame. When live, pauses at the first frame.
        \\Fails when the recording is empty. Returns the recording state after the change.
        ,
        .annotations = .idempotent_change,
    },
    .function = mcp.onMainThread(pauseRecording),
});

pub const go_live = sdk.mcp.Tool(mcp.Context).from(NoArguments, RecordingState, .{
    .metadata = .{
        .name = "go_live",
        .title = "Go Live",
        .description =
        \\Stops recording, playing or pausing and shows the game as it happens. Keeps the recorded frames.
        \\Returns the recording state after the change.
        ,
        .annotations = .idempotent_change,
    },
    .function = mcp.onMainThread(goLive),
});

pub const go_to_frame = sdk.mcp.Tool(mcp.Context).from(GoToFrameArguments, RecordingState, .{
    .metadata = .{
        .name = "go_to_frame",
        .title = "Go To Frame",
        .description =
        \\Makes the frame with the given zero-based index the current frame of the recording.
        \\Pauses when live or recording, and keeps playing when playing.
        \\Returns the recording state after the change.
        ,
        .annotations = .idempotent_change,
    },
    .function = mcp.onMainThread(goToFrame),
});

pub const set_playback_speed = sdk.mcp.Tool(mcp.Context).from(SetPlaybackSpeedArguments, RecordingState, .{
    .metadata = .{
        .name = "set_playback_speed",
        .title = "Set Playback Speed",
        .description =
        \\Sets the playback speed of the recording, where 1 is real time and negative speeds play backward.
        \\Returns the recording state after the change.
        ,
        .annotations = .idempotent_change,
    },
    .function = mcp.onMainThread(setPlaybackSpeed),
});

pub const clear_recording = sdk.mcp.Tool(mcp.Context).from(NoArguments, RecordingState, .{
    .metadata = .{
        .name = "clear_recording",
        .title = "Clear Recording",
        .description =
        \\Deletes all frames of the recording, including unsaved ones, forgets its file and goes live.
        \\Returns the recording state after the change.
        ,
        .annotations = .{
            .read_only = false,
            .destructive = true,
            .idempotent = true,
            .open_world = false,
        },
    },
    .function = mcp.onMainThread(clearRecording),
});

pub const list_recordings = sdk.mcp.Tool(mcp.Context).from(ListRecordingsArguments, RecordingFiles, .{
    .metadata = .{
        .name = "list_recordings",
        .title = "List Recordings",
        .description =
        \\Lists the files ending with .irony, .json or .json.zstd inside Irony's recordings directory
        \\with their sizes in bytes, sorted by name. Order is descending by default,
        \\which lists recordings named by date and time newest first.
        \\The other recording file tools only work with files inside this directory.
        \\Returns one page of at most 100 files: skips offset files and lists up to limit files after them.
        \\Total is the number of all matching files. Name contains filters by file name, ignoring case.
        ,
        .annotations = .query,
    },
    .function = listRecordings,
});

pub const save_recording = sdk.mcp.Tool(mcp.Context).from(SaveRecordingArguments, RecordingState, .{
    .metadata = .{
        .name = "save_recording",
        .title = "Save Recording",
        .description =
        \\Saves the recording to a file with the given name inside Irony's recordings directory
        \\and waits until saving completes. The file name must end with .irony, .json or .json.zstd,
        \\which also selects the file format. Fails when the file already exists, unless overwrite is true.
        \\Pauses at the current frame, which stops recording or playing. Goes live when there is no current frame.
        \\Returns the recording state after saving.
        ,
        .annotations = .{
            .read_only = false,
            .destructive = true,
            .idempotent = true,
            .open_world = false,
        },
    },
    .function = saveRecording,
});

pub const load_recording = sdk.mcp.Tool(mcp.Context).from(LoadRecordingArguments, RecordingState, .{
    .metadata = .{
        .name = "load_recording",
        .title = "Load Recording",
        .description =
        \\Replaces the recording with the one from the file with the given name inside Irony's recordings directory
        \\and waits until loading completes. Fails when the current recording has unsaved changes,
        \\unless discard_unsaved_changes is true. Pauses at the last frame of the loaded recording.
        \\Keeps the current recording when loading fails. Returns the recording state after loading.
        ,
        .annotations = .{
            .read_only = false,
            .destructive = true,
            .idempotent = true,
            .open_world = false,
        },
    },
    .function = loadRecording,
});

pub const delete_recording = sdk.mcp.Tool(mcp.Context).from(FileNameArguments, FileNameArguments, .{
    .metadata = .{
        .name = "delete_recording",
        .title = "Delete Recording",
        .description =
        \\Deletes the file with the given name from Irony's recordings directory.
        \\Does not change the recording that is currently open in Irony.
        ,
        .annotations = .{
            .read_only = false,
            .destructive = true,
            .idempotent = true,
            .open_world = false,
        },
    },
    .function = deleteRecording,
});

const NoArguments = struct {};

const GoToFrameArguments = struct {
    frame_index: usize,
};

const SetPlaybackSpeedArguments = struct {
    speed: f32,
};

const RecordingState = struct {
    mode: Mode,
    total_frames: usize,
    current_frame_index: ?usize,
    playback_speed: f32,
    file_path: ?FilePath,
    contains_unsaved_changes: bool,

    const Self = @This();
    const FilePath = sdk.misc.BoundedString(sdk.os.max_file_path_length);
    const Mode = enum {
        live,
        recording,
        paused,
        playing,
        scrubbing,
        loading,
        saving,
    };

    fn fromController(controller: *const core.Controller) Self {
        return .{
            .mode = switch (controller.mode) {
                .live => .live,
                .record => .recording,
                .pause => .paused,
                .playback => .playing,
                .scrub => .scrubbing,
                .load => .loading,
                .save => .saving,
            },
            .total_frames = controller.getTotalFrames(),
            .current_frame_index = controller.getCurrentFrameIndex(),
            .playback_speed = controller.playback_speed,
            .file_path = if (controller.getFilePath()) |path| .fromUntrusted(path) else null,
            .contains_unsaved_changes = controller.contains_unsaved_changes,
        };
    }
};

const recordings_directory = "recordings";

const FileName = sdk.misc.BoundedString(sdk.os.max_file_path_length);

const FileNameArguments = struct {
    file_name: FileName,
};

const SaveRecordingArguments = struct {
    file_name: FileName,
    overwrite: bool = false,
};

const LoadRecordingArguments = struct {
    file_name: FileName,
    discard_unsaved_changes: bool = false,
};

const OperationArguments = struct {
    operation_id: core.Controller.OperationId,
};

const ListRecordingsArguments = struct {
    offset: usize = 0,
    limit: usize = RecordingFiles.Files.max_len,
    name_contains: ?FileName = null,
    order: Order = .descending,

    const Order = enum {
        ascending,
        descending,
    };
};

const RecordingFiles = struct {
    recordings: Files,
    total: usize,

    const Files = sdk.misc.BoundedArray(100, File, .{}, false);
    const File = struct {
        file_name: FileName = .empty,
        size: u64 = 0,
    };
};

const PathBuffer = [sdk.os.max_file_path_length]u8;

fn getRecordingState(context: *mcp.GameContext, _: *const NoArguments) anyerror!RecordingState {
    return .fromController(&context.core.controller);
}

fn startRecording(context: *mcp.GameContext, _: *const NoArguments) anyerror!RecordingState {
    const controller = &context.core.controller;
    controller.record();
    return expectMode(controller, .recording, "start recording");
}

fn playRecording(context: *mcp.GameContext, _: *const NoArguments) anyerror!RecordingState {
    const controller = &context.core.controller;
    controller.play();
    return expectMode(controller, .playing, "play the recording");
}

fn pauseRecording(context: *mcp.GameContext, _: *const NoArguments) anyerror!RecordingState {
    const controller = &context.core.controller;
    controller.pause();
    return expectMode(controller, .paused, "pause the recording");
}

fn goLive(context: *mcp.GameContext, _: *const NoArguments) anyerror!RecordingState {
    const controller = &context.core.controller;
    controller.stop();
    return expectMode(controller, .live, "go live");
}

fn goToFrame(context: *mcp.GameContext, arguments: *const GoToFrameArguments) anyerror!RecordingState {
    const controller = &context.core.controller;
    const total_frames = controller.getTotalFrames();
    if (arguments.frame_index >= total_frames) {
        sdk.misc.error_context.new(
            "Frame index {} is out of range. The recording has {} frames.",
            .{ arguments.frame_index, total_frames },
        );
        return error.FrameIndexOutOfRange;
    }
    controller.setCurrentFrameIndex(arguments.frame_index);
    const state = RecordingState.fromController(controller);
    if (state.current_frame_index != arguments.frame_index) {
        sdk.misc.error_context.new(
            "Failed to go to frame {}. Mode is {s} with {} frames.",
            .{ arguments.frame_index, @tagName(state.mode), state.total_frames },
        );
        return error.ActionNotAvailable;
    }
    return state;
}

fn setPlaybackSpeed(context: *mcp.GameContext, arguments: *const SetPlaybackSpeedArguments) anyerror!RecordingState {
    if (!std.math.isFinite(arguments.speed)) {
        sdk.misc.error_context.new("Playback speed {d} is not a finite number.", .{arguments.speed});
        return error.PlaybackSpeedNotFinite;
    }
    const controller = &context.core.controller;
    controller.playback_speed = arguments.speed;
    return .fromController(controller);
}

fn clearRecording(context: *mcp.GameContext, _: *const NoArguments) anyerror!RecordingState {
    const controller = &context.core.controller;
    controller.clear();
    const state = RecordingState.fromController(controller);
    if (state.mode != .live or state.total_frames != 0) {
        sdk.misc.error_context.new(
            "Failed to clear the recording. Mode is {s} with {} frames.",
            .{ @tagName(state.mode), state.total_frames },
        );
        return error.ActionNotAvailable;
    }
    return state;
}

fn listRecordings(context: *mcp.Context, arguments: *const ListRecordingsArguments) anyerror!RecordingFiles {
    if (arguments.limit > RecordingFiles.Files.max_len) {
        sdk.misc.error_context.new(
            "Limit {} is too large. The maximum is {}.",
            .{ arguments.limit, RecordingFiles.Files.max_len },
        );
        return error.LimitTooLarge;
    }
    const FoundFile = struct {
        file_name: FileName,
        size: u64,
    };
    var found_files: std.ArrayList(FoundFile) = .empty;
    defer found_files.deinit(context.allocator);
    if (std.Io.Dir.cwd().openDir(context.io, recordings_directory, .{ .iterate = true })) |directory| {
        defer directory.close(context.io);
        var iterator = directory.iterate();
        while (iterator.next(context.io) catch |err| {
            sdk.misc.error_context.new("Failed to list directory: {s}", .{recordings_directory});
            return err;
        }) |entry| {
            if (entry.kind != .file or model.RecordingFormat.fromFilePath(entry.name) == null) {
                continue;
            }
            if (!std.unicode.utf8ValidateSlice(entry.name) or entry.name.len > FileName.max_len) {
                continue;
            }
            if (arguments.name_contains) |*name_contains| {
                if (std.ascii.findIgnoreCase(entry.name, name_contains.asSlice()) == null) {
                    continue;
                }
            }
            const stat = directory.statFile(context.io, entry.name, .{}) catch |err| {
                sdk.misc.error_context.new("Failed to read file information: {s}", .{entry.name});
                return err;
            };
            found_files.append(context.allocator, .{
                .file_name = FileName.fromSlice(entry.name) catch unreachable,
                .size = stat.size,
            }) catch |err| {
                sdk.misc.error_context.new("Failed to collect recording file: {s}", .{entry.name});
                return err;
            };
        }
    } else |err| switch (err) {
        error.FileNotFound => {},
        else => {
            sdk.misc.error_context.new("Failed to open directory: {s}", .{recordings_directory});
            return err;
        },
    }
    std.mem.sort(FoundFile, found_files.items, arguments.order, struct {
        fn call(order: ListRecordingsArguments.Order, a: FoundFile, b: FoundFile) bool {
            return switch (order) {
                .ascending => std.mem.lessThan(u8, a.file_name.asSlice(), b.file_name.asSlice()),
                .descending => std.mem.lessThan(u8, b.file_name.asSlice(), a.file_name.asSlice()),
            };
        }
    }.call);
    var files = RecordingFiles{ .recordings = .empty, .total = found_files.items.len };
    const start = @min(arguments.offset, found_files.items.len);
    const end = @min(start +| arguments.limit, found_files.items.len);
    for (found_files.items[start..end]) |*found_file| {
        files.recordings.append(.{ .file_name = found_file.file_name, .size = found_file.size }) catch unreachable;
    }
    return files;
}

fn saveRecording(context: *mcp.Context, arguments: *const SaveRecordingArguments) anyerror!RecordingState {
    const operation_id = mcp.onMainThread(startSaving)(context, arguments) catch |err| {
        sdk.misc.error_context.append("Failed to save the recording.", .{});
        return err;
    };
    return waitForOperation(context, operation_id) catch |err| {
        sdk.misc.error_context.append("Failed to save the recording.", .{});
        return err;
    };
}

fn startSaving(context: *mcp.GameContext, arguments: *const SaveRecordingArguments) anyerror!core.Controller.OperationId {
    var buffer: PathBuffer = undefined;
    const path = getRecordingPath(&buffer, arguments.file_name.asSlice()) catch |err| {
        sdk.misc.error_context.append("Failed to get the path of the recording.", .{});
        return err;
    };
    if (!arguments.overwrite) {
        const exists = fileExists(context.io, path) catch |err| {
            sdk.misc.error_context.append("Failed to check if the recording already exists.", .{});
            return err;
        };
        if (exists) {
            sdk.misc.error_context.new(
                "Recording {s} already exists. Set overwrite to true to replace it.",
                .{arguments.file_name.asSlice()},
            );
            return error.RecordingAlreadyExists;
        }
    }
    std.Io.Dir.cwd().createDirPath(context.io, recordings_directory) catch |err| {
        sdk.misc.error_context.new("Failed to create directory: {s}", .{recordings_directory});
        return err;
    };
    return context.core.controller.save(context.io, path) catch |err| {
        sdk.misc.error_context.append("Failed to save recording: {s}", .{path});
        return err;
    };
}

fn loadRecording(context: *mcp.Context, arguments: *const LoadRecordingArguments) anyerror!RecordingState {
    const operation_id = mcp.onMainThread(startLoading)(context, arguments) catch |err| {
        sdk.misc.error_context.append("Failed to load the recording.", .{});
        return err;
    };
    return waitForOperation(context, operation_id) catch |err| {
        sdk.misc.error_context.append("Failed to load the recording.", .{});
        return err;
    };
}

fn startLoading(context: *mcp.GameContext, arguments: *const LoadRecordingArguments) anyerror!core.Controller.OperationId {
    const controller = &context.core.controller;
    if (controller.contains_unsaved_changes and !arguments.discard_unsaved_changes) {
        sdk.misc.error_context.new(
            "The current recording has unsaved changes. Save it first or set discard_unsaved_changes to true.",
            .{},
        );
        return error.UnsavedChanges;
    }
    var buffer: PathBuffer = undefined;
    const path = getRecordingPath(&buffer, arguments.file_name.asSlice()) catch |err| {
        sdk.misc.error_context.append("Failed to get the path of the recording.", .{});
        return err;
    };
    return controller.load(context.io, path) catch |err| {
        sdk.misc.error_context.append("Failed to load recording: {s}", .{path});
        return err;
    };
}

fn deleteRecording(context: *mcp.Context, arguments: *const FileNameArguments) anyerror!FileNameArguments {
    var buffer: PathBuffer = undefined;
    const path = getRecordingPath(&buffer, arguments.file_name.asSlice()) catch |err| {
        sdk.misc.error_context.append("Failed to get the path of the recording.", .{});
        return err;
    };
    std.Io.Dir.cwd().deleteFile(context.io, path) catch |err| {
        sdk.misc.error_context.new("Failed to delete file: {s}", .{path});
        return err;
    };
    return arguments.*;
}

fn waitForOperation(context: *mcp.Context, operation_id: core.Controller.OperationId) !RecordingState {
    while (true) {
        const state = mcp.onMainThread(checkOperation)(context, &.{ .operation_id = operation_id }) catch |err| {
            sdk.misc.error_context.append("Failed to complete the operation.", .{});
            return err;
        };
        if (state) |completed_state| {
            return completed_state;
        }
    }
}

fn checkOperation(context: *mcp.GameContext, arguments: *const OperationArguments) anyerror!?RecordingState {
    const controller = &context.core.controller;
    switch (controller.getOperationStatus(arguments.operation_id)) {
        .in_progress => return null,
        .succeeded => return .fromController(controller),
        .failed => |failure| {
            sdk.misc.error_context.restore(&failure.error_context);
            return failure.err;
        },
        .expired => {
            sdk.misc.error_context.new("The outcome of the operation is no longer available.", .{});
            return error.OperationExpired;
        },
    }
}

fn getRecordingPath(buffer: []u8, file_name: []const u8) ![]const u8 {
    if (file_name.len == 0 or std.mem.eql(u8, file_name, ".") or std.mem.eql(u8, file_name, "..")) {
        sdk.misc.error_context.new("Invalid file name: \"{s}\"", .{file_name});
        return error.InvalidFileName;
    }
    for (file_name) |character| {
        if (character < 0x20 or std.mem.findScalar(u8, "/\\:*?\"<>|", character) != null) {
            sdk.misc.error_context.new("File name contains a character that is not allowed: {s}", .{file_name});
            return error.InvalidFileName;
        }
    }
    if (model.RecordingFormat.fromFilePath(file_name) == null) {
        sdk.misc.error_context.new("File name must end with .irony, .json or .json.zstd: {s}", .{file_name});
        return error.UnsupportedFileExtension;
    }
    return std.fmt.bufPrint(buffer, recordings_directory ++ "\\{s}", .{file_name}) catch |err| {
        sdk.misc.error_context.new("File name is too long: {s}", .{file_name});
        return err;
    };
}

fn fileExists(io: std.Io, path: []const u8) !bool {
    std.Io.Dir.cwd().access(io, path, .{}) catch |err| switch (err) {
        error.FileNotFound => return false,
        else => {
            sdk.misc.error_context.new("Failed to check if file exists: {s}", .{path});
            return err;
        },
    };
    return true;
}

fn expectMode(
    controller: *const core.Controller,
    expected_mode: RecordingState.Mode,
    comptime action: []const u8,
) !RecordingState {
    const state = RecordingState.fromController(controller);
    if (state.mode != expected_mode) {
        sdk.misc.error_context.new(
            "Failed to " ++ action ++ ". Mode is {s} with {} frames.",
            .{ @tagName(state.mode), state.total_frames },
        );
        return error.ActionNotAvailable;
    }
    return state;
}

const testing = std.testing;

test "getRecordingState should return the state of the controller" {
    const game_memory = game.Memory(build_info.game).testingInit(.{});
    var core_instance = core.Core.init(testing.allocator);
    defer core_instance.deinit(null);
    const controller = &core_instance.controller;
    try controller.recording.appendSlice(testing.allocator, &.{ .{}, .{}, .{} });
    controller.setCurrentFrameIndex(1);
    controller.playback_speed = 2;
    controller.file_path = try .fromSlice("recording.irony");
    controller.contains_unsaved_changes = true;
    var context = mcp.GameContext{ .io = testing.io, .allocator = testing.allocator, .core = &core_instance, .game_memory = &game_memory };
    const state = try getRecordingState(&context, &.{});
    try testing.expectEqual(.paused, state.mode);
    try testing.expectEqual(3, state.total_frames);
    try testing.expectEqual(1, state.current_frame_index);
    try testing.expectEqual(2, state.playback_speed);
    try testing.expectEqualStrings("recording.irony", state.file_path.?.asSlice());
    try testing.expectEqual(true, state.contains_unsaved_changes);
}

test "getRecordingState should return no current frame and no file path when live without a file" {
    const game_memory = game.Memory(build_info.game).testingInit(.{});
    var core_instance = core.Core.init(testing.allocator);
    defer core_instance.deinit(null);
    var context = mcp.GameContext{ .io = testing.io, .allocator = testing.allocator, .core = &core_instance, .game_memory = &game_memory };
    const state = try getRecordingState(&context, &.{});
    try testing.expectEqual(.live, state.mode);
    try testing.expectEqual(0, state.total_frames);
    try testing.expectEqual(null, state.current_frame_index);
    try testing.expectEqual(null, state.file_path);
}

test "startRecording should start recording" {
    const game_memory = game.Memory(build_info.game).testingInit(.{});
    var core_instance = core.Core.init(testing.allocator);
    defer core_instance.deinit(null);
    var context = mcp.GameContext{ .io = testing.io, .allocator = testing.allocator, .core = &core_instance, .game_memory = &game_memory };
    const state = try startRecording(&context, &.{});
    try testing.expectEqual(.recording, state.mode);
}

test "playRecording should play the recording when it has frames" {
    const game_memory = game.Memory(build_info.game).testingInit(.{});
    var core_instance = core.Core.init(testing.allocator);
    defer core_instance.deinit(null);
    try core_instance.controller.recording.appendSlice(testing.allocator, &.{ .{}, .{} });
    var context = mcp.GameContext{ .io = testing.io, .allocator = testing.allocator, .core = &core_instance, .game_memory = &game_memory };
    const state = try playRecording(&context, &.{});
    try testing.expectEqual(.playing, state.mode);
    try testing.expectEqual(0, state.current_frame_index);
}

test "playRecording should fail when the recording is empty" {
    const game_memory = game.Memory(build_info.game).testingInit(.{});
    var core_instance = core.Core.init(testing.allocator);
    defer core_instance.deinit(null);
    var context = mcp.GameContext{ .io = testing.io, .allocator = testing.allocator, .core = &core_instance, .game_memory = &game_memory };
    defer sdk.misc.error_context.clear();
    try testing.expectError(error.ActionNotAvailable, playRecording(&context, &.{}));
    const message = try testing.allocator.print("{f}", .{sdk.misc.error_context});
    defer testing.allocator.free(message);
    try testing.expectEqualStrings("1) Failed to play the recording. Mode is live with 0 frames.\n", message);
}

test "pauseRecording should pause the recording at the current frame when playing" {
    const game_memory = game.Memory(build_info.game).testingInit(.{});
    var core_instance = core.Core.init(testing.allocator);
    defer core_instance.deinit(null);
    try core_instance.controller.recording.appendSlice(testing.allocator, &.{ .{}, .{}, .{} });
    core_instance.controller.play();
    core_instance.controller.setCurrentFrameIndex(2);
    var context = mcp.GameContext{ .io = testing.io, .allocator = testing.allocator, .core = &core_instance, .game_memory = &game_memory };
    const state = try pauseRecording(&context, &.{});
    try testing.expectEqual(.paused, state.mode);
    try testing.expectEqual(2, state.current_frame_index);
}

test "pauseRecording should fail when the recording is empty" {
    const game_memory = game.Memory(build_info.game).testingInit(.{});
    var core_instance = core.Core.init(testing.allocator);
    defer core_instance.deinit(null);
    var context = mcp.GameContext{ .io = testing.io, .allocator = testing.allocator, .core = &core_instance, .game_memory = &game_memory };
    defer sdk.misc.error_context.clear();
    try testing.expectError(error.ActionNotAvailable, pauseRecording(&context, &.{}));
    const message = try testing.allocator.print("{f}", .{sdk.misc.error_context});
    defer testing.allocator.free(message);
    try testing.expectEqualStrings("1) Failed to pause the recording. Mode is live with 0 frames.\n", message);
}

test "goLive should go live and keep the frames" {
    const game_memory = game.Memory(build_info.game).testingInit(.{});
    var core_instance = core.Core.init(testing.allocator);
    defer core_instance.deinit(null);
    try core_instance.controller.recording.appendSlice(testing.allocator, &.{ .{}, .{} });
    core_instance.controller.pause();
    var context = mcp.GameContext{ .io = testing.io, .allocator = testing.allocator, .core = &core_instance, .game_memory = &game_memory };
    const state = try goLive(&context, &.{});
    try testing.expectEqual(.live, state.mode);
    try testing.expectEqual(2, state.total_frames);
}

test "goToFrame should pause at the frame when live" {
    const game_memory = game.Memory(build_info.game).testingInit(.{});
    var core_instance = core.Core.init(testing.allocator);
    defer core_instance.deinit(null);
    try core_instance.controller.recording.appendSlice(testing.allocator, &.{ .{}, .{}, .{} });
    var context = mcp.GameContext{ .io = testing.io, .allocator = testing.allocator, .core = &core_instance, .game_memory = &game_memory };
    const state = try goToFrame(&context, &.{ .frame_index = 1 });
    try testing.expectEqual(.paused, state.mode);
    try testing.expectEqual(1, state.current_frame_index);
}

test "goToFrame should fail when the frame index is out of range" {
    const game_memory = game.Memory(build_info.game).testingInit(.{});
    var core_instance = core.Core.init(testing.allocator);
    defer core_instance.deinit(null);
    try core_instance.controller.recording.appendSlice(testing.allocator, &.{ .{}, .{}, .{} });
    var context = mcp.GameContext{ .io = testing.io, .allocator = testing.allocator, .core = &core_instance, .game_memory = &game_memory };
    defer sdk.misc.error_context.clear();
    try testing.expectError(error.FrameIndexOutOfRange, goToFrame(&context, &.{ .frame_index = 3 }));
    const message = try testing.allocator.print("{f}", .{sdk.misc.error_context});
    defer testing.allocator.free(message);
    try testing.expectEqualStrings("1) Frame index 3 is out of range. The recording has 3 frames.\n", message);
}

test "setPlaybackSpeed should set the playback speed" {
    const game_memory = game.Memory(build_info.game).testingInit(.{});
    var core_instance = core.Core.init(testing.allocator);
    defer core_instance.deinit(null);
    var context = mcp.GameContext{ .io = testing.io, .allocator = testing.allocator, .core = &core_instance, .game_memory = &game_memory };
    const state = try setPlaybackSpeed(&context, &.{ .speed = 0.5 });
    try testing.expectEqual(0.5, state.playback_speed);
    try testing.expectEqual(0.5, core_instance.controller.playback_speed);
}

test "setPlaybackSpeed should set negative and large playback speeds" {
    const game_memory = game.Memory(build_info.game).testingInit(.{});
    var core_instance = core.Core.init(testing.allocator);
    defer core_instance.deinit(null);
    var context = mcp.GameContext{ .io = testing.io, .allocator = testing.allocator, .core = &core_instance, .game_memory = &game_memory };
    const negative_state = try setPlaybackSpeed(&context, &.{ .speed = -2 });
    try testing.expectEqual(-2, negative_state.playback_speed);
    const large_state = try setPlaybackSpeed(&context, &.{ .speed = 100 });
    try testing.expectEqual(100, large_state.playback_speed);
}

test "setPlaybackSpeed should fail when the speed is not finite" {
    const game_memory = game.Memory(build_info.game).testingInit(.{});
    var core_instance = core.Core.init(testing.allocator);
    defer core_instance.deinit(null);
    var context = mcp.GameContext{ .io = testing.io, .allocator = testing.allocator, .core = &core_instance, .game_memory = &game_memory };
    defer sdk.misc.error_context.clear();
    try testing.expectError(error.PlaybackSpeedNotFinite, setPlaybackSpeed(&context, &.{ .speed = std.math.inf(f32) }));
    try testing.expectError(error.PlaybackSpeedNotFinite, setPlaybackSpeed(&context, &.{ .speed = std.math.nan(f32) }));
    const message = try testing.allocator.print("{f}", .{sdk.misc.error_context});
    defer testing.allocator.free(message);
    try testing.expectEqualStrings("1) Playback speed nan is not a finite number.\n", message);
    try testing.expectEqual(1, core_instance.controller.playback_speed);
}

test "clearRecording should delete all frames and go live" {
    const game_memory = game.Memory(build_info.game).testingInit(.{});
    var core_instance = core.Core.init(testing.allocator);
    defer core_instance.deinit(null);
    try core_instance.controller.recording.appendSlice(testing.allocator, &.{ .{}, .{} });
    core_instance.controller.pause();
    var context = mcp.GameContext{ .io = testing.io, .allocator = testing.allocator, .core = &core_instance, .game_memory = &game_memory };
    const state = try clearRecording(&context, &.{});
    try testing.expectEqual(.live, state.mode);
    try testing.expectEqual(0, state.total_frames);
}

test "getRecordingPath should return path inside the recordings directory" {
    var buffer: PathBuffer = undefined;
    try testing.expectEqualStrings("recordings\\name.irony", try getRecordingPath(&buffer, "name.irony"));
    try testing.expectEqualStrings("recordings\\name.json", try getRecordingPath(&buffer, "name.json"));
    try testing.expectEqualStrings("recordings\\name.json.zstd", try getRecordingPath(&buffer, "name.json.zstd"));
}

test "getRecordingPath should fail when file name is not a plain file name" {
    var buffer: PathBuffer = undefined;
    defer sdk.misc.error_context.clear();
    try testing.expectError(error.InvalidFileName, getRecordingPath(&buffer, ""));
    try testing.expectError(error.InvalidFileName, getRecordingPath(&buffer, "."));
    try testing.expectError(error.InvalidFileName, getRecordingPath(&buffer, ".."));
    try testing.expectError(error.InvalidFileName, getRecordingPath(&buffer, "directory/name.irony"));
    try testing.expectError(error.InvalidFileName, getRecordingPath(&buffer, "..\\name.irony"));
    try testing.expectError(error.InvalidFileName, getRecordingPath(&buffer, "C:name.irony"));
    try testing.expectError(error.InvalidFileName, getRecordingPath(&buffer, "name?.irony"));
    try testing.expectError(error.InvalidFileName, getRecordingPath(&buffer, "name\n.irony"));
    const message = try testing.allocator.print("{f}", .{sdk.misc.error_context});
    defer testing.allocator.free(message);
    try testing.expectEqualStrings("1) File name contains a character that is not allowed: name\n.irony\n", message);
}

test "getRecordingPath should fail when file name has no recording file extension" {
    var buffer: PathBuffer = undefined;
    defer sdk.misc.error_context.clear();
    try testing.expectError(error.UnsupportedFileExtension, getRecordingPath(&buffer, "name.txt"));
    const message = try testing.allocator.print("{f}", .{sdk.misc.error_context});
    defer testing.allocator.free(message);
    try testing.expectEqualStrings("1) File name must end with .irony, .json or .json.zstd: name.txt\n", message);
}

test "listRecordings should list recording files sorted by name in reverse with their sizes" {
    try std.Io.Dir.cwd().createDirPath(testing.io, "recordings");
    try std.Io.Dir.cwd().writeFile(testing.io, .{ .sub_path = "recordings\\list_old.irony", .data = "abc" });
    defer std.Io.Dir.cwd().deleteFile(testing.io, "recordings\\list_old.irony") catch {};
    try std.Io.Dir.cwd().writeFile(testing.io, .{ .sub_path = "recordings\\list_new.json", .data = "abcde" });
    defer std.Io.Dir.cwd().deleteFile(testing.io, "recordings\\list_new.json") catch {};
    try std.Io.Dir.cwd().writeFile(testing.io, .{ .sub_path = "recordings\\list_middle.irony", .data = "abcd" });
    defer std.Io.Dir.cwd().deleteFile(testing.io, "recordings\\list_middle.irony") catch {};
    try std.Io.Dir.cwd().writeFile(testing.io, .{ .sub_path = "recordings\\list_notes.txt", .data = "abcdefg" });
    defer std.Io.Dir.cwd().deleteFile(testing.io, "recordings\\list_notes.txt") catch {};
    var queue = mcp.GameQueue.empty;
    var context = mcp.Context{ .io = testing.io, .allocator = testing.allocator, .queue = &queue };

    const files = try listRecordings(&context, &.{});

    try testing.expectEqual(3, files.total);
    try testing.expectEqual(3, files.recordings.len);
    try testing.expectEqualStrings("list_old.irony", files.recordings.asSlice()[0].file_name.asSlice());
    try testing.expectEqual(3, files.recordings.asSlice()[0].size);
    try testing.expectEqualStrings("list_new.json", files.recordings.asSlice()[1].file_name.asSlice());
    try testing.expectEqual(5, files.recordings.asSlice()[1].size);
    try testing.expectEqualStrings("list_middle.irony", files.recordings.asSlice()[2].file_name.asSlice());
    try testing.expectEqual(4, files.recordings.asSlice()[2].size);
}

test "listRecordings should list recording files sorted by name in ascending order when requested" {
    try std.Io.Dir.cwd().createDirPath(testing.io, "recordings");
    try std.Io.Dir.cwd().writeFile(testing.io, .{ .sub_path = "recordings\\order_b.irony", .data = "a" });
    defer std.Io.Dir.cwd().deleteFile(testing.io, "recordings\\order_b.irony") catch {};
    try std.Io.Dir.cwd().writeFile(testing.io, .{ .sub_path = "recordings\\order_c.irony", .data = "a" });
    defer std.Io.Dir.cwd().deleteFile(testing.io, "recordings\\order_c.irony") catch {};
    try std.Io.Dir.cwd().writeFile(testing.io, .{ .sub_path = "recordings\\order_a.irony", .data = "a" });
    defer std.Io.Dir.cwd().deleteFile(testing.io, "recordings\\order_a.irony") catch {};
    var queue = mcp.GameQueue.empty;
    var context = mcp.Context{ .io = testing.io, .allocator = testing.allocator, .queue = &queue };

    const files = try listRecordings(&context, &.{ .order = .ascending });

    try testing.expectEqual(3, files.recordings.len);
    try testing.expectEqualStrings("order_a.irony", files.recordings.asSlice()[0].file_name.asSlice());
    try testing.expectEqualStrings("order_b.irony", files.recordings.asSlice()[1].file_name.asSlice());
    try testing.expectEqualStrings("order_c.irony", files.recordings.asSlice()[2].file_name.asSlice());
}

test "listRecordings should return the requested page and the total number of files" {
    try std.Io.Dir.cwd().createDirPath(testing.io, "recordings");
    try std.Io.Dir.cwd().writeFile(testing.io, .{ .sub_path = "recordings\\page_1.irony", .data = "a" });
    defer std.Io.Dir.cwd().deleteFile(testing.io, "recordings\\page_1.irony") catch {};
    try std.Io.Dir.cwd().writeFile(testing.io, .{ .sub_path = "recordings\\page_2.irony", .data = "a" });
    defer std.Io.Dir.cwd().deleteFile(testing.io, "recordings\\page_2.irony") catch {};
    try std.Io.Dir.cwd().writeFile(testing.io, .{ .sub_path = "recordings\\page_3.irony", .data = "a" });
    defer std.Io.Dir.cwd().deleteFile(testing.io, "recordings\\page_3.irony") catch {};
    var queue = mcp.GameQueue.empty;
    var context = mcp.Context{ .io = testing.io, .allocator = testing.allocator, .queue = &queue };

    const middle_page = try listRecordings(&context, &.{ .offset = 1, .limit = 1 });
    try testing.expectEqual(3, middle_page.total);
    try testing.expectEqual(1, middle_page.recordings.len);
    try testing.expectEqualStrings("page_2.irony", middle_page.recordings.asSlice()[0].file_name.asSlice());

    const last_page = try listRecordings(&context, &.{ .offset = 2, .limit = 2 });
    try testing.expectEqual(3, last_page.total);
    try testing.expectEqual(1, last_page.recordings.len);
    try testing.expectEqualStrings("page_1.irony", last_page.recordings.asSlice()[0].file_name.asSlice());

    const past_end_page = try listRecordings(&context, &.{ .offset = 5 });
    try testing.expectEqual(3, past_end_page.total);
    try testing.expectEqual(0, past_end_page.recordings.len);
}

test "listRecordings should only list files whose name contains the filter ignoring case" {
    try std.Io.Dir.cwd().createDirPath(testing.io, "recordings");
    try std.Io.Dir.cwd().writeFile(testing.io, .{ .sub_path = "recordings\\filter_match.irony", .data = "a" });
    defer std.Io.Dir.cwd().deleteFile(testing.io, "recordings\\filter_match.irony") catch {};
    try std.Io.Dir.cwd().writeFile(testing.io, .{ .sub_path = "recordings\\filter_other.irony", .data = "a" });
    defer std.Io.Dir.cwd().deleteFile(testing.io, "recordings\\filter_other.irony") catch {};
    var queue = mcp.GameQueue.empty;
    var context = mcp.Context{ .io = testing.io, .allocator = testing.allocator, .queue = &queue };

    const files = try listRecordings(&context, &.{ .name_contains = .fromArray("MATCH".*) });

    try testing.expectEqual(1, files.total);
    try testing.expectEqual(1, files.recordings.len);
    try testing.expectEqualStrings("filter_match.irony", files.recordings.asSlice()[0].file_name.asSlice());
}

test "listRecordings should fail when the limit is larger than a page" {
    var queue = mcp.GameQueue.empty;
    var context = mcp.Context{ .io = testing.io, .allocator = testing.allocator, .queue = &queue };
    defer sdk.misc.error_context.clear();

    try testing.expectError(error.LimitTooLarge, listRecordings(&context, &.{ .limit = 101 }));

    const message = try testing.allocator.print("{f}", .{sdk.misc.error_context});
    defer testing.allocator.free(message);
    try testing.expectEqualStrings("1) Limit 101 is too large. The maximum is 100.\n", message);
}

test "deleteRecording should delete the file from the recordings directory" {
    try std.Io.Dir.cwd().createDirPath(testing.io, "recordings");
    try std.Io.Dir.cwd().writeFile(testing.io, .{ .sub_path = "recordings\\delete.irony", .data = "abc" });
    defer std.Io.Dir.cwd().deleteFile(testing.io, "recordings\\delete.irony") catch {};
    var queue = mcp.GameQueue.empty;
    var context = mcp.Context{ .io = testing.io, .allocator = testing.allocator, .queue = &queue };

    const output = try deleteRecording(&context, &.{ .file_name = .fromArray("delete.irony".*) });

    try testing.expectEqualStrings("delete.irony", output.file_name.asSlice());
    try testing.expectError(error.FileNotFound, std.Io.Dir.cwd().access(testing.io, "recordings\\delete.irony", .{}));
}

test "deleteRecording should fail when the file does not exist" {
    var queue = mcp.GameQueue.empty;
    var context = mcp.Context{ .io = testing.io, .allocator = testing.allocator, .queue = &queue };
    defer sdk.misc.error_context.clear();
    try testing.expectError(
        error.FileNotFound,
        deleteRecording(&context, &.{ .file_name = .fromArray("missing.irony".*) }),
    );
}

test "startSaving should fail when the file exists and overwrite is false" {
    try std.Io.Dir.cwd().createDirPath(testing.io, "recordings");
    try std.Io.Dir.cwd().writeFile(testing.io, .{ .sub_path = "recordings\\existing.irony", .data = "abc" });
    defer std.Io.Dir.cwd().deleteFile(testing.io, "recordings\\existing.irony") catch {};
    const game_memory = game.Memory(build_info.game).testingInit(.{});
    var core_instance = core.Core.init(testing.allocator);
    defer core_instance.deinit(null);
    try core_instance.controller.recording.append(testing.allocator, .{});
    var context = mcp.GameContext{ .io = testing.io, .allocator = testing.allocator, .core = &core_instance, .game_memory = &game_memory };
    defer sdk.misc.error_context.clear();

    try testing.expectError(
        error.RecordingAlreadyExists,
        startSaving(&context, &.{ .file_name = .fromArray("existing.irony".*) }),
    );

    const message = try testing.allocator.print("{f}", .{sdk.misc.error_context});
    defer testing.allocator.free(message);
    try testing.expectEqualStrings(
        "1) Recording existing.irony already exists. Set overwrite to true to replace it.\n",
        message,
    );
    try testing.expect(core_instance.controller.mode == .live);
}

test "startLoading should fail when the recording has unsaved changes and discard is false" {
    const game_memory = game.Memory(build_info.game).testingInit(.{});
    var core_instance = core.Core.init(testing.allocator);
    defer core_instance.deinit(null);
    core_instance.controller.contains_unsaved_changes = true;
    var context = mcp.GameContext{ .io = testing.io, .allocator = testing.allocator, .core = &core_instance, .game_memory = &game_memory };
    defer sdk.misc.error_context.clear();

    try testing.expectError(
        error.UnsavedChanges,
        startLoading(&context, &.{ .file_name = .fromArray("any.irony".*) }),
    );

    const message = try testing.allocator.print("{f}", .{sdk.misc.error_context});
    defer testing.allocator.free(message);
    try testing.expectEqualStrings(
        "1) The current recording has unsaved changes. Save it first or set discard_unsaved_changes to true.\n",
        message,
    );
    try testing.expect(core_instance.controller.mode == .live);
}

test "saveRecording and loadRecording should save and load the recording and wait until they complete" {
    const Functions = struct {
        fn save(context: *mcp.Context, is_done: *std.atomic.Value(bool)) anyerror!RecordingState {
            defer is_done.store(true, .release);
            return saveRecording(context, &.{ .file_name = .fromArray("save_and_load.irony".*) });
        }
        fn load(context: *mcp.Context, is_done: *std.atomic.Value(bool)) anyerror!RecordingState {
            defer is_done.store(true, .release);
            return loadRecording(context, &.{ .file_name = .fromArray("save_and_load.irony".*) });
        }
    };
    const game_memory = game.Memory(build_info.game).testingInit(.{});
    var core_instance = core.Core.init(testing.allocator);
    defer core_instance.deinit(null);
    try core_instance.controller.recording.appendSlice(testing.allocator, &.{ .{}, .{}, .{} });
    var game_context = mcp.GameContext{ .io = testing.io, .allocator = testing.allocator, .core = &core_instance, .game_memory = &game_memory };
    var queue = mcp.GameQueue.empty;
    var context = mcp.Context{ .io = testing.io, .allocator = testing.allocator, .queue = &queue };
    defer std.Io.Dir.cwd().deleteFile(testing.io, "recordings\\save_and_load.irony") catch {};

    var is_saving_done = std.atomic.Value(bool).init(false);
    var saving = try testing.io.concurrent(Functions.save, .{ &context, &is_saving_done });
    while (!is_saving_done.load(.acquire)) {
        queue.process(testing.io, &game_context);
        core_instance.controller.update(core.Controller.frame_time, {}, null);
        std.Thread.yield() catch {};
    }
    const saved_state = try saving.await(testing.io);
    try testing.expectEqualStrings("recordings\\save_and_load.irony", saved_state.file_path.?.asSlice());
    try testing.expectEqual(false, saved_state.contains_unsaved_changes);

    core_instance.controller.clear();
    var is_loading_done = std.atomic.Value(bool).init(false);
    var loading = try testing.io.concurrent(Functions.load, .{ &context, &is_loading_done });
    while (!is_loading_done.load(.acquire)) {
        queue.process(testing.io, &game_context);
        core_instance.controller.update(core.Controller.frame_time, {}, null);
        std.Thread.yield() catch {};
    }
    const loaded_state = try loading.await(testing.io);
    try testing.expectEqual(3, loaded_state.total_frames);
    try testing.expectEqualStrings("recordings\\save_and_load.irony", loaded_state.file_path.?.asSlice());
}

test "loadRecording should fail with the error context of the failed load" {
    const Functions = struct {
        fn load(context: *mcp.Context, message: *std.Io.Writer, is_done: *std.atomic.Value(bool)) !void {
            defer is_done.store(true, .release);
            defer sdk.misc.error_context.clear();
            if (loadRecording(context, &.{ .file_name = .fromArray("missing.irony".*) })) |_| {
                return error.TestUnexpectedResult;
            } else |err| {
                try message.print("{s}: {f}", .{ @errorName(err), sdk.misc.error_context });
            }
        }
    };
    const game_memory = game.Memory(build_info.game).testingInit(.{});
    var core_instance = core.Core.init(testing.allocator);
    defer core_instance.deinit(null);
    var game_context = mcp.GameContext{ .io = testing.io, .allocator = testing.allocator, .core = &core_instance, .game_memory = &game_memory };
    var queue = mcp.GameQueue.empty;
    var context = mcp.Context{ .io = testing.io, .allocator = testing.allocator, .queue = &queue };
    var message = std.Io.Writer.Allocating.init(testing.allocator);
    defer message.deinit();

    var is_done = std.atomic.Value(bool).init(false);
    var loading = try testing.io.concurrent(Functions.load, .{ &context, &message.writer, &is_done });
    while (!is_done.load(.acquire)) {
        queue.process(testing.io, &game_context);
        core_instance.controller.update(core.Controller.frame_time, {}, null);
        std.Thread.yield() catch {};
    }
    try loading.await(testing.io);
    try testing.expectStringStartsWith(message.written(),
        \\FileNotFound: 1) Failed to load the recording.
        \\2) Failed to complete the operation.
        \\3) Failed to load recording: recordings\missing.irony
        \\
    );
}
