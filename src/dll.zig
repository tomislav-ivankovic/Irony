const std = @import("std");
const builtin = @import("builtin");
const build_info = @import("build_info");
const w32 = @import("win32").everything;
const WinIo = @import("win_io");
const sdk = @import("sdk/root.zig");
const dll = @import("dll/root.zig");

pub const module_name = @tagName(build_info.name) ++ "_" ++ @tagName(build_info.game) ++ ".dll";
pub const log_file_name = @tagName(build_info.name) ++ "_" ++ @tagName(build_info.game) ++ ".log";
pub const buffer_logger = sdk.log.BufferLogger(.{});
pub const file_logger = sdk.log.FileLogger(.{});
pub const std_options = std.Options{
    .log_level = .info,
    .logFn = sdk.log.CompositeLogger(&.{
        buffer_logger.logMessage,
        file_logger.logMessage,
        sdk.ui.toasts.logMessage,
    }).logFn,
};
const global_io = WinIo.global_single_threaded.ioWithFeatures(.{ .fs = true, .fs_modify = true });
pub const std_options_debug_io = global_io;
const dx = switch (build_info.rendering_api) {
    .dx11 => sdk.dx11,
    .dx12 => sdk.dx12,
};

const MemorySearchTask = sdk.misc.Task(dll.game.Memory(build_info.game));
const Event = union(enum) {
    present: dx.HostContext,
    before_engine_tick: void,
    after_engine_tick: void,
    before_gameplay_tick: void,
    after_gameplay_tick: bool,
    before_resize: dx.HostContext,
    after_resize: dx.HostContext,
    shut_down: void,
};
const ListeningToEvents = enum(u8) { none, all, only_present };

const MainAllocatorKind = enum { safe, fast };
const main_allocator_kind: MainAllocatorKind = switch (builtin.mode) {
    .debug, .safe => .safe,
    .fast, .small => .fast,
};

const dx_hooks = dx.Hooks(onPresent, beforeResize, afterResize);
const game_hooks = dll.game.Hooks(build_info.game, .{
    .beforeEngineTick = beforeEngineTick,
    .afterEngineTick = afterEngineTick,
    .beforeGameplayTick = beforeGameplayTick,
    .afterGameplayTick = afterGameplayTick,
});
const raw_input_hook = sdk.os.RawInputHook(getRawInputData);
const window_procedure = sdk.os.WindowProcedure(processWindowMessage);

var dll_module: sdk.os.Module = undefined;
var module_handle_shared_value: ?sdk.os.SharedValue(w32.HINSTANCE) = null;
var shutdown_routine_shared_value: ?sdk.os.SharedValue(w32.LPTHREAD_START_ROUTINE) = null;
var main_thread: ?std.Thread = null;
var main_thread_running = std.atomic.Value(bool).init(false);

var pending_event_mutex = std.Io.Mutex.init;
var producer_mutex = std.Io.Mutex.init;
var consumer_condition = std.Io.Condition.init;
var producer_condition = std.Io.Condition.init;
var pending_event: ?Event = null;
var listening_to_events = std.atomic.Value(ListeningToEvents).init(.none);

var event_bus: ?dll.EventBus = null;

pub fn DllMain(
    module_handle: std.os.windows.HINSTANCE,
    forward_reason: std.os.windows.DWORD,
    reserved: ?std.os.windows.LPVOID,
) std.os.windows.BOOL {
    switch (forward_reason) {
        w32.DLL_PROCESS_ATTACH => {
            std.log.info("DLL attached event detected.", .{});
            dll_module = sdk.os.Module{ .handle = module_handle, .process = .getCurrent() };
            initialize(module_handle) catch |err| {
                sdk.misc.error_context.append("Failed to initialize.", .{});
                sdk.misc.error_context.logError(err);
                return .FALSE;
            };
            std.log.info("DLL attached successfully.", .{});
            return .TRUE;
        },
        w32.DLL_PROCESS_DETACH => {
            std.log.info("DLL detach event detected.", .{});
            if (reserved == null) {
                deinitialize();
            } else {
                std.log.info("Skipping cleanup since the host process is terminating.", .{});
            }
            std.log.info("Detaching from the process now...", .{});
            return .TRUE;
        },
        else => return .FALSE,
    }
}

