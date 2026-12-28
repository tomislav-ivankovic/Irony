const std = @import("std");
const imgui = @import("imgui");
const sdk = @import("../../sdk/root.zig");
const model = @import("../model/root.zig");
const ui = @import("root.zig");

pub const Settings = struct {
    navigation_layout: ui.NavigationLayout,
    general_settings: GeneralSettings,
    mcp_server_settings: McpServerSettings,
    save_button: SaveButton,

    const Self = @This();
    const default_settings = model.Settings{};

    pub fn init(allocator: std.mem.Allocator) Self {
        return .{
            .navigation_layout = .{},
            .general_settings = .init(allocator),
            .mcp_server_settings = .{},
            .save_button = .init(allocator),
        };
    }

    pub fn deinit(self: *Self) void {
        self.save_button.deinit();
        self.general_settings.deinit();
    }

    pub fn draw(self: *Self, io: std.Io, settings: *model.Settings) void {
        const content_size = imgui.igGetContentRegionAvail();

        const navigation_layout_height = content_size.y - self.save_button.height - imgui.igGetStyle().*.ItemSpacing.y;
        if (imgui.igBeginChild_Str("layout", .{ .y = navigation_layout_height }, 0, 0)) {
            self.drawNavigationLayout(io, settings);
        }
        imgui.igEndChild();

        self.save_button.draw(io, settings);
    }

    fn drawNavigationLayout(self: *Self, io: std.Io, settings: *model.Settings) void {
        const Context = struct {
            self: *Self,
            io: std.Io,
            settings: *model.Settings,
        };
        const context = Context{
            .self = self,
            .io = io,
            .settings = settings,
        };
        self.navigation_layout.draw(&context, &.{
            .{
                .name = "General",
                .content = struct {
                    fn call(c: *const Context) void {
                        c.self.general_settings.draw(c.io, c.settings, &default_settings);
                    }
                }.call,
            },
            .{
                .name = "Automation",
                .content = struct {
                    fn call(c: *const Context) void {
                        drawAutomationSettings(&c.settings.automation, &default_settings.automation);
                    }
                }.call,
            },
            .{
                .name = "Hit Lines",
                .content = struct {
                    fn call(c: *const Context) void {
                        drawPlayerSettings(
                            model.HitLinesSettings,
                            &c.settings.hit_lines,
                            &default_settings.hit_lines,
                            drawHitLinesSettings,
                        );
                    }
                }.call,
            },
            .{
                .name = "Hurt Cylinders",
                .content = struct {
                    fn call(c: *const Context) void {
                        drawPlayerSettings(
                            model.HurtCylindersSettings,
                            &c.settings.hurt_cylinders,
                            &default_settings.hurt_cylinders,
                            drawHurtCylindersSettings,
                        );
                    }
                }.call,
            },
            .{
                .name = "Colliders",
                .content = struct {
                    fn call(c: *const Context) void {
                        drawPlayerSettings(
                            model.CollidersSettings,
                            &c.settings.colliders,
                            &default_settings.colliders,
                            drawCollidersSettings,
                        );
                    }
                }.call,
            },
            .{
                .name = "Skeletons",
                .content = struct {
                    fn call(c: *const Context) void {
                        drawPlayerSettings(
                            model.SkeletonSettings,
                            &c.settings.skeletons,
                            &default_settings.skeletons,
                            drawSkeletonSettings,
                        );
                    }
                }.call,
            },
            .{
                .name = "Forward Directions",
                .content = struct {
                    fn call(c: *const Context) void {
                        drawPlayerSettings(
                            model.ForwardDirectionSettings,
                            &c.settings.forward_directions,
                            &default_settings.forward_directions,
                            drawForwardDirectionsSettings,
                        );
                    }
                }.call,
            },
            .{
                .name = "Stage",
                .content = struct {
                    fn call(c: *const Context) void {
                        drawStageSettings(&c.settings.stage, &default_settings.stage);
                    }
                }.call,
            },
            .{
                .name = "Ingame Camera",
                .content = struct {
                    fn call(c: *const Context) void {
                        drawIngameCameraSettings(&c.settings.ingame_camera, &default_settings.ingame_camera);
                    }
                }.call,
            },
            .{
                .name = "Free Look Camera",
                .content = struct {
                    fn call(c: *const Context) void {
                        drawFreeLookCameraSettings(&c.settings.free_look_camera, &default_settings.free_look_camera);
                    }
                }.call,
            },
            .{
                .name = "Measure Tool",
                .content = struct {
                    fn call(c: *const Context) void {
                        drawMeasureToolSettings(&c.settings.measure_tool, &default_settings.measure_tool);
                    }
                }.call,
            },
            .{
                .name = "Match Bar",
                .content = struct {
                    fn call(c: *const Context) void {
                        drawMatchBarSettings(&c.settings.match_bar, &default_settings.match_bar);
                    }
                }.call,
            },
            .{
                .name = "Details Table",
                .content = struct {
                    fn call(c: *const Context) void {
                        drawDetailsSettings(&c.settings.details, &default_settings.details);
                    }
                }.call,
            },
            .{
                .name = "MCP Server",
                .content = struct {
                    fn call(c: *const Context) void {
                        c.self.mcp_server_settings.draw(&c.settings.mcp_server, &default_settings.mcp_server);
                    }
                }.call,
            },
        });
    }
};

const GeneralSettings = struct {
    ui_font_size_input: UiFontSizeInput,
    reload_button: ReloadButton,
    defaults_button: DefaultsButton,

    const Self = @This();

    pub fn init(allocator: std.mem.Allocator) Self {
        return .{
            .ui_font_size_input = .{},
            .reload_button = .init(allocator),
            .defaults_button = .{},
        };
    }

    pub fn deinit(self: *Self) void {
        self.reload_button.deinit();
    }

    pub fn draw(
        self: *Self,
        io: std.Io,
        settings: *model.Settings,
        default_settings: *const model.Settings,
    ) void {
        const drawUi = struct {
            fn call(
                s: *Self,
                label: [:0]const u8,
                v: *model.GeneralSettings.Ui,
                d: *const model.GeneralSettings.Ui,
            ) void {
                imgui.igText("%s", label.ptr);
                imgui.igPushID_Str(label);
                defer imgui.igPopID();
                imgui.igIndent(0);
                defer imgui.igUnindent(0);

                const layout_names = std.enums.EnumFieldStruct(model.GeneralSettings.Ui.Layout, [:0]const u8, null){
                    .main_window = "Main Window",
                    .menu_bar = "Menu Bar",
                };
                drawEnum(model.GeneralSettings.Ui.Layout, "Layout", &layout_names, &v.layout, &d.layout);
                if (imgui.igIsItemHovered(0)) {
                    imgui.igSetTooltip(
                        \\Main Window: Everything is inside one main window. Other windows can be opened from its menu.
                        \\Menu Bar: A menu bar across the top of the screen. All windows are opened from it individually.
                    );
                }
                s.ui_font_size_input.draw("Font Size", &v.font_size, &d.font_size);
                drawColor("Background Color", &v.background_color, &d.background_color);
                drawBool("Show RAM Usage", &v.show_memory_usage, &d.show_memory_usage);
                drawBool("Show Version Info", &v.show_version_info, &d.show_version_info);
            }
        }.call;
        const drawRendering2D = struct {
            fn call(
                label: [:0]const u8,
                v: *model.GeneralSettings.Rendering2D,
                d: *const model.GeneralSettings.Rendering2D,
            ) void {
                imgui.igText("%s", label.ptr);
                imgui.igPushID_Str(label);
                defer imgui.igPopID();
                imgui.igIndent(0);
                defer imgui.igUnindent(0);

                drawScale("Thickness Scale", &v.thickness_scale, &d.thickness_scale);
            }
        }.call;
        const drawRendering3D = struct {
            fn call(
                label: [:0]const u8,
                v: *model.GeneralSettings.Rendering3D,
                d: *const model.GeneralSettings.Rendering3D,
            ) void {
                imgui.igText("%s", label.ptr);
                imgui.igPushID_Str(label);
                defer imgui.igPopID();
                imgui.igIndent(0);
                defer imgui.igUnindent(0);

                drawBool("Enabled", &v.enabled, &d.enabled);
                imgui.igBeginDisabled(!v.enabled);
                defer imgui.igEndDisabled();

                drawBool("Enable Depth", &v.enable_depth, &d.enable_depth);
                if (imgui.igIsItemHovered(0)) {
                    imgui.igSetTooltip("For depth rendering to work, rendering scale needs to be set to 100.");
                }
                drawScale("Thickness Scale", &v.thickness_scale, &d.thickness_scale);
                drawFloat("Fill Alpha", &v.fill_alpha, &d.fill_alpha, 0.01, 0, 1, "%.2f", 0);
                drawFloat("Occluded Alpha", &v.occluded_alpha, &d.occluded_alpha, 0.01, 0, 1, "%.2f", 0);
                drawThickness("Anti-Aliasing", &v.anti_aliasing, &d.anti_aliasing);
            }
        }.call;

        drawUi(self, "User Interface", &settings.general.ui, &default_settings.general.ui);
        drawRendering2D("2D Rendering", &settings.general.rendering_2d, &default_settings.general.rendering_2d);
        drawRendering3D("3D Rendering", &settings.general.rendering_3d, &default_settings.general.rendering_3d);
        imgui.igSeparator();
        self.reload_button.draw(io, settings);
        self.defaults_button.draw(settings, default_settings);
    }
};

const UiFontSizeInput = struct {
    previous_frame_value: f32 = 0.0,
    input_value: f32 = 0.0,

    const Self = @This();
    pub const min_value = 8;
    pub const max_value = 64;

    pub fn draw(self: *Self, label: [:0]const u8, value: *f32, default: *const f32) void {
        if (self.previous_frame_value != value.*) {
            self.input_value = value.*;
        }
        self.previous_frame_value = value.*;

        imgui.igPushID_Str(label);
        drawDefaultButton(value, default);
        imgui.igPopID();
        imgui.igSameLine(0, -1);
        _ = imgui.igInputFloat(label, &self.input_value, 0, 0, "%.0f px", 0);
        if (imgui.igIsItemDeactivatedAfterEdit()) {
            value.* = std.math.clamp(self.input_value, min_value, max_value);
        }
    }
};

const McpServerSettings = struct {
    games: std.EnumArray(model.Game, GameInputs) = .initFill(.{}),

    const Self = @This();
    const GameInputs = struct {
        address_input: StringInput(model.McpServerSettings.Address) = .{},
        port_input: PortInput = .{},
        allowed_origins_input: AllowedOriginsInput = .{},
    };

    pub fn draw(
        self: *Self,
        value: *std.EnumArray(model.Game, model.McpServerSettings),
        default: *const std.EnumArray(model.Game, model.McpServerSettings),
    ) void {
        const game_names = std.EnumArray(model.Game, [:0]const u8).init(.{ .t7 = "T7", .t8 = "T8" });
        for (std.enums.values(model.Game)) |game| {
            drawGame(
                self.games.getPtr(game),
                game_names.get(game),
                value.getPtr(game),
                default.getPtrConst(game),
            );
        }
    }

    fn drawGame(
        inputs: *GameInputs,
        label: [:0]const u8,
        value: *model.McpServerSettings,
        default: *const model.McpServerSettings,
    ) void {
        imgui.igText("%s", label.ptr);
        imgui.igPushID_Str(label);
        defer imgui.igPopID();
        imgui.igIndent(0);
        defer imgui.igUnindent(0);

        drawBool("Enabled", &value.enabled, &default.enabled);
        inputs.address_input.draw("Address", &value.address, &default.address);
        if (imgui.igIsItemHovered(0)) {
            imgui.igSetTooltip(
                \\IP address to listen on.
                \\127.0.0.1 only accepts connections from this computer.
                \\0.0.0.0 accepts connections from all computers.
                \\There is no authentication. Anyone who can reach this port can use the server.
            );
        }
        inputs.port_input.draw("Port", &value.port, &default.port);
        inputs.allowed_origins_input.draw("Allowed Origins", &value.allowed_origins, &default.allowed_origins);
        if (imgui.igIsItemHovered(0)) {
            imgui.igSetTooltip(
                \\Web page origins allowed to connect, one per line. Example: https://example.com
                \\Requests without an origin and local origins (localhost, 127.0.0.1, [::1]) are always allowed.
            );
        }
    }
};

fn StringInput(comptime String: type) type {
    return struct {
        previous_frame_value: String = .empty,
        buffer: [String.buffer_len]u8 = String.empty.buffer,

        const Self = @This();

        pub fn draw(self: *Self, label: [:0]const u8, value: *String, default: *const String) void {
            if (!std.meta.eql(self.previous_frame_value, value.*)) {
                self.buffer = value.buffer;
            }
            self.previous_frame_value = value.*;

            imgui.igPushID_Str(label);
            drawDefaultButton(value, default);
            imgui.igPopID();
            imgui.igSameLine(0, -1);
            _ = imgui.igInputText(label, &self.buffer, self.buffer.len, 0, null, null);
            if (imgui.igIsItemDeactivatedAfterEdit()) {
                value.* = .fromUntrusted(std.mem.sliceTo(&self.buffer, 0));
            }
        }
    };
}

const PortInput = struct {
    previous_frame_value: u16 = 0,
    input_value: u16 = 0,

    const Self = @This();

    pub fn draw(self: *Self, label: [:0]const u8, value: *u16, default: *const u16) void {
        if (self.previous_frame_value != value.*) {
            self.input_value = value.*;
        }
        self.previous_frame_value = value.*;

        imgui.igPushID_Str(label);
        drawDefaultButton(value, default);
        imgui.igPopID();
        imgui.igSameLine(0, -1);
        _ = imgui.igInputScalar(label, imgui.ImGuiDataType_U16, &self.input_value, null, null, "%u", 0);
        if (imgui.igIsItemDeactivatedAfterEdit()) {
            value.* = self.input_value;
        }
    }
};

