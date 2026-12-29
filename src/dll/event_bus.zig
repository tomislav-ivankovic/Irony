const std = @import("std");
const build_info = @import("build_info");
const w32 = @import("win32").everything;
const imgui = @import("imgui");
const sdk = @import("../sdk/root.zig");
const core = @import("core/root.zig");
const model = @import("model/root.zig");
const ui = @import("ui/root.zig");
const rendering = @import("rendering/root.zig");
const game = @import("game/root.zig");
const mcp = @import("mcp/root.zig");

const rendering_api = build_info.rendering_api;
const dx = switch (rendering_api) {
    .dx11 => sdk.dx11,
    .dx12 => sdk.dx12,
};

pub const EventBus = struct {
    timer: sdk.misc.Timer,
    managed_dx_context: ?dx.ManagedContext,
    ui_context: ?UiContext,
    settings_task: SettingsTask,
    latest_version_task: LatestVersionTask,
    core: core.Core,
    mcp_server: mcp.Server,
    ui: ui.Ui,
    rendering: rendering.Rendering,

    const Self = @This();
    const host_game: model.Game = switch (build_info.game) {
        .t7 => .t7,
        .t8 => .t8,
    };
    const SettingsTask = sdk.misc.Task(model.Settings);
    const LatestVersionTask = sdk.misc.Task(?sdk.misc.Version);
    const UiContext = sdk.ui.Context(rendering_api);
    pub const KeyboardInputAction = enum { pass_through, block };

    pub fn init(
        allocator: std.mem.Allocator,
        used_bytes: *const std.atomic.Value(usize),
        io: std.Io,
        host_dx_context: *const dx.HostContext,
    ) Self {
        std.log.debug("Initializing DirectX context...", .{});
        var managed_dx_context = if (dx.ManagedContext.init(allocator, host_dx_context)) |context| block: {
            std.log.info("DirectX context initialized.", .{});
            break :block context;
        } else |err| block: {
            sdk.misc.error_context.append("Failed to initialize DirectX context.", .{});
            sdk.misc.error_context.logError(err);
            break :block null;
        };

        const dx_context = if (managed_dx_context) |*mdxc| block: {
            break :block dx.Context.fromHostAndManaged(host_dx_context, mdxc);
        } else null;

        const ui_context = if (dx_context) |*dxc| block: {
            std.log.debug("Initializing UI context...", .{});
            if (UiContext.init(allocator, io, dxc, ui.font_file)) |context| {
                std.log.info("UI context initialized.", .{});
                break :block context;
            } else |err| {
                sdk.misc.error_context.append("Failed to initialize UI context.", .{});
                sdk.misc.error_context.logError(err);
                break :block null;
            }
        } else null;

        std.log.debug("Spawning settings loading task...", .{});
        const settings_task = SettingsTask.spawn(allocator, struct {
            fn call(io_copy: std.Io) model.Settings {
                std.log.info("Settings loading task spawned.", .{});
                std.log.debug("Loading settings...", .{});
                if (model.Settings.load(io_copy)) |settings| {
                    std.log.info("Settings loaded.", .{});
                    return settings;
                } else |err_1| {
                    sdk.misc.error_context.append("Failed to load settings. Using default settings.", .{});
                    sdk.misc.error_context.logWarning(err_1);
                    const default_settings = model.Settings{};
                    if (err_1 == error.FileNotFound) {
                        std.log.info("Saving default settings...", .{});
                        if (default_settings.save(io_copy)) {
                            std.log.info("Default settings saved.", .{});
                        } else |err_2| {
                            sdk.misc.error_context.append("Failed to save default settings.", .{});
                            sdk.misc.error_context.logError(err_2);
                        }
                    }
                    return default_settings;
                }
            }
        }.call, .{io}) catch |err| block: {
            sdk.misc.error_context.append("Failed to spawn settings loading task. Using default settings.", .{});
            sdk.misc.error_context.logWarning(err);
            break :block SettingsTask.createCompleted(.{});
        };

        std.log.debug("Spawning latest version fetching task...", .{});
        const latest_version_task = LatestVersionTask.spawn(allocator, struct {
            fn call(alloc: std.mem.Allocator) ?sdk.misc.Version {
                std.log.info("Latest version fetching task spawned.", .{});
                std.log.debug("Fetching latest version...", .{});
                if (sdk.misc.Version.fetchLatest(alloc)) |latest_version| {
                    std.log.info("Latest version fetched: {f}", .{latest_version});
                    return latest_version;
                } else |err| {
                    sdk.misc.error_context.append("Failed to fetch latest version tag.", .{});
                    sdk.misc.error_context.logError(err);
                    return null;
                }
            }
        }.call, .{allocator}) catch |err| block: {
            sdk.misc.error_context.append("Failed to spawn latest version fetching task.", .{});
            sdk.misc.error_context.logError(err);
            break :block LatestVersionTask.createCompleted(null);
        };

        std.log.debug("Initializing core...", .{});
        const core_instance = core.Core.init(allocator);
        std.log.info("Core initialized.", .{});

        std.log.debug("Initializing MCP server...", .{});
        const mcp_server = mcp.Server.init(allocator, used_bytes);
        std.log.info("MCP server initialized.", .{});

        std.log.debug("Initializing UI...", .{});
        const ui_instance = ui.Ui.init(allocator);
        std.log.info("UI initialized.", .{});

        std.log.debug("Initializing rendering...", .{});
        const rendering_instance = rendering.Rendering.init(
            allocator,
            if (dx_context) |*dxc| dxc else null,
        );
        std.log.info("Rendering initialized.", .{});

        return .{
            .timer = .{},
            .managed_dx_context = managed_dx_context,
            .ui_context = ui_context,
            .settings_task = settings_task,
            .latest_version_task = latest_version_task,
            .core = core_instance,
            .mcp_server = mcp_server,
            .ui = ui_instance,
            .rendering = rendering_instance,
        };
    }

    pub fn deinit(
        self: *Self,
        io: std.Io,
        host_dx_context: *const dx.HostContext,
        game_memory_maybe: ?*game.Memory(build_info.game),
    ) void {
        const dx_context = if (self.managed_dx_context) |*mdxc| block: {
            break :block dx.Context.fromHostAndManaged(host_dx_context, mdxc);
        } else null;

        std.log.debug("De-initializing rendering...", .{});
        self.rendering.deinit(if (dx_context) |*dxc| dxc else null);
        std.log.info("Rendering de-initialized.", .{});

        std.log.debug("De-initializing UI...", .{});
        self.ui.deinit();
        std.log.info("UI de-initialized.", .{});

        std.log.debug("De-initializing MCP server...", .{});
        self.mcp_server.deinit(io);
        std.log.info("MCP server de-initialized.", .{});

        std.log.debug("Joining latest version fetching task...", .{});
        _ = self.latest_version_task.join();
        std.log.info("Latest version fetching task joined.", .{});

        std.log.debug("Joining settings loading task...", .{});
        _ = self.settings_task.join();
        std.log.info("Settings loading task joined.", .{});

        std.log.debug("De-initializing core...", .{});
        self.core.deinit(game_memory_maybe);
        std.log.info("Core de-initialized.", .{});

        std.log.debug("De-initializing UI context...", .{});
        if (self.ui_context) |*context| {
            context.deinit(&dx_context.?);
            self.ui_context = null;
            std.log.info("UI context de-initialized.", .{});
        } else {
            std.log.debug("Nothing to de-initialize.", .{});
        }

        std.log.debug("De-initializing DirectX context...", .{});
        if (self.managed_dx_context) |*context| {
            context.deinit();
            self.managed_dx_context = null;
            std.log.info("DirectX context de-initialized.", .{});
        } else {
            std.log.debug("Nothing to de-initialize.", .{});
        }
    }

    const FrameContext = struct {
        event_bus: *Self,
        catalog: ?*const game.Catalog,
    };

    fn processFrame(context: FrameContext, frame: *const model.Frame, previous_frame: ?*const model.Frame) void {
        const self = context.event_bus;
        const settings = self.settings_task.peek() orelse return;
        self.ui.processFrame(settings, frame, previous_frame, context.catalog);
    }

    pub fn beforeEngineTick(self: *Self, io: std.Io, game_memory: *game.Memory(build_info.game)) void {
        _ = self;
        _ = io;
        game_memory.updateEngineAddresses();
    }

    pub fn afterEngineTick(self: *Self, io: std.Io, game_memory: *game.Memory(build_info.game)) void {
        self.core.afterEngineTick(game_memory);
        const source = game.Capturer(build_info.game).captureSource(
            game_memory.player_1.toConstPointer(),
            game_memory.player_2.toConstPointer(),
            game_memory.match.toConstPointer(),
            game_memory.replay_mode.toConstPointer(),
            &game_memory.functions,
        );
        const is_in_online_match = source == .live_game and game.isOnline(build_info.game, game_memory) != false;
        self.mcp_server.processCalls(io, &self.core, &game_memory.catalog, is_in_online_match);
    }

    pub fn beforeGameplayTick(
        self: *Self,
        io: std.Io,
        game_memory: *game.Memory(build_info.game),
        input_override: *game.InputOverride,
        simulation_override: *game.SimulationOverride,
    ) void {
        _ = io;
        _ = input_override;
        game_memory.updateGameplayAddresses();
        self.core.beforeGameplayTick(game_memory, simulation_override);
    }

    pub fn afterGameplayTick(
        self: *Self,
        io: std.Io,
        game_memory: *game.Memory(build_info.game),
        input_override: *game.InputOverride,
        did_tick: bool,
    ) void {
        game_memory.updateGameplayAddresses();
        const settings = self.settings_task.peek() orelse return;
        const frame_context = FrameContext{ .event_bus = self, .catalog = &game_memory.catalog };
        self.core.afterGameplayTick(io, settings, game_memory, input_override, did_tick, frame_context, processFrame);
    }

    pub fn draw(
        self: *Self,
        io: std.Io,
        host_dx_context: *const dx.HostContext,
        game_memory_maybe: ?*game.Memory(build_info.game),
        camera_override: *?model.Camera,
        memory_usage: usize,
    ) void {
        const delta_time = self.timer.measureDeltaTime(io);
        const catalog = if (game_memory_maybe) |game_memory| &game_memory.catalog else null;
        const frame_context = FrameContext{ .event_bus = self, .catalog = catalog };
        self.core.update(delta_time, game_memory_maybe, camera_override, frame_context, processFrame);
        self.ui.update(io, delta_time, &self.core.controller);
        if (self.settings_task.peek()) |settings| {
            self.mcp_server.update(io, settings.mcp_server.getPtrConst(host_game));
        }

        const managed_dx_context = if (self.managed_dx_context) |*context| context else return;
        var dx_context = dx.Context.fromHostAndManaged(host_dx_context, managed_dx_context);
        const ui_context = if (self.ui_context) |*context| context else return;

        const settings_maybe = self.settings_task.peek();
        const latest_version = block: {
            const version_maybe = self.latest_version_task.peek() orelse break :block ui.LatestVersion.loading;
            const version = version_maybe.* orelse break :block ui.LatestVersion.err;
            break :block ui.LatestVersion{ .available = version };
        };

        ui_context.newFrame();
        imgui.igGetIO_Nil().*.MouseDrawCursor = true;
        self.ui.draw(
            io,
            delta_time,
            ui_context.file_dialog_context,
            settings_maybe,
            game_memory_maybe,
            &self.core.controller,
            &self.core.camera_director,
            &self.core.tool_assisted_input,
            &self.core.tai_editor,
            &self.core.tai_recording_coordinator,
            &self.core.save_states,
            &self.core.simulation,
            &self.core.practice_setup,
            latest_version,
            memory_usage,
        );
        if (settings_maybe) |settings| {
            self.ui.draw3D(&self.rendering.shapes, settings, &self.core.controller);
        }
        ui_context.endFrame();

        const buffer_context = dx_context.beforeRender() catch |err| {
            sdk.misc.error_context.append("Failed to execute DirectX before render code.", .{});
            sdk.misc.error_context.logError(err);
            return;
        };
        if (game_memory_maybe) |game_memory| {
            if (settings_maybe) |settings| {
                self.rendering.render(&dx_context, buffer_context, game_memory, &settings.general.rendering_3d);
            }
        }
        ui_context.render(buffer_context);
        dx_context.afterRender(buffer_context) catch |err| {
            sdk.misc.error_context.append("Failed to execute DirectX after render code.", .{});
            sdk.misc.error_context.logError(err);
            return;
        };
    }

    pub fn beforeResize(
        self: *Self,
        host_dx_context: *const dx.HostContext,
    ) void {
        _ = host_dx_context;
        std.log.debug("De-initializing DirectX buffer contexts...", .{});
        if (self.managed_dx_context) |*context| {
            context.deinitBufferContexts();
            std.log.info("DirectX buffer contexts de-initialized.", .{});
        } else {
            std.log.debug("Nothing to de-initialize.", .{});
        }
    }

    pub fn afterResize(
        self: *Self,
        host_dx_context: *const dx.HostContext,
    ) void {
        std.log.debug("Re-initializing DirectX buffer contexts...", .{});
        if (self.managed_dx_context) |*context| {
            if (context.reinitBufferContexts(host_dx_context)) {
                std.log.info("DirectX buffer contexts re-initialized.", .{});
            } else |err| {
                sdk.misc.error_context.append("Failed to re-initialize DirectX buffer contexts.", .{});
                sdk.misc.error_context.logError(err);
            }
        } else {
            std.log.debug("Nothing to re-initialize.", .{});
        }
    }

    pub fn processWindowMessage(
        self: *Self,
        window: w32.HWND,
        u_msg: u32,
        w_param: w32.WPARAM,
        l_param: w32.LPARAM,
    ) ?w32.LRESULT {
        if (self.ui_context) |*context| {
            return context.processWindowMessage(window, u_msg, w_param, l_param);
        }
        return null;
    }

    pub fn processKeyboardInput(self: *Self, input: *const w32.RAWKEYBOARD) KeyboardInputAction {
        if (self.ui_context) |*context| {
            if (context.shouldBlockRawKeyboardInput(input)) {
                return .block;
            }
        }
        return .pass_through;
    }
};