fn initialize(module_handle: w32.HINSTANCE) !void {
    buffer_logger.setIo(global_io);
    sdk.ui.toasts.setIo(global_io);

    std.log.debug("Creating module handle shared value...", .{});
    module_handle_shared_value = if (createModuleHandleSharedValue(module_handle)) |shared_value| block: {
        std.log.info("Module handle shared value created.", .{});
        break :block shared_value;
    } else |err| block: {
        sdk.misc.error_context.append("Failed to create module handle shared value.", .{});
        sdk.misc.error_context.logError(err);
        break :block null;
    };

    std.log.debug("Creating shutdown routine shared value...", .{});
    shutdown_routine_shared_value = if (createShutdownRoutineSharedValue()) |shared_value| block: {
        std.log.info("Shutdown routine shared value created.", .{});
        break :block shared_value;
    } else |err| block: {
        sdk.misc.error_context.append("Failed to create shutdown routine shared value.", .{});
        sdk.misc.error_context.logError(err);
        break :block null;
    };

    std.log.debug("Spawning the main thread...", .{});
    main_thread = std.Thread.spawn(.{}, main, .{}) catch |err| {
        sdk.misc.error_context.new("Failed to spawn main thread.", .{});
        return err;
    };
    main_thread_running.store(true, .seq_cst);
    std.log.debug("Main thread spawned.", .{});
}

fn deinitialize() void {
    std.log.debug("Shutting down main thread...", .{});
    if (main_thread_running.load(.seq_cst)) {
        if (main_thread) |*thread| {
            std.log.debug("Sending shutdown event...", .{});
            sendEvent(&.shut_down);
            std.log.info("Shutdown event sent.", .{});

            std.log.debug("Waiting for main thread to shut down...", .{});
            while (main_thread_running.load(.seq_cst)) {
                global_io.sleep(.fromMilliseconds(100), .awake) catch |err| {
                    sdk.misc.error_context.new("Failed to sleep for 100 ms.", .{});
                    sdk.misc.error_context.logWarning(err);
                };
            }
            thread.detach();
            std.log.info("Main thread shut down.", .{});
        } else {
            std.log.debug("Nothing to shut down.", .{});
        }
    } else {
        std.log.debug("Nothing to shut down.", .{});
    }

    std.log.debug("Destroying module handle shared value...", .{});
    if (module_handle_shared_value) |*shared_value| {
        if (shared_value.destroy()) {
            std.log.info("Module handle shared value destroyed.", .{});
            module_handle_shared_value = null;
        } else |err| {
            sdk.misc.error_context.append("Failed to destroy module handle shared value.", .{});
            sdk.misc.error_context.logError(err);
        }
    } else {
        std.log.debug("Nothing to destroy.", .{});
    }

    std.log.debug("Destroying shutdown routine shared value...", .{});
    if (shutdown_routine_shared_value) |*shared_value| {
        if (shared_value.destroy()) {
            std.log.info("Shutdown routine shared value destroyed.", .{});
            shutdown_routine_shared_value = null;
        } else |err| {
            sdk.misc.error_context.append("Failed to destroy shutdown routine shared value.", .{});
            sdk.misc.error_context.logError(err);
        }
    } else {
        std.log.debug("Nothing to destroy.", .{});
    }
}

pub fn selfShutDown() void {
    const handle = w32.CreateThread(null, 0, shutdownRoutine, null, .{}, null) orelse {
        sdk.misc.error_context.new("{f}", .{sdk.os.Error.getLast()});
        sdk.misc.error_context.append("Failed to spawn shutdown routine thread.", .{});
        sdk.misc.error_context.append("Failed to self shut down.", .{});
        sdk.misc.error_context.logError(error.OsError);
        return;
    };
    _ = w32.CloseHandle(handle);
}

fn shutdownRoutine(_: ?*anyopaque) callconv(.winapi) u32 {
    deinitialize();
    w32.FreeLibraryAndExitThread(dll_module.handle, 0);
}