const AllowedOriginsInput = struct {
    previous_frame_value: AllowedOrigins = .empty,
    buffer: [buffer_len]u8 = @splat(0),

    const Self = @This();
    const AllowedOrigins = model.McpServerSettings.AllowedOrigins;
    const Origin = model.McpServerSettings.Origin;
    const buffer_len = AllowedOrigins.max_len * (Origin.max_len + 1) + 1;

    pub fn draw(self: *Self, label: [:0]const u8, value: *AllowedOrigins, default: *const AllowedOrigins) void {
        if (!std.meta.eql(self.previous_frame_value, value.*)) {
            self.buffer = joinLines(value);
        }
        self.previous_frame_value = value.*;

        imgui.igPushID_Str(label);
        drawDefaultButton(value, default);
        imgui.igPopID();
        imgui.igSameLine(0, -1);
        const height = 4 * imgui.igGetTextLineHeight() + 2 * imgui.igGetStyle().*.FramePadding.y;
        _ = imgui.igInputTextMultiline(label, &self.buffer, self.buffer.len, .{ .y = height }, 0, null, null);
        if (imgui.igIsItemDeactivatedAfterEdit()) {
            value.* = splitLines(std.mem.sliceTo(&self.buffer, 0));
        }
    }

    fn joinLines(origins: *const AllowedOrigins) [buffer_len]u8 {
        var buffer: [buffer_len]u8 = @splat(0);
        var writer = std.Io.Writer.fixed(buffer[0..(buffer_len - 1)]);
        for (origins.asSlice(), 0..) |*origin, index| {
            if (index != 0) {
                writer.writeByte('\n') catch unreachable;
            }
            writer.writeAll(origin.asSlice()) catch unreachable;
        }
        return buffer;
    }

    fn splitLines(text: []const u8) AllowedOrigins {
        var origins = AllowedOrigins.empty;
        var lines = std.mem.tokenizeAny(u8, text, "\r\n");
        while (lines.next()) |line| {
            const trimmed = std.mem.trim(u8, line, " \t");
            if (trimmed.len == 0) {
                continue;
            }
            const origin = Origin.fromSlice(trimmed) catch |err| {
                sdk.misc.error_context.append("Failed to add allowed origin: {s}", .{trimmed});
                sdk.misc.error_context.logWarning(err);
                continue;
            };
            origins.append(origin) catch |err| {
                sdk.misc.error_context.new("Allowed origin limit of {} reached.", .{AllowedOrigins.max_len});
                sdk.misc.error_context.append("Failed to add allowed origin: {s}", .{trimmed});
                sdk.misc.error_context.logWarning(err);
                break;
            };
        }
        return origins;
    }
};

const SaveButton = struct {
    allocator: std.mem.Allocator,
    task: Task,
    height: f32,

    const Self = @This();
    const Task = sdk.misc.Task(void);

    pub fn init(allocator: std.mem.Allocator) Self {
        return .{
            .allocator = allocator,
            .task = .createCompleted({}),
            .height = 0,
        };
    }

    pub fn deinit(self: *Self) void {
        _ = self.task.join();
    }

    fn draw(self: *Self, io: std.Io, settings: *model.Settings) void {
        const content_size = imgui.igGetContentRegionAvail();

        const is_saving = self.task.peek() == null;
        imgui.igBeginDisabled(is_saving);
        defer imgui.igEndDisabled();
        const label = if (is_saving) "Saving..." else "Save";
        if (imgui.igButton(label, .{ .x = content_size.x })) {
            self.saveSettings(io, settings);
        }
        const size = imgui.igGetItemRectSize();
        self.height = size.y;
    }

    fn saveSettings(self: *Self, io: std.Io, settings: *const model.Settings) void {
        std.log.info("Saving settings...", .{});
        std.log.debug("Spawning settings save task...", .{});
        _ = self.task.join();
        self.task = Task.spawn(
            self.allocator,
            struct {
                fn call(io_copy: std.Io, settings_to_save: model.Settings) void {
                    std.log.debug("Settings save task started.", .{});
                    if (settings_to_save.save(io_copy)) {
                        std.log.info("Settings saved.", .{});
                        sdk.ui.toasts.send(.success, null, "Settings saved successfully.", .{});
                    } else |err| {
                        sdk.misc.error_context.append("Failed to save settings.", .{});
                        sdk.misc.error_context.logError(err);
                    }
                }
            }.call,
            .{ io, settings.* },
        ) catch |err| {
            sdk.misc.error_context.append("Failed to spawn settings save task.", .{});
            sdk.misc.error_context.append("Failed to save settings.", .{});
            sdk.misc.error_context.logError(err);
            return;
        };
    }
};

const ReloadButton = struct {
    allocator: std.mem.Allocator,
    task: Task,
    confirm_open: bool,

    const Self = @This();
    const Task = sdk.misc.Task(?model.Settings);

    pub fn init(allocator: std.mem.Allocator) Self {
        return .{
            .allocator = allocator,
            .task = .createCompleted(null),
            .confirm_open = false,
        };
    }

    pub fn deinit(self: *Self) void {
        _ = self.task.join();
    }

    fn draw(self: *Self, io: std.Io, settings: *model.Settings) void {
        const is_loading = self.task.peek() == null;
        imgui.igBeginDisabled(is_loading);
        defer imgui.igEndDisabled();
        const label = if (is_loading) "Reloading settings..." else "Reload Settings";
        if (imgui.igButton(label, .{})) {
            self.confirm_open = true;
        }
        const action = ui.drawConfirmDialog(
            &self.confirm_open,
            "Reload settings?",
            \\Are you sure you want to reload settings?
            \\Any settings you did not save will be lost.
        ,
            "Reload",
            "Cancel",
        );
        if (action == .confirm) {
            self.loadSettings(io);
        }
        self.checkLoadedSettings(settings);
    }

    fn loadSettings(self: *Self, io: std.Io) void {
        std.log.info("Loading settings...", .{});
        std.log.debug("Spawning settings load task...", .{});
        _ = self.task.join();
        self.task = Task.spawn(
            self.allocator,
            struct {
                fn call(io_copy: std.Io) ?model.Settings {
                    std.log.debug("Settings load task started.", .{});
                    if (model.Settings.load(io_copy)) |settings| {
                        std.log.debug("Settings loaded into temporary storage.", .{});
                        return settings;
                    } else |err| {
                        sdk.misc.error_context.append("Failed to load settings.", .{});
                        sdk.misc.error_context.logError(err);
                        return null;
                    }
                }
            }.call,
            .{io},
        ) catch |err| {
            sdk.misc.error_context.append("Failed to spawn settings load task.", .{});
            sdk.misc.error_context.append("Failed to load settings.", .{});
            sdk.misc.error_context.logError(err);
            return;
        };
    }

    fn checkLoadedSettings(self: *Self, settings: *model.Settings) void {
        const settings_to_load = (self.task.peek() orelse return).* orelse return;
        settings.* = settings_to_load;
        self.task = .createCompleted(null);
        std.log.info("Settings loaded.", .{});
        sdk.ui.toasts.send(.success, null, "Settings reloaded successfully.", .{});
    }
};

const DefaultsButton = struct {
    confirm_open: bool = false,

    const Self = @This();

    fn draw(self: *Self, settings: *model.Settings, default_settings: *const model.Settings) void {
        if (imgui.igButton("Reset Settings To Defaults", .{})) {
            self.confirm_open = true;
        }
        const action = ui.drawConfirmDialog(
            &self.confirm_open,
            "Reset settings to defaults?",
            \\Are you sure you want to reset all settings to default values?
            \\Any settings you did not save will be lost.
            \\You can however reload your saved settings.
            \\(Unless you override them by saving.)
        ,
            "Reset",
            "Cancel",
        );
        if (action == .confirm) {
            settings.* = default_settings.*;
            std.log.info("Settings set to default values.", .{});
            sdk.ui.toasts.send(.success, null, "Settings set to default values.", .{});
        }
    }
};

fn drawPlayerSettings(
    comptime Type: type,
    value: *model.PlayerSettings(Type),
    default: *const model.PlayerSettings(Type),
    drawContent: *const fn (value: *Type, default: *const Type) void,
) void {
    drawEnum(
        model.PlayerSettingsMode,
        "Player Separation",
        &.{
            .same = "Same Settings",
            .id_separated = "Player 1 / Player 2",
            .side_separated = "Left Player / Right Player",
            .role_separated = "Main Player / Secondary Player",
        },
        &value.mode,
        &default.mode,
    );

    const label_1, const label_2 = switch (value.mode) {
        .same => {
            imgui.igSeparatorText("Both Players");
            drawContent(&value.players[0], &default.players[0]);
            return;
        },
        .id_separated => .{ "Player 1", "Player 2" },
        .side_separated => .{ "Left Player", "Right Player" },
        .role_separated => .{ "Main Player", "Secondary Player" },
    };
    const flags = imgui.ImGuiTableFlags_Resizable | imgui.ImGuiTableFlags_BordersInner;
    if (!imgui.igBeginTable("table", 2, flags, .{}, 0)) {
        return;
    }
    defer imgui.igEndTable();
    if (imgui.igTableNextColumn()) {
        imgui.igPushID_Str(label_1);
        defer imgui.igPopID();
        imgui.igSeparatorText(label_1);
        drawContent(&value.players[0], &default.players[0]);
    }
    if (imgui.igTableNextColumn()) {
        imgui.igPushID_Str(label_2);
        defer imgui.igPopID();
        imgui.igSeparatorText(label_2);
        drawContent(&value.players[1], &default.players[1]);
    }
}

fn drawAutomationSettings(value: *model.AutomationSettings, default: *const model.AutomationSettings) void {
    drawBool("Enabled", &value.enabled, &default.enabled);
    imgui.igBeginDisabled(!value.enabled);
    defer imgui.igEndDisabled();

    const mode_names = std.enums.EnumFieldStruct(model.AutomationSettings.Mode, [:0]const u8, null){
        .do_not_record = "Do Not Record",
        .only_record = "Only Record",
        .record_and_save = "Record And Save",
    };
    const format_names = std.enums.EnumFieldStruct(model.RecordingFormat, [:0]const u8, null){
        .irony = "Irony (Small file size and fast compression.)###irony",
        .json = "JSON (Very large file size.)###json",
        .json_zstd = "Compressed JSON (Medium file size and slow compression.)###json_zstd",
    };

    drawEnum(model.AutomationSettings.Mode, "Live Games", &mode_names, &value.live_games, &default.live_games);
    drawEnum(model.AutomationSettings.Mode, "Replays", &mode_names, &value.replays, &default.replays);
    drawEnum(model.RecordingFormat, "Save Format", &format_names, &value.save_format, &default.save_format);
}

fn drawHitLinesSettings(value: *model.HitLinesSettings, default: *const model.HitLinesSettings) void {
    drawBool("Enabled", &value.enabled, &default.enabled);
    imgui.igBeginDisabled(!value.enabled);
    defer imgui.igEndDisabled();

    const drawColors = struct {
        fn call(
            label: [:0]const u8,
            v: *std.EnumArray(model.AttackType, sdk.math.Vec4),
            d: *const std.EnumArray(model.AttackType, sdk.math.Vec4),
        ) void {
            imgui.igText("%s", label.ptr);
            imgui.igPushID_Str(label);
            defer imgui.igPopID();
            imgui.igIndent(0);
            defer imgui.igUnindent(0);
            for (std.enums.values(model.AttackType)) |attack_type| {
                const color_label = switch (attack_type) {
                    .not_attack => "Not Attack",
                    .high => "High",
                    .mid => "Mid",
                    .low => "Low",
                    .special_low => "Special Low",
                    .unblockable_high => "Unblockable High",
                    .unblockable_mid => "Unblockable Mid",
                    .unblockable_low => "Unblockable Low",
                    .throw => "Throw",
                    .projectile => "Projectile",
                    .antiair_only => "Anti-Air Only",
                };
                drawColor(color_label, v.getPtr(attack_type), d.getPtrConst(attack_type));
            }
        }
    }.call;
    const drawColorsAndThickness = struct {
        fn call(
            label: [:0]const u8,
            v: *model.HitLinesSettings.ColorsAndThickness,
            d: *const model.HitLinesSettings.ColorsAndThickness,
        ) void {
            imgui.igText("%s", label.ptr);
            imgui.igPushID_Str(label);
            defer imgui.igPopID();
            imgui.igIndent(0);
            defer imgui.igUnindent(0);
            drawColors("Colors", &v.colors, &d.colors);
            drawThickness("Thickness", &v.thickness, &d.thickness);
        }
    }.call;
    const drawFillAndOutline = struct {
        fn call(
            label: [:0]const u8,
            v: *model.HitLinesSettings.FillAndOutline,
            d: *const model.HitLinesSettings.FillAndOutline,
        ) void {
            imgui.igText("%s", label.ptr);
            imgui.igPushID_Str(label);
            defer imgui.igPopID();
            imgui.igIndent(0);
            defer imgui.igUnindent(0);

            drawBool("Enabled", &v.enabled, &d.enabled);
            imgui.igBeginDisabled(!v.enabled);
            defer imgui.igEndDisabled();

            drawColorsAndThickness("Fill", &v.fill, &d.fill);
            drawColorsAndThickness("Outline", &v.outline, &d.outline);
        }
    }.call;
    const drawVolume = struct {
        fn call(
            label: [:0]const u8,
            v: *model.HitLinesSettings.Volume,
            d: *const model.HitLinesSettings.Volume,
        ) void {
            imgui.igText("%s", label.ptr);
            imgui.igPushID_Str(label);
            defer imgui.igPopID();
            imgui.igIndent(0);
            defer imgui.igUnindent(0);

            drawBool("Enabled", &v.enabled, &d.enabled);
            imgui.igBeginDisabled(!v.enabled);
            defer imgui.igEndDisabled();

            drawThickness("Thickness", &v.thickness, &d.thickness);
        }
    }.call;

    drawDuration("Lingering Duration", &value.duration, &default.duration);
    const lingering_names = std.enums.EnumFieldStruct(model.HitLinesSettings.ProjectileLingering, [:0]const u8, null){
        .off = "Off",
        .on_connect = "On Connect",
        .always = "Always",
    };
    drawEnum(
        model.HitLinesSettings.ProjectileLingering,
        "Projectile Lingering",
        &lingering_names,
        &value.projectile_lingering,
        &default.projectile_lingering,
    );
    drawFillAndOutline("Normal Hit Lines", &value.normal, &default.normal);
    drawFillAndOutline("Inactive Or Crushed Hit Lines", &value.inactive_or_crushed, &default.inactive_or_crushed);
    drawVolume("Thick Hit Line Volumes", &value.volume, &default.volume);
}