pub fn main() void {
    defer main_thread_running.store(false, .seq_cst);

    std.log.info("Main thread started.", .{});
    defer std.log.info("Main thread stopped.", .{});

    std.log.debug("Finding base directory...", .{});
    var logging_virtual_cwd_io = if (sdk.io.VirtualCwdIo.initFromModule(global_io, &dll_module)) |vio| block: {
        std.log.info("Base directory found: {s}", .{vio.path.asSlice()});
        break :block vio;
    } else |err| block: {
        sdk.misc.error_context.append("Failed to find base directory. Using working directory instead.", .{});
        sdk.misc.error_context.logError(err);
        break :block null;
    };
    defer if (logging_virtual_cwd_io) |*vio| {
        vio.deinit();
    };

    const logging_io = if (logging_virtual_cwd_io) |*vio| vio.io() else global_io;

    buffer_logger.setIo(logging_io);
    sdk.ui.toasts.setIo(logging_io);
    defer {
        sdk.ui.toasts.setIo(global_io);
        buffer_logger.setIo(global_io);
    }

    std.log.debug("Starting file logging...", .{});
    if (file_logger.start(logging_io, log_file_name)) {
        std.log.info("File logging started.", .{});
    } else |err| {
        sdk.misc.error_context.append("Failed to start file logging.", .{});
        sdk.misc.error_context.logError(err);
    }
    defer {
        std.log.info("Stopping file logging...", .{});
        file_logger.stop();
        std.log.info("File logging stopped.", .{});
    }

    std.log.info("{s} version {s}", .{ build_info.display_name, build_info.version });

    std.log.debug("Initializing main allocator...", .{});
    var safe_allocator = switch (main_allocator_kind) {
        .safe => std.heap.SafeAllocator.init(std.heap.page_allocator, .{}),
        .fast => {},
    };
    var main_allocator = sdk.memory.MemoryUsageAllocator{
        .base_allocator = switch (main_allocator_kind) {
            .safe => safe_allocator.allocator(),
            .fast => std.heap.c_allocator,
        },
    };
    const allocator = main_allocator.allocator();
    std.log.info("Main allocator initialized.", .{});
    defer {
        std.log.debug("De-initializing main allocator...", .{});
        const leaked_bytes = main_allocator.getUsedBytes();
        switch (main_allocator_kind) {
            .safe => _ = safe_allocator.deinit(),
            .fast => {},
        }
        if (leaked_bytes == 0) {
            std.log.info("Main allocator de-initialized.", .{});
        } else {
            std.log.err("Main allocator detected memory leaks of {} bytes.", .{leaked_bytes});
        }
    }

    std.log.debug("Initializing main IO...", .{});
    var main_win_io = WinIo.init(allocator, .{});
    const main_io = main_win_io.ioWithFeatures(.{
        .fs = true,
        .fs_modify = true,
        .net = true,
        .concurrency = true,
    });
    std.log.info("Main IO initialized.", .{});
    defer {
        std.log.debug("De-initializing main IO...", .{});
        // Winsock cleanup can take the loader lock, which DllMain holds while waiting for this thread to stop.
        main_win_io.deinitWithOptions(.{ .cleanup_winsock = false });
        std.log.info("Main IO de-initialized.", .{});
    }

    var virtual_cwd_io = if (logging_virtual_cwd_io) |*logging_vio| block: {
        std.log.debug("Opening base directory with main IO...", .{});
        if (sdk.io.VirtualCwdIo.init(main_io, logging_vio.path.asSlice())) |vio| {
            std.log.info("Base directory opened with main IO.", .{});
            break :block vio;
        } else |err| {
            sdk.misc.error_context.append(
                "Failed to open base directory with main IO. Using working directory instead.",
                .{},
            );
            sdk.misc.error_context.logError(err);
            break :block null;
        }
    } else null;
    defer if (virtual_cwd_io) |*vio| {
        vio.deinit();
    };

    const io = if (virtual_cwd_io) |*vio| vio.io() else main_io;

    std.log.debug("Initializing hooking...", .{});
    sdk.memory.hooking.init() catch |err| {
        sdk.misc.error_context.append("Failed to initialize hooking.", .{});
        sdk.misc.error_context.logError(err);
        return;
    };
    std.log.info("Hooking initialized.", .{});
    defer {
        std.log.debug("De-initializing hooking...", .{});
        if (sdk.memory.hooking.deinit()) {
            std.log.info("Hooking de-initialized.", .{});
        } else |err| {
            sdk.misc.error_context.append("Failed to de-initialize hooking.", .{});
            sdk.misc.error_context.logError(err);
        }
    }

    std.log.debug("Initializing DirectX hooks...", .{});
    const number_of_retries = 10;
    for (0..number_of_retries) |retry_number| {
        dx_hooks.init(io) catch |err_1| {
            if (retry_number < number_of_retries - 1) {
                io.sleep(.fromMilliseconds(100), .awake) catch |err_2| {
                    sdk.misc.error_context.new("Failed to sleep for 100 ms.", .{});
                    sdk.misc.error_context.logWarning(err_2);
                };
                continue;
            } else {
                sdk.misc.error_context.append("Failed to initialize DirectX hooks.", .{});
                sdk.misc.error_context.logError(err_1);
                return;
            }
        };
        break;
    }
    std.log.info("DirectX hooks initialized.", .{});
    defer {
        std.log.debug("De-initializing DirectX hooks...", .{});
        dx_hooks.deinit(io);
        std.log.info("DirectX hooks de-initialized.", .{});
    }

    std.log.debug("Initializing raw input hook...", .{});
    if (raw_input_hook.init(null)) {
        std.log.info("Raw input hook initialized.", .{});
    } else |err| {
        sdk.misc.error_context.append("Failed to initialize raw input hook.", .{});
        sdk.misc.error_context.logError(err);
    }
    defer {
        std.log.debug("De-initializing raw input hook...", .{});
        raw_input_hook.deinit(io);
        std.log.info("Raw input hook de-initialized.", .{});
    }

    std.log.debug("Spawning memory search task...", .{});
    var memory_search_task = if (MemorySearchTask.spawn(
        allocator,
        performMemorySearch,
        .{ allocator, io },
    )) |task| block: {
        std.log.info("Memory search task spawned.", .{});
        break :block task;
    } else |err| block: {
        sdk.misc.error_context.append("Failed to spawn memory search task. Searching in main thread...", .{});
        sdk.misc.error_context.logWarning(err);
        const result = performMemorySearch(allocator, io);
        break :block MemorySearchTask.createCompleted(result);
    };
    defer {
        std.log.debug("Joining memory search task...", .{});
        _ = memory_search_task.join();
        std.log.info("Memory search task joined.", .{});

        std.log.debug("De-initializing game hooks...", .{});
        game_hooks.deinit(io);
        std.log.info("Game hooks de-initialized.", .{});
    }

    const State = enum { starting_up, up, shutting_down };
    var state = State.starting_up;

    // Initialized inside the event loop because it needs a window handle to initialize.
    // Must be de-initialized outside of event loop to prevent deadlocks during shutdown.
    defer {
        std.log.debug("De-initializing window procedure...", .{});
        if (window_procedure.deinit(io)) {
            std.log.info("Window procedure de-initialized.", .{});
        } else |err| {
            sdk.misc.error_context.append("Failed to de-initialize window procedure.", .{});
            sdk.misc.error_context.logError(err);
        }
    }

    defer producer_condition.broadcast(global_io);
    pending_event_mutex.lock(global_io) catch |err| {
        sdk.misc.error_context.new("Failed to get lock for pending event.", .{});
        sdk.misc.error_context.logError(err);
        return;
    };
    defer pending_event_mutex.unlock(global_io);
    listening_to_events.store(.all, .seq_cst);
    defer listening_to_events.store(.none, .seq_cst);

    while (true) {
        consumer_condition.wait(global_io, &pending_event_mutex) catch continue;
        const event = pending_event orelse continue;
        defer {
            pending_event = null;
            producer_condition.signal(global_io);
        }
        switch (event) {
            .present => |*host_context| switch (state) {
                .starting_up => {
                    std.log.info("Initializing event bus...", .{});
                    event_bus = .init(allocator, &main_allocator.used_bytes, io, host_context);
                    std.log.info("Event bus initialized.", .{});

                    std.log.debug("Initializing window procedure...", .{});
                    if (window_procedure.init(host_context.window)) {
                        std.log.info("Window procedure initialized.", .{});
                    } else |err| {
                        sdk.misc.error_context.append("Failed to initialize window procedure.", .{});
                        sdk.misc.error_context.logError(err);
                    }

                    state = .up;
                },
                .up => {
                    if (event_bus) |*bus| {
                        const game_memory = memory_search_task.peek();
                        const memory_usage = main_allocator.getUsedBytes();
                        bus.draw(io, host_context, game_memory, &game_hooks.camera_override, memory_usage);
                    }
                },
                .shutting_down => {
                    std.log.info("De-initializing event bus...", .{});
                    if (event_bus) |*bus| {
                        const game_memory = memory_search_task.peek();
                        bus.deinit(io, host_context, game_memory);
                        event_bus = null;
                        std.log.info("Event bus de-initialized.", .{});
                    } else {
                        std.log.info("Nothing to de-initialize.", .{});
                    }

                    break;
                },
            },
            .before_engine_tick => {
                if (event_bus) |*bus| {
                    const game_memory = memory_search_task.join();
                    bus.beforeEngineTick(io, game_memory);
                }
            },
            .after_engine_tick => {
                if (event_bus) |*bus| {
                    const game_memory = memory_search_task.join();
                    bus.afterEngineTick(io, game_memory);
                }
            },
            .before_gameplay_tick => {
                if (event_bus) |*bus| {
                    const game_memory = memory_search_task.join();
                    bus.beforeGameplayTick(
                        io,
                        game_memory,
                        &game_hooks.input_override,
                        &game_hooks.simulation_override,
                    );
                }
            },
            .after_gameplay_tick => |did_tick| {
                if (event_bus) |*bus| {
                    const game_memory = memory_search_task.join();
                    bus.afterGameplayTick(io, game_memory, &game_hooks.input_override, did_tick);
                }
            },
            .before_resize => |*host_context| {
                std.log.info("Detected before resize event.", .{});
                if (event_bus) |*bus| {
                    bus.beforeResize(host_context);
                }
            },
            .after_resize => |*host_context| {
                std.log.info("Detected after resize event.", .{});
                if (event_bus) |*bus| {
                    bus.afterResize(host_context);
                }
            },
            .shut_down => {
                listening_to_events.store(.only_present, .seq_cst);
                state = .shutting_down;
                producer_condition.broadcast(global_io);
            },
        }
    }
}

fn createModuleHandleSharedValue(module_handle: w32.HINSTANCE) !sdk.os.SharedValue(w32.HINSTANCE) {
    const shared_value = sdk.os.SharedValue(w32.HINSTANCE).create(module_name) catch |err| {
        sdk.misc.error_context.append("Failed to create shared value named: {s}", .{module_name});
        return err;
    };
    errdefer {
        const saved = sdk.misc.error_context.save();
        defer sdk.misc.error_context.restore(&saved);
        shared_value.destroy() catch |err| {
            sdk.misc.error_context.append("Failed to destroy shared value.", .{});
            sdk.misc.error_context.logError(err);
        };
    }
    shared_value.write(module_handle) catch |err| {
        sdk.misc.error_context.append("Failed to write the module handle to shared value.", .{});
        return err;
    };
    return shared_value;
}

fn createShutdownRoutineSharedValue() !sdk.os.SharedValue(w32.LPTHREAD_START_ROUTINE) {
    const name = "irony-shutdown-routine";
    const shared_value = sdk.os.SharedValue(w32.LPTHREAD_START_ROUTINE).create(name) catch |err| {
        sdk.misc.error_context.append("Failed to create shared value named: {s}", .{name});
        return err;
    };
    errdefer {
        const saved = sdk.misc.error_context.save();
        defer sdk.misc.error_context.restore(&saved);
        shared_value.destroy() catch |err| {
            sdk.misc.error_context.append("Failed to destroy shared value.", .{});
            sdk.misc.error_context.logError(err);
        };
    }
    shared_value.write(shutdownRoutine) catch |err| {
        sdk.misc.error_context.append("Failed to write the shutdown routine to shared value.", .{});
        return err;
    };
    return shared_value;
}