fn drawHurtCylindersSettings(value: *model.HurtCylindersSettings, default: *const model.HurtCylindersSettings) void {
    drawBool("Enabled", &value.enabled, &default.enabled);
    imgui.igBeginDisabled(!value.enabled);
    defer imgui.igEndDisabled();

    const drawColorAndThickness = struct {
        fn call(
            label: [:0]const u8,
            v: *model.HurtCylindersSettings.ColorAndThickness,
            d: *const model.HurtCylindersSettings.ColorAndThickness,
        ) void {
            imgui.igText("%s", label.ptr);
            imgui.igPushID_Str(label);
            defer imgui.igPopID();
            imgui.igIndent(0);
            defer imgui.igUnindent(0);
            drawColor("Color", &v.color, &d.color);
            drawThickness("Thickness", &v.thickness, &d.thickness);
        }
    }.call;
    const drawColorThicknessAndDuration = struct {
        fn call(
            label: [:0]const u8,
            v: *model.HurtCylindersSettings.ColorThicknessAndDuration,
            d: *const model.HurtCylindersSettings.ColorThicknessAndDuration,
        ) void {
            imgui.igText("%s", label.ptr);
            imgui.igPushID_Str(label);
            defer imgui.igPopID();
            imgui.igIndent(0);
            defer imgui.igUnindent(0);

            drawBool("Enabled", &v.enabled, &d.enabled);
            imgui.igBeginDisabled(!v.enabled);
            defer imgui.igEndDisabled();

            drawColor("Color", &v.color, &d.color);
            drawThickness("Thickness", &v.thickness, &d.thickness);
            drawDuration("Duration", &v.duration, &d.duration);
        }
    }.call;
    const drawCrushing = struct {
        fn call(
            label: [:0]const u8,
            v: *model.HurtCylindersSettings.Crushing,
            d: *const model.HurtCylindersSettings.Crushing,
        ) void {
            imgui.igText("%s", label.ptr);
            imgui.igPushID_Str(label);
            defer imgui.igPopID();
            imgui.igIndent(0);
            defer imgui.igUnindent(0);

            drawBool("Enabled", &v.enabled, &d.enabled);
            imgui.igBeginDisabled(!v.enabled);
            defer imgui.igEndDisabled();

            drawColorAndThickness("Normal", &v.normal, &d.normal);
            drawColorAndThickness("High Crushing", &v.high_crushing, &d.high_crushing);
            drawColorAndThickness("Low Crushing", &v.low_crushing, &d.low_crushing);
            drawColorAndThickness("Invincible", &v.invincible, &d.invincible);
        }
    }.call;

    drawCrushing("Normal Hurt Cylinders", &value.normal, &default.normal);
    drawCrushing("Power-Crushing Hurt Cylinders", &value.power_crushing, &default.power_crushing);
    drawColorThicknessAndDuration("Connected (Hit) Hurt Cylinders", &value.connected, &default.connected);
    drawColorThicknessAndDuration("Lingering Hurt Cylinders", &value.lingering, &default.lingering);
}

fn drawCollidersSettings(value: *model.CollidersSettings, default: *const model.CollidersSettings) void {
    const drawColorAndThickness = struct {
        fn call(
            label: [:0]const u8,
            v: *model.CollidersSettings.ColorAndThickness,
            d: *const model.CollidersSettings.ColorAndThickness,
        ) void {
            imgui.igText("%s", label.ptr);
            imgui.igPushID_Str(label);
            defer imgui.igPopID();
            imgui.igIndent(0);
            defer imgui.igUnindent(0);
            drawBool("Enabled", &v.enabled, &d.enabled);
            imgui.igBeginDisabled(!v.enabled);
            defer imgui.igEndDisabled();
            drawColor("Color", &v.color, &d.color);
            drawThickness("Thickness", &v.thickness, &d.thickness);
        }
    }.call;

    drawBool("Enabled", &value.enabled, &default.enabled);
    imgui.igBeginDisabled(!value.enabled);
    defer imgui.igEndDisabled();

    drawColorAndThickness("Player Colliders", &value.player_colliders, &default.player_colliders);
    drawColorAndThickness("Wall Colliders", &value.wall_colliders, &default.wall_colliders);
}

fn drawSkeletonSettings(value: *model.SkeletonSettings, default: *const model.SkeletonSettings) void {
    drawBool("Enabled", &value.enabled, &default.enabled);
    imgui.igBeginDisabled(!value.enabled);
    defer imgui.igEndDisabled();

    const drawColors = struct {
        fn call(
            label: [:0]const u8,
            v: *std.EnumArray(model.Blocking, sdk.math.Vec4),
            d: *const std.EnumArray(model.Blocking, sdk.math.Vec4),
        ) void {
            imgui.igText("%s", label.ptr);
            imgui.igPushID_Str(label);
            defer imgui.igPopID();
            imgui.igIndent(0);
            defer imgui.igUnindent(0);
            for (std.enums.values(model.Blocking)) |blocking| {
                const color_label = switch (blocking) {
                    .not_blocking => "Not Blocking",
                    .neutral_blocking_mids => "Neutral Blocking Mids",
                    .fully_blocking_mids => "Fully Blocking Mids",
                    .neutral_blocking_lows => "Neutral Blocking Lows",
                    .fully_blocking_lows => "Fully Blocking Lows",
                };
                drawColor(color_label, v.getPtr(blocking), d.getPtrConst(blocking));
            }
        }
    }.call;

    drawColors("Colors", &value.colors, &default.colors);
    drawThickness("Thickness", &value.thickness, &default.thickness);
    drawFloat("Can't Interact Alpha", &value.cant_interact_alpha, &default.cant_interact_alpha, 0.01, 0, 1, "%.2f", 0);
}

fn drawForwardDirectionsSettings(
    value: *model.ForwardDirectionSettings,
    default: *const model.ForwardDirectionSettings,
) void {
    const drawDirection = struct {
        fn call(
            label: [:0]const u8,
            v: *model.ForwardDirectionSettings.Direction,
            d: *const model.ForwardDirectionSettings.Direction,
        ) void {
            imgui.igText("%s", label.ptr);
            imgui.igPushID_Str(label);
            defer imgui.igPopID();
            imgui.igIndent(0);
            defer imgui.igUnindent(0);
            drawBool("Enabled", &v.enabled, &d.enabled);
            imgui.igBeginDisabled(!v.enabled);
            defer imgui.igEndDisabled();
            drawColor("Color", &v.color, &d.color);
            drawLength("Length", &v.length, &d.length);
            drawThickness("Thickness", &v.thickness, &d.thickness);
            drawFloat("Height", &v.height, &d.height, 0.1, 0, 200, "%.1f cm", 0);
        }
    }.call;

    drawBool("Enabled", &value.enabled, &default.enabled);
    imgui.igBeginDisabled(!value.enabled);
    defer imgui.igEndDisabled();

    drawDirection("Body Direction", &value.body_direction, &default.body_direction);
    drawDirection("Movement Direction", &value.movement_direction, &default.movement_direction);
    drawDirection("Predicted Body Direction", &value.predicted_body_direction, &default.predicted_body_direction);
}

fn drawStageSettings(value: *model.StageSettings, default: *const model.StageSettings) void {
    const drawColorAndThickness = struct {
        fn call(
            label: [:0]const u8,
            v: *model.StageSettings.ColorAndThickness,
            d: *const model.StageSettings.ColorAndThickness,
        ) void {
            imgui.igText("%s", label.ptr);
            imgui.igPushID_Str(label);
            defer imgui.igPopID();
            imgui.igIndent(0);
            defer imgui.igUnindent(0);
            drawColor("Color", &v.color, &d.color);
            drawThickness("Thickness", &v.thickness, &d.thickness);
        }
    }.call;
    const drawFloorGimmick = struct {
        fn call(
            label: [:0]const u8,
            v: *model.StageSettings.FloorGimmick,
            d: *const model.StageSettings.FloorGimmick,
        ) void {
            imgui.igText("%s", label.ptr);
            imgui.igPushID_Str(label);
            defer imgui.igPopID();
            imgui.igIndent(0);
            defer imgui.igUnindent(0);
            drawColor("Side View Color", &v.side_color, &d.side_color);
            drawThickness("Side View Thickness", &v.side_thickness, &d.side_thickness);
            drawColor("Top View Color", &v.top_color, &d.top_color);
            drawColor("Top View Hard Color", &v.top_hard_color, &d.top_hard_color);
        }
    }.call;
    const drawWallGimmicks = struct {
        fn call(
            label: [:0]const u8,
            v: *std.EnumArray(model.WallGimmick, model.StageSettings.ColorAndThickness),
            d: *const std.EnumArray(model.WallGimmick, model.StageSettings.ColorAndThickness),
        ) void {
            imgui.igText("%s", label.ptr);
            imgui.igPushID_Str(label);
            defer imgui.igPopID();
            imgui.igIndent(0);
            defer imgui.igUnindent(0);
            for (std.enums.values(model.WallGimmick)) |gimmick| {
                const gimmick_label = switch (gimmick) {
                    .none => "None / Used Up",
                    .wall_break => "Wall Break",
                    .balcony_break => "Balcony Break",
                    .wall_blast => "Wall Blast",
                    .wall_bound => "Wall Bound",
                };
                drawColorAndThickness(gimmick_label, v.getPtr(gimmick), d.getPtrConst(gimmick));
            }
        }
    }.call;
    const drawFloorGimmicks = struct {
        fn call(
            label: [:0]const u8,
            v: *std.EnumArray(model.FloorGimmickType, model.StageSettings.FloorGimmick),
            d: *const std.EnumArray(model.FloorGimmickType, model.StageSettings.FloorGimmick),
        ) void {
            imgui.igText("%s", label.ptr);
            imgui.igPushID_Str(label);
            defer imgui.igPopID();
            imgui.igIndent(0);
            defer imgui.igUnindent(0);
            for (std.enums.values(model.FloorGimmickType)) |gimmick| {
                const gimmick_label = switch (gimmick) {
                    .floor_break => "Floor Break",
                    .floor_blast => "Floor Blast",
                };
                drawFloorGimmick(gimmick_label, v.getPtr(gimmick), d.getPtrConst(gimmick));
            }
        }
    }.call;

    drawBool("Enabled", &value.enabled, &default.enabled);
    imgui.igBeginDisabled(!value.enabled);
    defer imgui.igEndDisabled();

    drawColorAndThickness("Foreground", &value.foreground, &default.foreground);
    drawColorAndThickness("Background", &value.background, &default.background);
    drawColorAndThickness("Broken", &value.broken, &default.broken);
    drawWallGimmicks("Wall Gimmicks", &value.wall_gimmicks, &default.wall_gimmicks);
    drawFloorGimmicks("Floor Gimmicks", &value.floor_gimmicks, &default.floor_gimmicks);
}

fn drawIngameCameraSettings(value: *model.IngameCameraSettings, default: *const model.IngameCameraSettings) void {
    drawBool("Enabled", &value.enabled, &default.enabled);
    imgui.igBeginDisabled(!value.enabled);
    defer imgui.igEndDisabled();

    drawColor("Color", &value.color, &default.color);
    drawLength("Length", &value.length, &default.length);
    drawThickness("Thickness", &value.thickness, &default.thickness);
}

fn drawFreeLookCameraSettings(
    value: *model.FreeLookCameraSettings,
    default: *const model.FreeLookCameraSettings,
) void {
    drawFloat("Speed", &value.speed, &default.speed, 10, 0, 100000, "%.0f cm/s", 0);
    drawScale("Speed Multiplier", &value.speed_multiplier, &default.speed_multiplier);
    drawFloat("Acceleration Time", &value.acceleration_time, &default.acceleration_time, 0.01, 0, 10, "%.2f s", 0);
    drawFloat("Deceleration Time", &value.deceleration_time, &default.deceleration_time, 0.01, 0, 10, "%.2f s", 0);
    drawDisplayScaledFloat(
        "Look Sensitivity",
        &value.look_sensitivity,
        &default.look_sensitivity,
        std.math.deg_per_rad,
        0.001,
        0.001,
        10,
        "%.3f°/px",
    );
    drawDisplayScaledFloat(
        "Vertical FOV",
        &value.vertical_fov,
        &default.vertical_fov,
        std.math.deg_per_rad,
        0.1,
        1,
        179,
        "%.1f°",
    );
}

fn drawMeasureToolSettings(value: *model.MeasureToolSettings, default: *const model.MeasureToolSettings) void {
    const drawColorAndThickness = struct {
        fn call(
            label: [:0]const u8,
            v: *model.MeasureToolSettings.ColorAndThickness,
            d: *const model.MeasureToolSettings.ColorAndThickness,
        ) void {
            imgui.igText("%s", label.ptr);
            imgui.igPushID_Str(label);
            defer imgui.igPopID();
            imgui.igIndent(0);
            defer imgui.igUnindent(0);
            drawColor("Color", &v.color, &d.color);
            drawThickness("Thickness", &v.thickness, &d.thickness);
        }
    }.call;

    drawColorAndThickness("Line", &value.line, &default.line);
    drawColorAndThickness("Normal Point", &value.normal_point, &default.normal_point);
    drawColorAndThickness("Hovered Point", &value.hovered_point, &default.hovered_point);
    drawColor("Text Color", &value.text_color, &default.text_color);
    drawThickness("Hover Distance", &value.hover_distance, &default.hover_distance);
}

fn drawMatchBarSettings(value: *model.MatchBarSettings, default: *const model.MatchBarSettings) void {
    const drawHealthBar = struct {
        fn call(
            label: [:0]const u8,
            v: *model.MatchBarSettings.HealthBar,
            d: *const model.MatchBarSettings.HealthBar,
        ) void {
            imgui.igText("%s", label.ptr);
            imgui.igPushID_Str(label);
            defer imgui.igPopID();
            imgui.igIndent(0);
            defer imgui.igUnindent(0);
            drawColor("Text Color", &v.text_color, &d.text_color);
            drawColor("Background Color", &v.background_color, &d.background_color);
            drawColor("Health Color", &v.health_color, &d.health_color);
            drawColor("Recoverable Health Color", &v.recoverable_health_color, &d.recoverable_health_color);
            drawColor("Damage Color", &v.damage_color, &d.damage_color);
            drawDuration("Damage Animation Duration", &v.damage_animation_duration, &d.damage_animation_duration);
            drawColor("Rage Color", &v.rage_color, &d.rage_color);
            drawThickness("Rage Thickness", &v.rage_thickness, &d.rage_thickness);
        }
    }.call;
    const drawHeatBar = struct {
        fn call(
            label: [:0]const u8,
            v: *model.MatchBarSettings.HeatBar,
            d: *const model.MatchBarSettings.HeatBar,
        ) void {
            imgui.igText("%s", label.ptr);
            imgui.igPushID_Str(label);
            defer imgui.igPopID();
            imgui.igIndent(0);
            defer imgui.igUnindent(0);
            drawColor("Text Color", &v.text_color, &d.text_color);
            drawColor("Background Color", &v.background_color, &d.background_color);
            drawColor("Fill Color", &v.fill_color, &d.fill_color);
            drawColor("Activated Color", &v.activated_color, &d.activated_color);
            drawThickness("Activated Thickness", &v.activated_thickness, &d.activated_thickness);
        }
    }.call;
    const drawRoundCount = struct {
        fn call(
            label: [:0]const u8,
            v: *model.MatchBarSettings.RoundCount,
            d: *const model.MatchBarSettings.RoundCount,
        ) void {
            imgui.igText("%s", label.ptr);
            imgui.igPushID_Str(label);
            defer imgui.igPopID();
            imgui.igIndent(0);
            defer imgui.igUnindent(0);
            drawColor("Empty Circle Color", &v.empty_circle_color, &d.empty_circle_color);
            drawColor("Filled Circle Color", &v.filled_circle_color, &d.filled_circle_color);
            drawDuration("Animation Duration", &v.animation_duration, &d.animation_duration);
        }
    }.call;

    drawBool("Show In Main Window", &value.show_in_main_window, &default.show_in_main_window);

    drawHealthBar("Health Bar", &value.health_bar, &default.health_bar);
    drawHeatBar("Heat Bar", &value.heat_bar, &default.heat_bar);
    drawRoundCount("Round Count", &value.round_count, &default.round_count);
}

fn drawDetailsSettings(value: *model.DetailsSettings, default: *const model.DetailsSettings) void {
    const drawRowsEnabled = struct {
        fn call(
            label: [:0]const u8,
            v: *model.DetailsSettings.RowsEnabled,
            d: *const model.DetailsSettings.RowsEnabled,
        ) void {
            imgui.igText("%s", label.ptr);
            imgui.igPushID_Str(label);
            defer imgui.igPopID();
            imgui.igIndent(0);
            defer imgui.igUnindent(0);
            const info = @typeInfo(ui.Details).@"struct";
            inline for (info.field_names, info.field_types) |field_name, Field| {
                drawBool(Field.display_name, &@field(v, field_name), &@field(d, field_name));
                if (imgui.igIsItemHovered(0)) {
                    imgui.igSetTooltip(Field.display_description);
                }
            }
            if (imgui.igButton("Enable All", .{})) {
                inline for (@typeInfo(ui.Details).@"struct".field_names) |field_name| {
                    @field(v, field_name) = true;
                }
            }
            imgui.igSameLine(0, -1);
            if (imgui.igButton("Disable All", .{})) {
                inline for (@typeInfo(ui.Details).@"struct".field_names) |field_name| {
                    @field(v, field_name) = false;
                }
            }
            imgui.igSameLine(0, -1);
            if (imgui.igButton("Reset All To Default Value", .{})) {
                v.* = d.*;
            }
        }
    }.call;
    const column_names = std.enums.EnumFieldStruct(model.DetailsSettings.Column, [:0]const u8, null){
        .player_1 = "Player 1",
        .player_2 = "Player 2",
        .left_player = "Left Player",
        .right_player = "Right Player",
        .main_player = "Main Player",
        .secondary_player = "Secondary Player",
    };
    drawEnum(model.DetailsSettings.Column, "Column 1", &column_names, &value.column_1, &default.column_1);
    drawEnum(model.DetailsSettings.Column, "Column 2", &column_names, &value.column_2, &default.column_2);
    drawFloat("Fade Out Duration", &value.fade_out_duration, &default.fade_out_duration, 0.01, 0, 10, "%.2f s", 0);
    drawFloat("Fade Out Alpha", &value.fade_out_alpha, &default.fade_out_alpha, 0.01, 0, 1, "%.2f", 0);
    drawRowsEnabled("Enabled Rows", &value.rows_enabled, &default.rows_enabled);
}

fn drawBool(label: [:0]const u8, value: *bool, default: *const bool) void {
    imgui.igPushID_Str(label);
    drawDefaultButton(value, default);
    imgui.igPopID();
    imgui.igSameLine(0, -1);
    _ = imgui.igCheckbox(label, value);
}

fn drawLength(label: [:0]const u8, value: *f32, default: *const f32) void {
    drawFloat(label, value, default, 1, 0, 10000, "%.0f cm", 0);
}

fn drawThickness(label: [:0]const u8, value: *f32, default: *const f32) void {
    drawFloat(label, value, default, 0.1, 0, 100, "%.1f px", 0);
}

fn drawDuration(label: [:0]const u8, value: *f32, default: *const f32) void {
    drawFloat(label, value, default, 0.1, 0, 100, "%.1f s", 0);
}

fn drawScale(label: [:0]const u8, value: *f32, default: *const f32) void {
    drawFloat(label, value, default, 0.1, 0, 100, "%.1fx", 0);
}

fn drawColor(label: [:0]const u8, value: *sdk.math.Vec4, default: *const sdk.math.Vec4) void {
    imgui.igPushID_Str(label);
    drawDefaultButton(value, default);
    imgui.igPopID();
    imgui.igSameLine(0, -1);
    _ = imgui.igColorEdit4(label, &value.array, 0);
}

fn drawFloat(
    label: [:0]const u8,
    value: *f32,
    default: *const f32,
    step: f32,
    min: f32,
    max: f32,
    format: [:0]const u8,
    flags: imgui.ImGuiInputTextFlags,
) void {
    imgui.igPushID_Str(label);
    drawDefaultButton(value, default);
    imgui.igPopID();
    imgui.igSameLine(0, -1);
    _ = imgui.igDragFloat(label, value, step, min, max, format, flags);
}

fn drawDisplayScaledFloat(
    label: [:0]const u8,
    value: *f32,
    default: *const f32,
    display_scale: f32,
    step: f32,
    min: f32,
    max: f32,
    format: [:0]const u8,
) void {
    imgui.igPushID_Str(label);
    drawDefaultButton(value, default);
    imgui.igPopID();
    imgui.igSameLine(0, -1);
    var displayed_value = value.* * display_scale;
    if (imgui.igDragFloat(label, &displayed_value, step, min, max, format, 0)) {
        value.* = displayed_value / display_scale;
    }
}

fn drawEnum(
    comptime Type: type,
    label: [:0]const u8,
    names: *const std.enums.EnumFieldStruct(Type, [:0]const u8, null),
    value: *Type,
    default: *const Type,
) void {
    if (@typeInfo(Type) != .@"enum") {
        @compileError("Expected Type to be an enum type but got: " ++ @typeName(Type));
    }
    imgui.igPushID_Str(label);
    drawDefaultButton(value, default);
    imgui.igPopID();
    imgui.igSameLine(0, -1);
    const array = std.EnumArray(Type, [:0]const u8).init(names.*);
    if (imgui.igBeginCombo(label, array.get(value.*), 0)) {
        defer imgui.igEndCombo();
        for (std.enums.values(Type)) |current_value| {
            if (imgui.igSelectable_Bool(array.get(current_value), value.* == current_value, 0, .{})) {
                value.* = current_value;
            }
        }
    }
}

fn drawDefaultButton(value: anytype, default: *const @TypeOf(value.*)) void {
    imgui.igBeginDisabled(std.meta.eql(value.*, default.*));
    defer imgui.igEndDisabled();
    if (imgui.igButton(" ↺ ###default", .{})) {
        value.* = default.*;
    }
    if (imgui.igIsItemHovered(0)) {
        imgui.igSetTooltip("Reset To Default Value");
    }
}

const testing = std.testing;