fn performMemorySearch(allocator: std.mem.Allocator, io: std.Io) dll.game.Memory(build_info.game) {
    std.log.debug("Initializing game memory...", .{});
    const game_memory = dll.game.Memory(build_info.game).init(allocator, io, game_hooks);
    std.log.info("Game memory initialized.", .{});

    std.log.debug("Initializing game hooks...", .{});
    game_hooks.init(io, &game_memory.functions);
    std.log.info("Game hooks initialized.", .{});

    return game_memory;
}

fn sendEvent(event: *const Event) void {
    if (!isListeningToEvent(event)) {
        return;
    }
    producer_mutex.lock(global_io) catch return;
    defer producer_mutex.unlock(global_io);
    if (!isListeningToEvent(event)) {
        return;
    }
    pending_event_mutex.lock(global_io) catch return;
    defer pending_event_mutex.unlock(global_io);
    if (!isListeningToEvent(event)) {
        return;
    }
    while (pending_event != null) {
        const timeout = std.Io.Timeout{ .duration = .{ .raw = .fromMilliseconds(10), .clock = .awake } };
        producer_condition.waitTimeout(global_io, &pending_event_mutex, timeout) catch {};
        if (!isListeningToEvent(event)) {
            return;
        }
    }
    pending_event = event.*;
    consumer_condition.signal(global_io);
    while (pending_event != null) {
        const timeout = std.Io.Timeout{ .duration = .{ .raw = .fromMilliseconds(10), .clock = .awake } };
        producer_condition.waitTimeout(global_io, &pending_event_mutex, timeout) catch {};
        if (!isListeningToEvent(event)) {
            return;
        }
    }
}