test "reset settings to defaults button should set settings to default value when clicked and confirmed" {
    const Test = struct {
        const default_settings = model.Settings{};
        var settings = default_settings;
        var ui_settings: Settings = undefined;

        fn guiFunction(_: sdk.ui.TestContext) !void {
            imgui.igSetNextWindowSize(.{ .x = 720, .y = 480 }, imgui.ImGuiCond_Always);
            _ = imgui.igBegin("Window", null, 0);
            ui_settings.draw(testing.io, &settings);
            imgui.igEnd();
            sdk.ui.toasts.draw();
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            sdk.ui.toasts.update(100);
            ctx.setRef("Window");
            ctx.itemClick("**/General", imgui.ImGuiMouseButton_Left, 0);
            ctx.setRef(ctx.windowInfo("layout/content", 0).Window);

            settings.ingame_camera.thickness = 123;
            try testing.expect(!std.meta.eql(default_settings, settings));

            ctx.itemClick("Reset Settings To Defaults", imgui.ImGuiMouseButton_Left, 0);
            ctx.itemClick("//$FOCUSED/Cancel", imgui.ImGuiMouseButton_Left, 0);

            try testing.expect(!std.meta.eql(default_settings, settings));
            try ctx.expectItemNotExists("//toast-0");

            ctx.itemClick("Reset Settings To Defaults", imgui.ImGuiMouseButton_Left, 0);
            ctx.itemClick("//$FOCUSED/Reset", imgui.ImGuiMouseButton_Left, 0);

            try ctx.expectItemExists("//toast-0/Settings set to default values.");
            try testing.expectEqual(default_settings, settings);
        }
    };
    Test.ui_settings = .init(testing.allocator);
    defer Test.ui_settings.deinit();
    sdk.ui.toasts.setIo(testing.io);
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "reload settings button should load the same settings that the save button saved" {
    const Test = struct {
        var settings = model.Settings{};
        var ui_settings: Settings = undefined;

        fn guiFunction(_: sdk.ui.TestContext) !void {
            imgui.igSetNextWindowSize(.{ .x = 720, .y = 480 }, imgui.ImGuiCond_Always);
            _ = imgui.igBegin("Window", null, 0);
            ui_settings.draw(testing.io, &settings);
            imgui.igEnd();
            sdk.ui.toasts.draw();
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            sdk.ui.toasts.update(100);
            settings.ingame_camera.thickness = 123;

            ctx.setRef("Window");
            ctx.itemClick("Save", imgui.ImGuiMouseButton_Left, 0);
            while (ctx.itemExists("Saving...")) {
                ctx.yield(1);
            }
            defer std.Io.Dir.cwd().deleteFile(testing.io, model.Settings.file_name) catch {
                @panic("Failed to clean up test file.");
            };
            try ctx.expectItemExists("Save");

            const saved_settings = settings;
            settings.ingame_camera.thickness = 456;
            try testing.expect(!std.meta.eql(settings, saved_settings));
            try ctx.expectItemExists("//toast-0/Settings saved successfully.");
            sdk.ui.toasts.update(100);

            ctx.itemClick("**/General", imgui.ImGuiMouseButton_Left, 0);
            ctx.setRef(ctx.windowInfo("layout/content", 0).Window);
            ctx.itemClick("Reload Settings", imgui.ImGuiMouseButton_Left, 0);
            ctx.itemClick("//$FOCUSED/Cancel", imgui.ImGuiMouseButton_Left, 0);

            try testing.expect(!std.meta.eql(settings, saved_settings));
            try ctx.expectItemNotExists("//toast-0");

            ctx.itemClick("Reload Settings", imgui.ImGuiMouseButton_Left, 0);
            ctx.itemClick("//$FOCUSED/Reload", imgui.ImGuiMouseButton_Left, 0);
            while (ctx.itemExists("Reloading settings...")) {
                ctx.yield(1);
            }
            try ctx.expectItemExists("Reload Settings");

            try testing.expectEqual(saved_settings, settings);
            try ctx.expectItemExists("//toast-0/Settings reloaded successfully.");
        }
    };
    Test.ui_settings = .init(testing.allocator);
    defer Test.ui_settings.deinit();
    sdk.ui.toasts.setIo(testing.io);
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "player settings separation should function correctly" {
    const Test = struct {
        var settings = model.Settings{};
        var ui_settings: Settings = undefined;

        fn guiFunction(_: sdk.ui.TestContext) !void {
            imgui.igSetNextWindowSize(.{ .x = 720, .y = 480 }, imgui.ImGuiCond_Always);
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            ui_settings.draw(testing.io, &settings);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            const current = &settings.skeletons;

            ctx.setRef("Window");
            ctx.itemClick("**/Skeletons", imgui.ImGuiMouseButton_Left, 0);
            ctx.setRef(ctx.windowInfo("layout/content", 0).Window);

            ctx.itemClick("Player Separation", imgui.ImGuiMouseButton_Left, 0);
            ctx.itemClick("//$FOCUSED/Same Settings", imgui.ImGuiMouseButton_Left, 0);

            try testing.expectEqual(.same, current.mode);
            ctx.itemUncheck("Enabled", 0);
            try testing.expectEqual(false, current.players[0].enabled);
            ctx.itemCheck("Enabled", 0);
            try testing.expectEqual(true, current.players[0].enabled);

            ctx.itemClick("Player Separation", imgui.ImGuiMouseButton_Left, 0);
            ctx.itemClick("//$FOCUSED/Player 1 \\/ Player 2", imgui.ImGuiMouseButton_Left, 0);

            try testing.expectEqual(.id_separated, current.mode);
            ctx.itemUncheck("**/Player 1/Enabled", 0);
            try testing.expectEqual(false, current.players[0].enabled);
            ctx.itemCheck("**/Player 1/Enabled", 0);
            try testing.expectEqual(true, current.players[0].enabled);
            ctx.itemUncheck("**/Player 2/Enabled", 0);
            try testing.expectEqual(false, current.players[1].enabled);
            ctx.itemCheck("**/Player 2/Enabled", 0);
            try testing.expectEqual(true, current.players[1].enabled);

            ctx.itemClick("Player Separation", imgui.ImGuiMouseButton_Left, 0);
            ctx.itemClick("//$FOCUSED/Left Player \\/ Right Player", imgui.ImGuiMouseButton_Left, 0);

            try testing.expectEqual(.side_separated, current.mode);
            ctx.itemUncheck("**/Left Player/Enabled", 0);
            try testing.expectEqual(false, current.players[0].enabled);
            ctx.itemCheck("**/Left Player/Enabled", 0);
            try testing.expectEqual(true, current.players[0].enabled);
            ctx.itemUncheck("**/Right Player/Enabled", 0);
            try testing.expectEqual(false, current.players[1].enabled);
            ctx.itemCheck("**/Right Player/Enabled", 0);
            try testing.expectEqual(true, current.players[1].enabled);

            ctx.itemClick("Player Separation", imgui.ImGuiMouseButton_Left, 0);
            ctx.itemClick("//$FOCUSED/Main Player \\/ Secondary Player", imgui.ImGuiMouseButton_Left, 0);

            try testing.expectEqual(.role_separated, current.mode);
            ctx.itemUncheck("**/Main Player/Enabled", 0);
            try testing.expectEqual(false, current.players[0].enabled);
            ctx.itemCheck("**/Main Player/Enabled", 0);
            try testing.expectEqual(true, current.players[0].enabled);
            ctx.itemUncheck("**/Secondary Player/Enabled", 0);
            try testing.expectEqual(false, current.players[1].enabled);
            ctx.itemCheck("**/Secondary Player/Enabled", 0);
            try testing.expectEqual(true, current.players[1].enabled);
        }
    };
    Test.ui_settings = .init(testing.allocator);
    defer Test.ui_settings.deinit();
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "general settings should function correctly" {
    const Test = struct {
        const default_settings = model.Settings{};
        var settings = default_settings;
        var ui_settings: Settings = undefined;

        fn guiFunction(_: sdk.ui.TestContext) !void {
            imgui.igSetNextWindowSize(.{ .x = 720, .y = 480 }, imgui.ImGuiCond_Always);
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            ui_settings.draw(testing.io, &settings);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            const current = &settings.general;
            const default = &default_settings.general;

            ctx.setRef("Window");
            ctx.itemClick("**/General", imgui.ImGuiMouseButton_Left, 0);
            ctx.setRef(ctx.windowInfo("layout/content", 0).Window);

            ctx.itemClick("User Interface/Layout", imgui.ImGuiMouseButton_Left, 0);
            ctx.itemClick("//$FOCUSED/Menu Bar", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(.menu_bar, current.ui.layout);
            ctx.itemClick("User Interface/Layout/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.ui.layout, current.ui.layout);

            ctx.itemInputValueFloat("User Interface/Font Size", UiFontSizeInput.min_value + 5);
            try testing.expectEqual(UiFontSizeInput.min_value + 5, current.ui.font_size);
            ctx.itemInputValueFloat("User Interface/Font Size", UiFontSizeInput.min_value - 100);
            try testing.expectEqual(UiFontSizeInput.min_value, current.ui.font_size);
            ctx.itemInputValueFloat("User Interface/Font Size", UiFontSizeInput.max_value + 100);
            try testing.expectEqual(UiFontSizeInput.max_value, current.ui.font_size);
            ctx.itemClick("User Interface/Font Size/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.ui.font_size, current.ui.font_size);

            ctx.itemInputValueFloat("User Interface/Background Color/##X", 153);
            try testing.expectEqual(0.6, current.ui.background_color.x());
            ctx.itemClick("User Interface/Background Color/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.ui.background_color, current.ui.background_color);

            ctx.itemClick("User Interface/Show RAM Usage", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(!default.ui.show_memory_usage, current.ui.show_memory_usage);
            ctx.itemClick("User Interface/Show RAM Usage/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.ui.show_memory_usage, current.ui.show_memory_usage);

            ctx.itemClick("User Interface/Show Version Info", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(!default.ui.show_version_info, current.ui.show_version_info);
            ctx.itemClick("User Interface/Show Version Info/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.ui.show_version_info, current.ui.show_version_info);

            ctx.itemInputValueFloat("2D Rendering/Thickness Scale", 123);
            try testing.expectEqual(123, current.rendering_2d.thickness_scale);
            ctx.itemClick("2D Rendering/Thickness Scale/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.rendering_2d.thickness_scale, current.rendering_2d.thickness_scale);

            ctx.itemUncheck("3D Rendering/Enabled", 0);
            try testing.expectEqual(false, current.rendering_3d.enabled);
            ctx.itemClick("3D Rendering/Enabled/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.rendering_3d.enabled, current.rendering_3d.enabled);
            ctx.itemCheck("3D Rendering/Enabled", 0);
            try testing.expectEqual(true, current.rendering_3d.enabled);

            ctx.itemUncheck("3D Rendering/Enable Depth", 0);
            try testing.expectEqual(false, current.rendering_3d.enable_depth);
            ctx.itemCheck("3D Rendering/Enable Depth", 0);
            try testing.expectEqual(true, current.rendering_3d.enable_depth);
            ctx.itemClick("3D Rendering/Enable Depth/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.rendering_3d.enable_depth, current.rendering_3d.enable_depth);

            ctx.itemInputValueFloat("3D Rendering/Occluded Alpha", 0.123);
            try testing.expectEqual(0.123, current.rendering_3d.occluded_alpha);
            ctx.itemClick("3D Rendering/Occluded Alpha/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.rendering_3d.occluded_alpha, current.rendering_3d.occluded_alpha);

            ctx.itemInputValueFloat("3D Rendering/Fill Alpha", 0.456);
            try testing.expectEqual(0.456, current.rendering_3d.fill_alpha);
            ctx.itemClick("3D Rendering/Fill Alpha/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.rendering_3d.fill_alpha, current.rendering_3d.fill_alpha);

            ctx.itemInputValueFloat("3D Rendering/Thickness Scale", 123);
            try testing.expectEqual(123, current.rendering_3d.thickness_scale);
            ctx.itemClick("3D Rendering/Thickness Scale/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.rendering_3d.thickness_scale, current.rendering_3d.thickness_scale);

            ctx.itemInputValueFloat("3D Rendering/Anti-Aliasing", 123);
            try testing.expectEqual(123, current.rendering_3d.anti_aliasing);
            ctx.itemClick("3D Rendering/Anti-Aliasing/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.rendering_3d.anti_aliasing, current.rendering_3d.anti_aliasing);
        }
    };
    Test.ui_settings = .init(testing.allocator);
    defer Test.ui_settings.deinit();
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "automation settings should function correctly" {
    const Test = struct {
        const default_settings = model.Settings{};
        var settings = default_settings;
        var ui_settings: Settings = undefined;

        fn guiFunction(_: sdk.ui.TestContext) !void {
            imgui.igSetNextWindowSize(.{ .x = 720, .y = 480 }, imgui.ImGuiCond_Always);
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            ui_settings.draw(testing.io, &settings);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            const current = &settings.automation;
            const default = &default_settings.automation;

            ctx.setRef("Window");
            ctx.itemClick("**/Automation", imgui.ImGuiMouseButton_Left, 0);
            ctx.setRef(ctx.windowInfo("layout/content", 0).Window);

            ctx.itemUncheck("Enabled", 0);
            try testing.expectEqual(false, current.enabled);
            ctx.itemClick("Enabled/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.enabled, current.enabled);
            ctx.itemCheck("Enabled", 0);
            try testing.expectEqual(true, current.enabled);

            ctx.itemClick("Live Games", imgui.ImGuiMouseButton_Left, 0);
            ctx.itemClick("//$FOCUSED/Do Not Record", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(.do_not_record, current.live_games);
            ctx.itemClick("Live Games/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.live_games, current.live_games);

            ctx.itemClick("Replays", imgui.ImGuiMouseButton_Left, 0);
            ctx.itemClick("//$FOCUSED/Only Record", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(.only_record, current.replays);
            ctx.itemClick("Replays/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.replays, current.replays);

            ctx.itemClick("Save Format", imgui.ImGuiMouseButton_Left, 0);
            ctx.itemClick("//$FOCUSED/###json", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(.json, current.save_format);
            ctx.itemClick("Save Format/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.save_format, current.save_format);
        }
    };
    Test.ui_settings = .init(testing.allocator);
    defer Test.ui_settings.deinit();
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "hit line settings should function correctly" {
    const Test = struct {
        const default_settings = model.Settings{};
        var settings = default_settings;
        var ui_settings: Settings = undefined;

        fn guiFunction(_: sdk.ui.TestContext) !void {
            imgui.igSetNextWindowSize(.{ .x = 720, .y = 480 }, imgui.ImGuiCond_Always);
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            ui_settings.draw(testing.io, &settings);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            const current = &settings.hit_lines.players[0];
            const default = &default_settings.hit_lines.players[0];

            ctx.setRef("Window");
            ctx.itemClick("**/Hit Lines", imgui.ImGuiMouseButton_Left, 0);
            ctx.setRef(ctx.windowInfo("layout/content", 0).Window);
            ctx.itemClick("Player Separation", imgui.ImGuiMouseButton_Left, 0);
            ctx.itemClick("//$FOCUSED/Same Settings", imgui.ImGuiMouseButton_Left, 0);

            ctx.itemUncheck("Enabled", 0);
            try testing.expectEqual(false, current.enabled);
            ctx.itemClick("Enabled/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.enabled, current.enabled);
            ctx.itemCheck("Enabled", 0);
            try testing.expectEqual(true, current.enabled);

            ctx.itemInputValueFloat("Lingering Duration", 123);
            try testing.expectEqual(123, current.duration);
            ctx.itemClick("Lingering Duration/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.duration, current.duration);

            ctx.itemUncheck("Normal Hit Lines/Enabled", 0);
            try testing.expectEqual(false, current.normal.enabled);
            ctx.itemClick("Normal Hit Lines/Enabled/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.normal.enabled, current.normal.enabled);
            ctx.itemCheck("Normal Hit Lines/Enabled", 0);
            try testing.expectEqual(true, current.normal.enabled);

            ctx.itemInputValueFloat("Normal Hit Lines/Fill/Colors/High/##X", 153);
            try testing.expectEqual(0.6, current.normal.fill.colors.get(.high).x());
            ctx.itemClick("Normal Hit Lines/Fill/Colors/High/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.normal.fill.colors.get(.high), current.normal.fill.colors.get(.high));

            ctx.itemInputValueFloat("Normal Hit Lines/Fill/Thickness", 123);
            try testing.expectEqual(123, current.normal.fill.thickness);
            ctx.itemClick("Normal Hit Lines/Fill/Thickness/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.normal.fill.thickness, current.normal.fill.thickness);

            ctx.itemInputValueFloat("Normal Hit Lines/Outline/Colors/Mid/##Y", 153);
            try testing.expectEqual(0.6, current.normal.outline.colors.get(.mid).y());
            ctx.itemClick("Normal Hit Lines/Outline/Colors/Mid/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.normal.outline.colors.get(.mid), current.normal.outline.colors.get(.mid));

            ctx.itemInputValueFloat("Normal Hit Lines/Outline/Thickness", 123);
            try testing.expectEqual(123, current.normal.outline.thickness);
            ctx.itemClick("Normal Hit Lines/Outline/Thickness/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.normal.outline.thickness, current.normal.outline.thickness);

            ctx.itemInputValueFloat("Inactive Or Crushed Hit Lines/Fill/Colors/Low/##Z", 153);
            try testing.expectEqual(0.6, current.inactive_or_crushed.fill.colors.get(.low).z());
            ctx.itemClick("Inactive Or Crushed Hit Lines/Fill/Colors/Low/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(
                default.inactive_or_crushed.fill.colors.get(.low),
                current.inactive_or_crushed.fill.colors.get(.low),
            );

            ctx.itemInputValueFloat("Inactive Or Crushed Hit Lines/Fill/Thickness", 123);
            try testing.expectEqual(123, current.inactive_or_crushed.fill.thickness);
            ctx.itemClick("Inactive Or Crushed Hit Lines/Fill/Thickness/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(
                default.inactive_or_crushed.fill.thickness,
                current.inactive_or_crushed.fill.thickness,
            );

            ctx.itemInputValueFloat("Inactive Or Crushed Hit Lines/Outline/Colors/Special Low/##W", 153);
            try testing.expectEqual(0.6, current.inactive_or_crushed.outline.colors.get(.special_low).w());
            ctx.itemClick(
                "Inactive Or Crushed Hit Lines/Outline/Colors/Special Low/###default",
                imgui.ImGuiMouseButton_Left,
                0,
            );
            try testing.expectEqual(
                default.inactive_or_crushed.outline.colors.get(.special_low),
                current.inactive_or_crushed.outline.colors.get(.special_low),
            );

            ctx.itemInputValueFloat("Inactive Or Crushed Hit Lines/Outline/Thickness", 123);
            try testing.expectEqual(123, current.inactive_or_crushed.outline.thickness);
            ctx.itemClick("Inactive Or Crushed Hit Lines/Outline/Thickness/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(
                default.inactive_or_crushed.outline.thickness,
                current.inactive_or_crushed.outline.thickness,
            );

            ctx.itemClick("Projectile Lingering", imgui.ImGuiMouseButton_Left, 0);
            ctx.itemClick("//$FOCUSED/Off", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(.off, current.projectile_lingering);
            ctx.itemClick("Projectile Lingering/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.projectile_lingering, current.projectile_lingering);

            ctx.itemUncheck("Thick Hit Line Volumes/Enabled", 0);
            try testing.expectEqual(false, current.volume.enabled);
            ctx.itemClick("Thick Hit Line Volumes/Enabled/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.volume.enabled, current.volume.enabled);
            ctx.itemCheck("Thick Hit Line Volumes/Enabled", 0);
            try testing.expectEqual(true, current.volume.enabled);

            ctx.itemInputValueFloat("Thick Hit Line Volumes/Thickness", 123);
            try testing.expectEqual(123, current.volume.thickness);
            ctx.itemClick("Thick Hit Line Volumes/Thickness/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.volume.thickness, current.volume.thickness);
        }
    };
    Test.ui_settings = .init(testing.allocator);
    defer Test.ui_settings.deinit();
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "hurt cylinders settings should function correctly" {
    const Test = struct {
        const default_settings = model.Settings{};
        var settings = default_settings;
        var ui_settings: Settings = undefined;

        fn guiFunction(_: sdk.ui.TestContext) !void {
            imgui.igSetNextWindowSize(.{ .x = 720, .y = 480 }, imgui.ImGuiCond_Always);
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            ui_settings.draw(testing.io, &settings);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            const current = &settings.hurt_cylinders.players[0];
            const default = &default_settings.hurt_cylinders.players[0];

            ctx.setRef("Window");
            ctx.itemClick("**/Hurt Cylinders", imgui.ImGuiMouseButton_Left, 0);
            ctx.setRef(ctx.windowInfo("layout/content", 0).Window);
            ctx.itemClick("Player Separation", imgui.ImGuiMouseButton_Left, 0);
            ctx.itemClick("//$FOCUSED/Same Settings", imgui.ImGuiMouseButton_Left, 0);

            ctx.itemUncheck("Enabled", 0);
            try testing.expectEqual(false, current.enabled);
            ctx.itemClick("Enabled/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.enabled, current.enabled);
            ctx.itemCheck("Enabled", 0);
            try testing.expectEqual(true, current.enabled);

            ctx.itemUncheck("Normal Hurt Cylinders/Enabled", 0);
            try testing.expectEqual(false, current.normal.enabled);
            ctx.itemClick("Normal Hurt Cylinders/Enabled/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.normal.enabled, current.normal.enabled);
            ctx.itemCheck("Normal Hurt Cylinders/Enabled", 0);
            try testing.expectEqual(true, current.normal.enabled);

            ctx.itemInputValueFloat("Normal Hurt Cylinders/Normal/Color/##X", 153);
            try testing.expectEqual(0.6, current.normal.normal.color.x());
            ctx.itemClick("Normal Hurt Cylinders/Normal/Color/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.normal.normal.color, current.normal.normal.color);

            ctx.itemInputValueFloat("Normal Hurt Cylinders/High Crushing/Thickness", 123);
            try testing.expectEqual(123, current.normal.high_crushing.thickness);
            ctx.itemClick("Normal Hurt Cylinders/High Crushing/Thickness/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.normal.high_crushing.thickness, current.normal.high_crushing.thickness);

            ctx.itemUncheck("Power-Crushing Hurt Cylinders/Enabled", 0);
            try testing.expectEqual(false, current.power_crushing.enabled);
            ctx.itemClick("Power-Crushing Hurt Cylinders/Enabled/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.power_crushing.enabled, current.power_crushing.enabled);
            ctx.itemCheck("Power-Crushing Hurt Cylinders/Enabled", 0);
            try testing.expectEqual(true, current.power_crushing.enabled);

            ctx.itemInputValueFloat("Power-Crushing Hurt Cylinders/Low Crushing/Color/##Y", 153);
            try testing.expectEqual(0.6, current.power_crushing.low_crushing.color.y());
            ctx.itemClick("Power-Crushing Hurt Cylinders/Low Crushing/Color/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(
                default.power_crushing.low_crushing.color,
                current.power_crushing.low_crushing.color,
            );

            ctx.itemInputValueFloat("Power-Crushing Hurt Cylinders/Invincible/Thickness", 123);
            try testing.expectEqual(123, current.power_crushing.invincible.thickness);
            ctx.itemClick("Power-Crushing Hurt Cylinders/Invincible/Thickness/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(
                default.power_crushing.invincible.thickness,
                current.power_crushing.invincible.thickness,
            );

            ctx.itemUncheck("Connected (Hit) Hurt Cylinders/Enabled", 0);
            try testing.expectEqual(false, current.connected.enabled);
            ctx.itemClick("Connected (Hit) Hurt Cylinders/Enabled/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.connected.enabled, current.connected.enabled);
            ctx.itemCheck("Connected (Hit) Hurt Cylinders/Enabled", 0);
            try testing.expectEqual(true, current.connected.enabled);

            ctx.itemInputValueFloat("Connected (Hit) Hurt Cylinders/Color/##Z", 153);
            try testing.expectEqual(0.6, current.connected.color.z());
            ctx.itemClick("Connected (Hit) Hurt Cylinders/Color/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.connected.color, current.connected.color);

            ctx.itemInputValueFloat("Connected (Hit) Hurt Cylinders/Thickness", 123);
            try testing.expectEqual(123, current.connected.thickness);
            ctx.itemClick("Connected (Hit) Hurt Cylinders/Thickness/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.connected.thickness, current.connected.thickness);

            ctx.itemInputValueFloat("Connected (Hit) Hurt Cylinders/Duration", 123);
            try testing.expectEqual(123, current.connected.duration);
            ctx.itemClick("Connected (Hit) Hurt Cylinders/Duration/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.connected.duration, current.connected.duration);

            ctx.itemUncheck("Lingering Hurt Cylinders/Enabled", 0);
            try testing.expectEqual(false, current.lingering.enabled);
            ctx.itemClick("Lingering Hurt Cylinders/Enabled/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.lingering.enabled, current.lingering.enabled);
            ctx.itemCheck("Lingering Hurt Cylinders/Enabled", 0);
            try testing.expectEqual(true, current.lingering.enabled);

            ctx.itemInputValueFloat("Lingering Hurt Cylinders/Color/##W", 153);
            try testing.expectEqual(0.6, current.lingering.color.w());
            ctx.itemClick("Lingering Hurt Cylinders/Color/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.lingering.color, current.lingering.color);

            ctx.itemInputValueFloat("Lingering Hurt Cylinders/Thickness", 123);
            try testing.expectEqual(123, current.lingering.thickness);
            ctx.itemClick("Lingering Hurt Cylinders/Thickness/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.lingering.thickness, current.lingering.thickness);

            ctx.itemInputValueFloat("Lingering Hurt Cylinders/Duration", 123);
            try testing.expectEqual(123, current.lingering.duration);
            ctx.itemClick("Lingering Hurt Cylinders/Duration/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.lingering.duration, current.lingering.duration);
        }
    };
    Test.ui_settings = .init(testing.allocator);
    defer Test.ui_settings.deinit();
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "colliders settings should function correctly" {
    const Test = struct {
        const default_settings = model.Settings{};
        var settings = default_settings;
        var ui_settings: Settings = undefined;

        fn guiFunction(_: sdk.ui.TestContext) !void {
            imgui.igSetNextWindowSize(.{ .x = 720, .y = 480 }, imgui.ImGuiCond_Always);
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            ui_settings.draw(testing.io, &settings);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            const current = &settings.colliders.players[0];
            const default = &default_settings.colliders.players[0];

            ctx.setRef("Window");
            ctx.itemClick("**/Colliders", imgui.ImGuiMouseButton_Left, 0);
            ctx.setRef(ctx.windowInfo("layout/content", 0).Window);
            ctx.itemClick("Player Separation", imgui.ImGuiMouseButton_Left, 0);
            ctx.itemClick("//$FOCUSED/Same Settings", imgui.ImGuiMouseButton_Left, 0);

            ctx.itemCheck("Enabled", 0);
            try testing.expectEqual(true, current.enabled);
            ctx.itemClick("Enabled/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.enabled, current.enabled);
            ctx.itemCheck("Enabled", 0);
            try testing.expectEqual(true, current.enabled);

            ctx.itemUncheck("Player Colliders/Enabled", 0);
            try testing.expectEqual(false, current.player_colliders.enabled);
            ctx.itemClick("Player Colliders/Enabled/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.player_colliders.enabled, current.player_colliders.enabled);
            ctx.itemCheck("Player Colliders/Enabled", 0);
            try testing.expectEqual(true, current.player_colliders.enabled);

            ctx.itemInputValueFloat("Player Colliders/Color/##X", 153);
            try testing.expectEqual(0.6, current.player_colliders.color.x());
            ctx.itemClick("Player Colliders/Color/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.player_colliders.color, current.player_colliders.color);

            ctx.itemInputValueFloat("Player Colliders/Thickness", 123);
            try testing.expectEqual(123, current.player_colliders.thickness);
            ctx.itemClick("Player Colliders/Thickness/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.player_colliders.thickness, current.player_colliders.thickness);

            ctx.itemUncheck("Wall Colliders/Enabled", 0);
            try testing.expectEqual(false, current.wall_colliders.enabled);
            ctx.itemClick("Wall Colliders/Enabled/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.wall_colliders.enabled, current.wall_colliders.enabled);
            ctx.itemCheck("Wall Colliders/Enabled", 0);
            try testing.expectEqual(true, current.wall_colliders.enabled);

            ctx.itemInputValueFloat("Wall Colliders/Color/##X", 153);
            try testing.expectEqual(0.6, current.wall_colliders.color.x());
            ctx.itemClick("Wall Colliders/Color/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.wall_colliders.color, current.wall_colliders.color);

            ctx.itemInputValueFloat("Wall Colliders/Thickness", 123);
            try testing.expectEqual(123, current.wall_colliders.thickness);
            ctx.itemClick("Wall Colliders/Thickness/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.wall_colliders.thickness, current.wall_colliders.thickness);
        }
    };
    Test.ui_settings = .init(testing.allocator);
    defer Test.ui_settings.deinit();
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "skeletons settings should function correctly" {
    const Test = struct {
        const default_settings = model.Settings{};
        var settings = default_settings;
        var ui_settings: Settings = undefined;

        fn guiFunction(_: sdk.ui.TestContext) !void {
            imgui.igSetNextWindowSize(.{ .x = 720, .y = 480 }, imgui.ImGuiCond_Always);
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            ui_settings.draw(testing.io, &settings);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            const current = &settings.skeletons.players[0];
            const default = &default_settings.skeletons.players[0];

            ctx.setRef("Window");
            ctx.itemClick("**/Skeletons", imgui.ImGuiMouseButton_Left, 0);
            ctx.setRef(ctx.windowInfo("layout/content", 0).Window);
            ctx.itemClick("Player Separation", imgui.ImGuiMouseButton_Left, 0);
            ctx.itemClick("//$FOCUSED/Same Settings", imgui.ImGuiMouseButton_Left, 0);

            ctx.itemUncheck("Enabled", 0);
            try testing.expectEqual(false, current.enabled);
            ctx.itemClick("Enabled/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.enabled, current.enabled);
            ctx.itemCheck("Enabled", 0);
            try testing.expectEqual(true, current.enabled);

            ctx.itemInputValueFloat("Colors/Not Blocking/##X", 153);
            try testing.expectEqual(0.6, current.colors.get(.not_blocking).x());
            ctx.itemClick("Colors/Not Blocking/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.colors.get(.not_blocking), current.colors.get(.not_blocking));

            ctx.itemInputValueFloat("Colors/Neutral Blocking Mids/##Y", 153);
            try testing.expectEqual(0.6, current.colors.get(.neutral_blocking_mids).y());
            ctx.itemClick("Colors/Neutral Blocking Mids/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(
                default.colors.get(.neutral_blocking_mids),
                current.colors.get(.neutral_blocking_mids),
            );

            ctx.itemInputValueFloat("Colors/Fully Blocking Mids/##Z", 153);
            try testing.expectEqual(0.6, current.colors.get(.fully_blocking_mids).z());
            ctx.itemClick("Colors/Fully Blocking Mids/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.colors.get(.fully_blocking_mids), current.colors.get(.fully_blocking_mids));

            ctx.itemInputValueFloat("Colors/Neutral Blocking Lows/##W", 153);
            try testing.expectEqual(0.6, current.colors.get(.neutral_blocking_lows).w());
            ctx.itemClick("Colors/Neutral Blocking Lows/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(
                default.colors.get(.neutral_blocking_lows),
                current.colors.get(.neutral_blocking_lows),
            );

            ctx.itemInputValueFloat("Colors/Fully Blocking Lows/##X", 153);
            try testing.expectEqual(0.6, current.colors.get(.fully_blocking_lows).x());
            ctx.itemClick("Colors/Fully Blocking Lows/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.colors.get(.fully_blocking_lows), current.colors.get(.fully_blocking_lows));

            ctx.itemInputValueFloat("Thickness", 123);
            try testing.expectEqual(123, current.thickness);
            ctx.itemClick("Thickness/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.thickness, current.thickness);

            ctx.itemInputValueFloat("Can't Interact Alpha", 0.123);
            try testing.expectEqual(0.123, current.cant_interact_alpha);
            ctx.itemClick("Can't Interact Alpha/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.cant_interact_alpha, current.cant_interact_alpha);
        }
    };
    Test.ui_settings = .init(testing.allocator);
    defer Test.ui_settings.deinit();
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "forward directions settings should function correctly" {
    const Test = struct {
        const default_settings = model.Settings{};
        var settings = default_settings;
        var ui_settings: Settings = undefined;

        fn guiFunction(_: sdk.ui.TestContext) !void {
            imgui.igSetNextWindowSize(.{ .x = 720, .y = 480 }, imgui.ImGuiCond_Always);
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            ui_settings.draw(testing.io, &settings);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            const current = &settings.forward_directions.players[0];
            const default = &default_settings.forward_directions.players[0];

            ctx.setRef("Window");
            ctx.itemClick("**/Forward Directions", imgui.ImGuiMouseButton_Left, 0);
            ctx.setRef(ctx.windowInfo("layout/content", 0).Window);
            ctx.itemClick("Player Separation", imgui.ImGuiMouseButton_Left, 0);
            ctx.itemClick("//$FOCUSED/Same Settings", imgui.ImGuiMouseButton_Left, 0);

            ctx.itemUncheck("Enabled", 0);
            try testing.expectEqual(false, current.enabled);
            ctx.itemClick("Enabled/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.enabled, current.enabled);
            ctx.itemCheck("Enabled", 0);
            try testing.expectEqual(true, current.enabled);

            ctx.itemUncheck("Body Direction/Enabled", 0);
            try testing.expectEqual(false, current.body_direction.enabled);
            ctx.itemClick("Body Direction/Enabled/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.body_direction.enabled, current.body_direction.enabled);
            ctx.itemCheck("Body Direction/Enabled", 0);
            try testing.expectEqual(true, current.body_direction.enabled);

            ctx.itemInputValueFloat("Body Direction/Color/##X", 153);
            try testing.expectEqual(0.6, current.body_direction.color.x());
            ctx.itemClick("Body Direction/Color/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.body_direction.color, current.body_direction.color);

            ctx.itemInputValueFloat("Body Direction/Length", 123);
            try testing.expectEqual(123, current.body_direction.length);
            ctx.itemClick("Body Direction/Length/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.body_direction.length, current.body_direction.length);

            ctx.itemInputValueFloat("Body Direction/Thickness", 123);
            try testing.expectEqual(123, current.body_direction.thickness);
            ctx.itemClick("Body Direction/Thickness/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.body_direction.thickness, current.body_direction.thickness);

            ctx.itemInputValueFloat("Body Direction/Height", 123);
            try testing.expectEqual(123, current.body_direction.height);
            ctx.itemClick("Body Direction/Height/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.body_direction.height, current.body_direction.height);

            ctx.itemUncheck("Movement Direction/Enabled", 0);
            try testing.expectEqual(false, current.movement_direction.enabled);
            ctx.itemClick("Movement Direction/Enabled/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.movement_direction.enabled, current.movement_direction.enabled);
            ctx.itemCheck("Movement Direction/Enabled", 0);
            try testing.expectEqual(true, current.movement_direction.enabled);

            ctx.itemInputValueFloat("Movement Direction/Color/##X", 153);
            try testing.expectEqual(0.6, current.movement_direction.color.x());
            ctx.itemClick("Movement Direction/Color/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.movement_direction.color, current.movement_direction.color);

            ctx.itemInputValueFloat("Movement Direction/Length", 123);
            try testing.expectEqual(123, current.movement_direction.length);
            ctx.itemClick("Movement Direction/Length/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.movement_direction.length, current.movement_direction.length);

            ctx.itemInputValueFloat("Movement Direction/Thickness", 123);
            try testing.expectEqual(123, current.movement_direction.thickness);
            ctx.itemClick("Movement Direction/Thickness/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.movement_direction.thickness, current.movement_direction.thickness);

            ctx.itemInputValueFloat("Movement Direction/Height", 123);
            try testing.expectEqual(123, current.movement_direction.height);
            ctx.itemClick("Movement Direction/Height/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.movement_direction.height, current.movement_direction.height);

            ctx.itemUncheck("Predicted Body Direction/Enabled", 0);
            try testing.expectEqual(false, current.predicted_body_direction.enabled);
            ctx.itemClick("Predicted Body Direction/Enabled/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.predicted_body_direction.enabled, current.predicted_body_direction.enabled);
            ctx.itemCheck("Predicted Body Direction/Enabled", 0);
            try testing.expectEqual(true, current.predicted_body_direction.enabled);

            ctx.itemInputValueFloat("Predicted Body Direction/Color/##X", 153);
            try testing.expectEqual(0.6, current.predicted_body_direction.color.x());
            ctx.itemClick("Predicted Body Direction/Color/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.predicted_body_direction.color, current.predicted_body_direction.color);

            ctx.itemInputValueFloat("Predicted Body Direction/Length", 123);
            try testing.expectEqual(123, current.predicted_body_direction.length);
            ctx.itemClick("Predicted Body Direction/Length/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.predicted_body_direction.length, current.predicted_body_direction.length);

            ctx.itemInputValueFloat("Predicted Body Direction/Thickness", 123);
            try testing.expectEqual(123, current.predicted_body_direction.thickness);
            ctx.itemClick("Predicted Body Direction/Thickness/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.predicted_body_direction.thickness, current.predicted_body_direction.thickness);

            ctx.itemInputValueFloat("Predicted Body Direction/Height", 123);
            try testing.expectEqual(123, current.predicted_body_direction.height);
            ctx.itemClick("Predicted Body Direction/Height/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.predicted_body_direction.height, current.predicted_body_direction.height);
        }
    };
    Test.ui_settings = .init(testing.allocator);
    defer Test.ui_settings.deinit();
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "stage settings should function correctly" {
    const Test = struct {
        const default_settings = model.Settings{};
        var settings = default_settings;
        var ui_settings: Settings = undefined;

        fn guiFunction(_: sdk.ui.TestContext) !void {
            imgui.igSetNextWindowSize(.{ .x = 720, .y = 480 }, imgui.ImGuiCond_Always);
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            ui_settings.draw(testing.io, &settings);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            const current = &settings.stage;
            const default = &default_settings.stage;

            ctx.setRef("Window");
            ctx.itemClick("**/Stage", imgui.ImGuiMouseButton_Left, 0);
            ctx.setRef(ctx.windowInfo("layout/content", 0).Window);

            ctx.itemUncheck("Enabled", 0);
            try testing.expectEqual(false, current.enabled);
            ctx.itemClick("Enabled/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.enabled, current.enabled);
            ctx.itemCheck("Enabled", 0);
            try testing.expectEqual(true, current.enabled);

            ctx.itemInputValueFloat("Foreground/Color/##X", 153);
            try testing.expectEqual(0.6, current.foreground.color.x());
            ctx.itemClick("Foreground/Color/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.foreground.color, current.foreground.color);

            ctx.itemInputValueFloat("Foreground/Thickness", 123);
            try testing.expectEqual(123, current.foreground.thickness);
            ctx.itemClick("Foreground/Thickness/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.foreground.thickness, current.foreground.thickness);

            ctx.itemInputValueFloat("Background/Color/##Y", 153);
            try testing.expectEqual(0.6, current.background.color.y());
            ctx.itemClick("Background/Color/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.background.color, current.background.color);

            ctx.itemInputValueFloat("Background/Thickness", 123);
            try testing.expectEqual(123, current.background.thickness);
            ctx.itemClick("Background/Thickness/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.background.thickness, current.background.thickness);

            ctx.itemInputValueFloat("Broken/Color/##Z", 153);
            try testing.expectEqual(0.6, current.broken.color.z());
            ctx.itemClick("Broken/Color/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.broken.color, current.broken.color);

            ctx.itemInputValueFloat("Broken/Thickness", 123);
            try testing.expectEqual(123, current.broken.thickness);
            ctx.itemClick("Broken/Thickness/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.broken.thickness, current.broken.thickness);

            ctx.itemInputValueFloat("Wall Gimmicks/Wall Break/Color/##W", 153);
            try testing.expectEqual(0.6, current.wall_gimmicks.getPtrConst(.wall_break).color.w());
            ctx.itemClick("Wall Gimmicks/Wall Break/Color/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(
                default.wall_gimmicks.getPtrConst(.wall_break).color,
                current.wall_gimmicks.getPtrConst(.wall_break).color,
            );

            ctx.itemInputValueFloat("Wall Gimmicks/Wall Break/Thickness", 123);
            try testing.expectEqual(123, current.wall_gimmicks.getPtr(.wall_break).thickness);
            ctx.itemClick("Wall Gimmicks/Wall Break/Thickness/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(
                default.wall_gimmicks.getPtrConst(.wall_break).thickness,
                current.wall_gimmicks.getPtrConst(.wall_break).thickness,
            );

            ctx.itemInputValueFloat("Wall Gimmicks/Balcony Break/Color/##X", 153);
            try testing.expectEqual(0.6, current.wall_gimmicks.getPtrConst(.balcony_break).color.x());
            ctx.itemClick("Wall Gimmicks/Balcony Break/Color/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(
                default.wall_gimmicks.getPtrConst(.balcony_break).color,
                current.wall_gimmicks.getPtrConst(.balcony_break).color,
            );

            ctx.itemInputValueFloat("Wall Gimmicks/Balcony Break/Thickness", 123);
            try testing.expectEqual(123, current.wall_gimmicks.getPtrConst(.balcony_break).thickness);
            ctx.itemClick("Wall Gimmicks/Balcony Break/Thickness/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(
                default.wall_gimmicks.getPtrConst(.balcony_break).thickness,
                current.wall_gimmicks.getPtrConst(.balcony_break).thickness,
            );

            ctx.itemInputValueFloat("Floor Gimmicks/Floor Break/Side View Color/##Y", 153);
            try testing.expectEqual(0.6, current.floor_gimmicks.getPtrConst(.floor_break).side_color.y());
            ctx.itemClick("Floor Gimmicks/Floor Break/Side View Color/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(
                default.floor_gimmicks.getPtrConst(.floor_break).side_color,
                current.floor_gimmicks.getPtrConst(.floor_break).side_color,
            );

            ctx.itemInputValueFloat("Floor Gimmicks/Floor Break/Side View Thickness", 123);
            try testing.expectEqual(123, current.floor_gimmicks.getPtrConst(.floor_break).side_thickness);
            ctx.itemClick("Floor Gimmicks/Floor Break/Side View Thickness/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(
                default.floor_gimmicks.getPtrConst(.floor_break).side_thickness,
                current.floor_gimmicks.getPtrConst(.floor_break).side_thickness,
            );

            ctx.itemInputValueFloat("Floor Gimmicks/Floor Break/Top View Color/##Z", 153);
            try testing.expectEqual(0.6, current.floor_gimmicks.getPtrConst(.floor_break).top_color.z());
            ctx.itemClick("Floor Gimmicks/Floor Break/Top View Color/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(
                default.floor_gimmicks.getPtrConst(.floor_break).top_color,
                current.floor_gimmicks.getPtrConst(.floor_break).top_color,
            );

            ctx.itemInputValueFloat("Floor Gimmicks/Floor Break/Top View Hard Color/##W", 153);
            try testing.expectEqual(0.6, current.floor_gimmicks.getPtrConst(.floor_break).top_hard_color.w());
            ctx.itemClick("Floor Gimmicks/Floor Break/Top View Hard Color/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(
                default.floor_gimmicks.getPtrConst(.floor_break).top_hard_color,
                current.floor_gimmicks.getPtrConst(.floor_break).top_hard_color,
            );

            ctx.itemInputValueFloat("Floor Gimmicks/Floor Blast/Side View Color/##X", 153);
            try testing.expectEqual(0.6, current.floor_gimmicks.getPtrConst(.floor_blast).side_color.x());
            ctx.itemClick("Floor Gimmicks/Floor Blast/Side View Color/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(
                default.floor_gimmicks.getPtrConst(.floor_blast).side_color,
                current.floor_gimmicks.getPtrConst(.floor_blast).side_color,
            );

            ctx.itemInputValueFloat("Floor Gimmicks/Floor Blast/Side View Thickness", 123);
            try testing.expectEqual(123, current.floor_gimmicks.getPtrConst(.floor_blast).side_thickness);
            ctx.itemClick("Floor Gimmicks/Floor Blast/Side View Thickness/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(
                default.floor_gimmicks.getPtrConst(.floor_blast).side_thickness,
                current.floor_gimmicks.getPtrConst(.floor_blast).side_thickness,
            );

            ctx.itemInputValueFloat("Floor Gimmicks/Floor Blast/Top View Color/##Y", 153);
            try testing.expectEqual(0.6, current.floor_gimmicks.getPtrConst(.floor_blast).top_color.y());
            ctx.itemClick("Floor Gimmicks/Floor Blast/Top View Color/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(
                default.floor_gimmicks.getPtrConst(.floor_blast).top_color,
                current.floor_gimmicks.getPtrConst(.floor_blast).top_color,
            );

            ctx.itemInputValueFloat("Floor Gimmicks/Floor Blast/Top View Hard Color/##Z", 153);
            try testing.expectEqual(0.6, current.floor_gimmicks.getPtrConst(.floor_blast).top_hard_color.z());
            ctx.itemClick("Floor Gimmicks/Floor Blast/Top View Hard Color/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(
                default.floor_gimmicks.getPtrConst(.floor_blast).top_hard_color,
                current.floor_gimmicks.getPtrConst(.floor_blast).top_hard_color,
            );
        }
    };
    Test.ui_settings = .init(testing.allocator);
    defer Test.ui_settings.deinit();
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "ingame camera settings should function correctly" {
    const Test = struct {
        const default_settings = model.Settings{};
        var settings = default_settings;
        var ui_settings: Settings = undefined;

        fn guiFunction(_: sdk.ui.TestContext) !void {
            imgui.igSetNextWindowSize(.{ .x = 720, .y = 480 }, imgui.ImGuiCond_Always);
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            ui_settings.draw(testing.io, &settings);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            const current = &settings.ingame_camera;
            const default = &default_settings.ingame_camera;

            ctx.setRef("Window");
            ctx.itemClick("**/Ingame Camera", imgui.ImGuiMouseButton_Left, 0);
            ctx.setRef(ctx.windowInfo("layout/content", 0).Window);

            ctx.itemUncheck("Enabled", 0);
            try testing.expectEqual(false, current.enabled);
            ctx.itemClick("Enabled/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.enabled, current.enabled);
            ctx.itemCheck("Enabled", 0);
            try testing.expectEqual(true, current.enabled);

            ctx.itemInputValueFloat("Color/##X", 153);
            try testing.expectEqual(0.6, current.color.x());
            ctx.itemClick("Color/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.color, current.color);

            ctx.itemInputValueFloat("Length", 123);
            try testing.expectEqual(123, current.length);
            ctx.itemClick("Length/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.length, current.length);

            ctx.itemInputValueFloat("Thickness", 123);
            try testing.expectEqual(123, current.thickness);
            ctx.itemClick("Thickness/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.thickness, current.thickness);
        }
    };
    Test.ui_settings = .init(testing.allocator);
    defer Test.ui_settings.deinit();
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "free look camera settings should function correctly" {
    const Test = struct {
        const default_settings = model.Settings{};
        var settings = default_settings;
        var ui_settings: Settings = undefined;

        fn guiFunction(_: sdk.ui.TestContext) !void {
            imgui.igSetNextWindowSize(.{ .x = 720, .y = 480 }, imgui.ImGuiCond_Always);
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            ui_settings.draw(testing.io, &settings);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            const current = &settings.free_look_camera;
            const default = &default_settings.free_look_camera;

            ctx.setRef("Window");
            ctx.itemClick("**/Free Look Camera", imgui.ImGuiMouseButton_Left, 0);
            ctx.setRef(ctx.windowInfo("layout/content", 0).Window);

            ctx.itemInputValueFloat("Speed", 123);
            try testing.expectEqual(123, current.speed);
            ctx.itemClick("Speed/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.speed, current.speed);

            ctx.itemInputValueFloat("Speed Multiplier", 12);
            try testing.expectEqual(12, current.speed_multiplier);
            ctx.itemClick("Speed Multiplier/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.speed_multiplier, current.speed_multiplier);

            ctx.itemInputValueFloat("Acceleration Time", 1.5);
            try testing.expectEqual(1.5, current.acceleration_time);
            ctx.itemClick("Acceleration Time/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.acceleration_time, current.acceleration_time);

            ctx.itemInputValueFloat("Deceleration Time", 1.5);
            try testing.expectEqual(1.5, current.deceleration_time);
            ctx.itemClick("Deceleration Time/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.deceleration_time, current.deceleration_time);

            ctx.itemInputValueFloat("Look Sensitivity", 0.2);
            try testing.expectApproxEqAbs(0.0034907, current.look_sensitivity, 0.0000001);
            ctx.itemClick("Look Sensitivity/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.look_sensitivity, current.look_sensitivity);

            ctx.itemInputValueFloat("Vertical FOV", 90);
            try testing.expectApproxEqAbs(0.5 * std.math.pi, current.vertical_fov, 0.0001);
            ctx.itemClick("Vertical FOV/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.vertical_fov, current.vertical_fov);
        }
    };
    Test.ui_settings = .init(testing.allocator);
    defer Test.ui_settings.deinit();
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "measure tool settings should function correctly" {
    const Test = struct {
        const default_settings = model.Settings{};
        var settings = default_settings;
        var ui_settings: Settings = undefined;

        fn guiFunction(_: sdk.ui.TestContext) !void {
            imgui.igSetNextWindowSize(.{ .x = 720, .y = 480 }, imgui.ImGuiCond_Always);
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            ui_settings.draw(testing.io, &settings);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            const current = &settings.measure_tool;
            const default = &default_settings.measure_tool;

            ctx.setRef("Window");
            ctx.itemClick("**/Measure Tool", imgui.ImGuiMouseButton_Left, 0);
            ctx.setRef(ctx.windowInfo("layout/content", 0).Window);

            ctx.itemInputValueFloat("Line/Color/##X", 153);
            try testing.expectEqual(0.6, current.line.color.x());
            ctx.itemClick("Line/Color/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.line.color, current.line.color);

            ctx.itemInputValueFloat("Line/Thickness", 123);
            try testing.expectEqual(123, current.line.thickness);
            ctx.itemClick("Line/Thickness/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.line.thickness, current.line.thickness);

            ctx.itemInputValueFloat("Normal Point/Color/##Y", 153);
            try testing.expectEqual(0.6, current.normal_point.color.y());
            ctx.itemClick("Normal Point/Color/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.normal_point.color, current.normal_point.color);

            ctx.itemInputValueFloat("Normal Point/Thickness", 123);
            try testing.expectEqual(123, current.normal_point.thickness);
            ctx.itemClick("Normal Point/Thickness/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.normal_point.thickness, current.normal_point.thickness);

            ctx.itemInputValueFloat("Hovered Point/Color/##Z", 153);
            try testing.expectEqual(0.6, current.hovered_point.color.z());
            ctx.itemClick("Hovered Point/Color/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.hovered_point.color, current.hovered_point.color);

            ctx.itemInputValueFloat("Hovered Point/Thickness", 123);
            try testing.expectEqual(123, current.hovered_point.thickness);
            ctx.itemClick("Hovered Point/Thickness/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.hovered_point.thickness, current.hovered_point.thickness);

            ctx.itemInputValueFloat("Text Color/##W", 153);
            try testing.expectEqual(0.6, current.text_color.w());
            ctx.itemClick("Text Color/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.text_color, current.text_color);

            ctx.itemInputValueFloat("Hover Distance", 123);
            try testing.expectEqual(123, current.hover_distance);
            ctx.itemClick("Hover Distance/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.hover_distance, current.hover_distance);
        }
    };
    Test.ui_settings = .init(testing.allocator);
    defer Test.ui_settings.deinit();
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "match bar settings should function correctly" {
    const Test = struct {
        const default_settings = model.Settings{};
        var settings = default_settings;
        var ui_settings: Settings = undefined;

        fn guiFunction(_: sdk.ui.TestContext) !void {
            imgui.igSetNextWindowSize(.{ .x = 720, .y = 480 }, imgui.ImGuiCond_Always);
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            ui_settings.draw(testing.io, &settings);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            const current = &settings.match_bar;
            const default = &default_settings.match_bar;

            ctx.setRef("Window");
            ctx.itemClick("**/Match Bar", imgui.ImGuiMouseButton_Left, 0);
            ctx.setRef(ctx.windowInfo("layout/content", 0).Window);

            ctx.itemUncheck("Show In Main Window", 0);
            try testing.expectEqual(false, current.show_in_main_window);
            ctx.itemClick("Show In Main Window/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.show_in_main_window, current.show_in_main_window);
            ctx.itemCheck("Show In Main Window", 0);
            try testing.expectEqual(true, current.show_in_main_window);

            ctx.itemInputValueFloat("Health Bar/Text Color/##X", 153);
            try testing.expectEqual(0.6, current.health_bar.text_color.x());
            ctx.itemClick("Health Bar/Text Color/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.health_bar.text_color, current.health_bar.text_color);

            ctx.itemInputValueFloat("Health Bar/Background Color/##Y", 153);
            try testing.expectEqual(0.6, current.health_bar.background_color.y());
            ctx.itemClick("Health Bar/Background Color/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.health_bar.background_color, current.health_bar.background_color);

            ctx.itemInputValueFloat("Health Bar/Health Color/##Z", 153);
            try testing.expectEqual(0.6, current.health_bar.health_color.z());
            ctx.itemClick("Health Bar/Health Color/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.health_bar.health_color, current.health_bar.health_color);

            ctx.itemInputValueFloat("Health Bar/Recoverable Health Color/##W", 153);
            try testing.expectEqual(0.6, current.health_bar.recoverable_health_color.w());
            ctx.itemClick("Health Bar/Recoverable Health Color/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(
                default.health_bar.recoverable_health_color,
                current.health_bar.recoverable_health_color,
            );

            ctx.itemInputValueFloat("Health Bar/Damage Color/##X", 153);
            try testing.expectEqual(0.6, current.health_bar.damage_color.x());
            ctx.itemClick("Health Bar/Damage Color/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.health_bar.damage_color, current.health_bar.damage_color);

            ctx.itemInputValueFloat("Health Bar/Damage Animation Duration", 123);
            try testing.expectEqual(123, current.health_bar.damage_animation_duration);
            ctx.itemClick("Health Bar/Damage Animation Duration/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(
                default.health_bar.damage_animation_duration,
                current.health_bar.damage_animation_duration,
            );

            ctx.itemInputValueFloat("Health Bar/Rage Color/##Y", 153);
            try testing.expectEqual(0.6, current.health_bar.rage_color.y());
            ctx.itemClick("Health Bar/Rage Color/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.health_bar.rage_color, current.health_bar.rage_color);

            ctx.itemInputValueFloat("Health Bar/Rage Thickness", 123);
            try testing.expectEqual(123, current.health_bar.rage_thickness);
            ctx.itemClick("Health Bar/Rage Thickness/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.health_bar.rage_thickness, current.health_bar.rage_thickness);

            ctx.itemInputValueFloat("Heat Bar/Text Color/##Z", 153);
            try testing.expectEqual(0.6, current.heat_bar.text_color.z());
            ctx.itemClick("Heat Bar/Text Color/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.heat_bar.text_color, current.heat_bar.text_color);

            ctx.itemInputValueFloat("Heat Bar/Background Color/##W", 153);
            try testing.expectEqual(0.6, current.heat_bar.background_color.w());
            ctx.itemClick("Heat Bar/Background Color/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.heat_bar.background_color, current.heat_bar.background_color);

            ctx.itemInputValueFloat("Heat Bar/Fill Color/##X", 153);
            try testing.expectEqual(0.6, current.heat_bar.fill_color.x());
            ctx.itemClick("Heat Bar/Fill Color/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.heat_bar.fill_color, current.heat_bar.fill_color);

            ctx.itemInputValueFloat("Heat Bar/Activated Color/##Y", 153);
            try testing.expectEqual(0.6, current.heat_bar.activated_color.y());
            ctx.itemClick("Heat Bar/Activated Color/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.heat_bar.activated_color, current.heat_bar.activated_color);

            ctx.itemInputValueFloat("Heat Bar/Activated Thickness", 123);
            try testing.expectEqual(123, current.heat_bar.activated_thickness);
            ctx.itemClick("Heat Bar/Activated Thickness/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.heat_bar.activated_thickness, current.heat_bar.activated_thickness);

            ctx.itemInputValueFloat("Round Count/Empty Circle Color/##Z", 153);
            try testing.expectEqual(0.6, current.round_count.empty_circle_color.z());
            ctx.itemClick("Round Count/Empty Circle Color/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.round_count.empty_circle_color, current.round_count.empty_circle_color);

            ctx.itemInputValueFloat("Round Count/Filled Circle Color/##W", 153);
            try testing.expectEqual(0.6, current.round_count.filled_circle_color.w());
            ctx.itemClick("Round Count/Filled Circle Color/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.round_count.filled_circle_color, current.round_count.filled_circle_color);

            ctx.itemInputValueFloat("Round Count/Animation Duration", 123);
            try testing.expectEqual(123, current.round_count.animation_duration);
            ctx.itemClick("Round Count/Animation Duration/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.round_count.animation_duration, current.round_count.animation_duration);
        }
    };
    Test.ui_settings = .init(testing.allocator);
    defer Test.ui_settings.deinit();
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "details table settings should function correctly" {
    const Test = struct {
        const default_settings = model.Settings{};
        var settings = default_settings;
        var ui_settings: Settings = undefined;

        fn guiFunction(_: sdk.ui.TestContext) !void {
            imgui.igSetNextWindowSize(.{ .x = 720, .y = 480 }, imgui.ImGuiCond_Always);
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            ui_settings.draw(testing.io, &settings);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            const current = &settings.details;
            const default = &default_settings.details;

            ctx.setRef("Window");
            ctx.itemClick("**/Details Table", imgui.ImGuiMouseButton_Left, 0);
            ctx.setRef(ctx.windowInfo("layout/content", 0).Window);

            ctx.itemClick("Column 1", imgui.ImGuiMouseButton_Left, 0);
            ctx.itemClick("//$FOCUSED/Left Player", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(.left_player, current.column_1);
            ctx.itemClick("Column 1/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.column_1, current.column_1);

            ctx.itemClick("Column 2", imgui.ImGuiMouseButton_Left, 0);
            ctx.itemClick("//$FOCUSED/Right Player", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(.right_player, current.column_2);
            ctx.itemClick("Column 2/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.column_2, current.column_2);

            ctx.itemInputValueFloat("Fade Out Duration", 123);
            try testing.expectEqual(123, current.fade_out_duration);
            ctx.itemClick("Fade Out Duration/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.fade_out_duration, current.fade_out_duration);

            ctx.itemInputValueFloat("Fade Out Alpha", 123);
            try testing.expectEqual(123, current.fade_out_alpha);
            ctx.itemClick("Fade Out Alpha/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.fade_out_alpha, current.fade_out_alpha);

            ctx.itemUncheck("Enabled Rows/Animation Frame", 0);
            try testing.expectEqual(false, current.rows_enabled.animation_frame);
            ctx.itemClick("Enabled Rows/Animation Frame/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.rows_enabled.animation_frame, current.rows_enabled.animation_frame);
            ctx.itemCheck("Enabled Rows/Animation Frame", 0);
            try testing.expectEqual(true, current.rows_enabled.animation_frame);

            ctx.itemClick("Enabled Rows/Disable All", imgui.ImGuiMouseButton_Left, 0);
            inline for (@typeInfo(model.DetailsSettings.RowsEnabled).@"struct".field_names) |field_name| {
                try testing.expectEqual(false, @field(current.rows_enabled, field_name));
            }
            ctx.itemClick("Enabled Rows/Enable All", imgui.ImGuiMouseButton_Left, 0);
            inline for (@typeInfo(model.DetailsSettings.RowsEnabled).@"struct".field_names) |field_name| {
                try testing.expectEqual(true, @field(current.rows_enabled, field_name));
            }
            ctx.itemClick("Enabled Rows/Reset All To Default Value", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.rows_enabled, current.rows_enabled);
        }
    };
    Test.ui_settings = .init(testing.allocator);
    defer Test.ui_settings.deinit();
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "MCP server settings should function correctly" {
    const Test = struct {
        const default_settings = model.Settings{};
        var settings = default_settings;
        var ui_settings: Settings = undefined;

        fn guiFunction(_: sdk.ui.TestContext) !void {
            imgui.igSetNextWindowSize(.{ .x = 720, .y = 480 }, imgui.ImGuiCond_Always);
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            ui_settings.draw(testing.io, &settings);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            const current = &settings.mcp_server;
            const default = &default_settings.mcp_server;

            ctx.setRef("Window");
            ctx.itemClick("**/MCP Server", imgui.ImGuiMouseButton_Left, 0);
            ctx.setRef(ctx.windowInfo("layout/content", 0).Window);

            ctx.itemCheck("T7/Enabled", 0);
            try testing.expectEqual(true, current.get(.t7).enabled);
            try testing.expectEqual(false, current.get(.t8).enabled);
            ctx.itemClick("T7/Enabled/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.get(.t7).enabled, current.get(.t7).enabled);

            ctx.itemClick("T8/Address", imgui.ImGuiMouseButton_Left, 0);
            ctx.keyCharsReplace("0.0.0.0");
            try testing.expectEqualStrings("127.0.0.1", current.get(.t8).address.asSlice());
            ctx.keyPress(imgui.ImGuiKey_Enter, 1);
            try testing.expectEqualStrings("0.0.0.0", current.get(.t8).address.asSlice());
            try testing.expectEqualStrings("127.0.0.1", current.get(.t7).address.asSlice());
            ctx.itemClick("T8/Address/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.get(.t8).address, current.get(.t8).address);

            ctx.itemInputValueInt("T7/Port", 1234);
            try testing.expectEqual(1234, current.get(.t7).port);
            ctx.itemClick("T7/Port/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.get(.t7).port, current.get(.t7).port);

            ctx.itemClick("T7/Allowed Origins", imgui.ImGuiMouseButton_Left, 0);
            ctx.keyCharsReplace(" https://a.com \n\nhttps://b.com:8080\n");
            try testing.expectEqual(0, current.get(.t7).allowed_origins.len);
            ctx.itemClick("T7/Port", imgui.ImGuiMouseButton_Left, 0);
            const origins = current.get(.t7).allowed_origins.asSlice();
            try testing.expectEqual(2, origins.len);
            try testing.expectEqualStrings("https://a.com", origins[0].asSlice());
            try testing.expectEqualStrings("https://b.com:8080", origins[1].asSlice());
            ctx.itemClick("T7/Allowed Origins/###default", imgui.ImGuiMouseButton_Left, 0);
            try testing.expectEqual(default.get(.t7).allowed_origins, current.get(.t7).allowed_origins);
        }
    };
    Test.ui_settings = .init(testing.allocator);
    defer Test.ui_settings.deinit();
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}