fn isListeningToEvent(event: *const Event) bool {
    const listening_to = listening_to_events.load(.seq_cst);
    return switch (listening_to) {
        .all => true,
        .only_present => event.* == .present,
        .none => false,
    };
}

fn onPresent(context: dx.HostContext) void {
    game_hooks.simulation_override.markNewFrame();
    sendEvent(&.{ .present = context });
}

fn beforeEngineTick() void {
    sendEvent(&.before_engine_tick);
}

fn afterEngineTick() void {
    sendEvent(&.after_engine_tick);
}

fn beforeGameplayTick() void {
    sendEvent(&.before_gameplay_tick);
}

fn afterGameplayTick(did_tick: bool) void {
    sendEvent(&.{ .after_gameplay_tick = did_tick });
}

fn beforeResize(context: dx.HostContext) void {
    sendEvent(&.{ .before_resize = context });
}

fn afterResize(context: dx.HostContext) void {
    sendEvent(&.{ .after_resize = context });
}

threadlocal var already_holding_pending_event_mutex = false;

fn getRawInputData(
    h_raw_input: ?w32.HRAWINPUT,
    ui_command: w32.RAW_INPUT_DATA_COMMAND_FLAGS,
    p_data: ?*anyopaque,
    pcb_size: ?*u32,
    cb_size_header: u32,
    return_value: u32,
) u32 {
    _ = h_raw_input;
    _ = pcb_size;
    _ = cb_size_header;
    if (ui_command != .INPUT) {
        return return_value;
    }
    if (return_value == std.math.maxInt(u32) or return_value < @sizeOf(w32.RAWINPUTHEADER) + @sizeOf(w32.RAWKEYBOARD)) {
        return return_value;
    }
    const raw_input: *w32.RAWINPUT = @ptrCast(@alignCast(p_data orelse return return_value));
    if (raw_input.header.dwType != @backingInt(w32.RIM_TYPEKEYBOARD)) {
        return return_value;
    }
    switch (processKeyboardInput(&raw_input.data.keyboard)) {
        .pass_through => {},
        .block => {
            raw_input.data.keyboard.MakeCode = 0;
            raw_input.data.keyboard.Flags = w32.RI_KEY_BREAK;
            raw_input.data.keyboard.VKey = 0xFF;
            raw_input.data.keyboard.Message = w32.WM_KEYUP;
        },
    }
    return return_value;
}

fn processKeyboardInput(input: *const w32.RAWKEYBOARD) dll.EventBus.KeyboardInputAction {
    if (already_holding_pending_event_mutex) {
        const bus = if (event_bus) |*b| b else return .pass_through;
        return bus.processKeyboardInput(input);
    }

    pending_event_mutex.lock(global_io) catch return .pass_through;
    defer pending_event_mutex.unlock(global_io);
    already_holding_pending_event_mutex = true;
    defer already_holding_pending_event_mutex = false;

    const bus = if (event_bus) |*b| b else return .pass_through;
    return bus.processKeyboardInput(input);
}

fn processWindowMessage(
    window: w32.HWND,
    u_msg: u32,
    w_param: w32.WPARAM,
    l_param: w32.LPARAM,
) ?w32.LRESULT {
    if (already_holding_pending_event_mutex) {
        const bus = if (event_bus) |*b| b else return null;
        return bus.processWindowMessage(window, u_msg, w_param, l_param);
    }

    pending_event_mutex.lock(global_io) catch return null;
    defer pending_event_mutex.unlock(global_io);
    already_holding_pending_event_mutex = true;
    defer already_holding_pending_event_mutex = false;

    const bus = if (event_bus) |*b| b else return null;
    return bus.processWindowMessage(window, u_msg, w_param, l_param);
}
