const std = @import("std");
const builtin = @import("builtin");
const build_info = @import("build_info");
const sdk = @import("../../sdk/root.zig");
const game = @import("root.zig");

pub fn Memory(comptime game_id: build_info.Game) type {
    return struct {
        game_version: Pointer(game.Version(game_id)),
        player_1: Proxy(game.Player(game_id)),
        player_2: Proxy(game.Player(game_id)),
        main_player_info: Proxy(game.PlayerInfo(game_id)),
        secondary_player_info: Proxy(game.PlayerInfo(game_id)),
        match: Pointer(game.Match(game_id)),
        ruleset: Pointer(game.Ruleset(game_id)),
        cancel_requirements: Pointer(game.CancelRequirements),
        replay_mode: Proxy(game.ReplayMode),
        camera_manager: Proxy(game.CameraManager(game_id)),
        depth_buffer: Proxy(game.DepthBuffer(game_id)),
        original_view_info: Pointer(game.ViewInfo(game_id)),
        overridden_view_info: Pointer(game.ViewInfo(game_id)),
        battle_generation: Pointer(u64),
        allow_all_characters: Pointer(bool),
        player_selections: Proxy(game.PlayerSelections(game_id)),
        game_type: Proxy(game.GameType(game_id)),
        snapshot_ring_size: ?usize,
        snapshot_size: ?usize,
        specific: Specific,
        walls: Array(max_walls, Pointer(game.Wall(game_id)), .fromPointer(null), false) = .empty,
        floors: Array(max_floors, Pointer(game.Floor(game_id)), .fromPointer(null), false) = .empty,
        player_starts: Array(max_player_starts, Pointer(game.PlayerStart(game_id)), .fromPointer(null), false) = .empty,
        functions: Functions,
        unreal_classes: UnrealClasses = .{},
        catalog: game.Catalog = .{},

        const Self = @This();
        const Proxy = sdk.memory.Proxy;
        const Pointer = sdk.memory.Pointer;
        const Array = sdk.misc.BoundedArray;
        pub const Specific = switch (game_id) {
            .t7 => struct {
                wall_collider_radii: Pointer(game.WallColliderRadii),
                character_list: Proxy(game.BinaryList),
                stage_list: Proxy(game.BinaryList),
                text_manager: Pointer(?*const game.TextManager),
                game_sequence: Proxy(game.GameSequence),
                game_mode: Proxy(game.GameMode),
                practice_manager: Proxy(game.PracticeManager),
                battle_manager: Proxy(game.BattleManager),
                controller_disconnect_handler: Proxy(game.ControllerDisconnectHandler),
                input_manager: Proxy(game.InputManager),
                character_grid: Proxy(game.CharacterGrid),
                main_menu_deleter: ?usize,
                side_select_deleter: ?usize,
                character_select_vtable: ?usize,
            },
            .t8 => struct {
                cinematic_controller: Proxy(game.CinematicController),
                tick_owner: Proxy(game.TickOwner),
                data_table_registry: Pointer(?*const game.DataTableRegistry),
                text_tables: Proxy(?*const game.TextTables),
                practice_task: Proxy(game.PracticeTask),
                pause_menu_pages: Proxy(game.PauseMenuPages),
                mode_manager: Proxy(game.ModeManager),
                session_manager: Proxy(game.SessionManager),
                main_menu_controller: Proxy(game.MainMenuController),
                preferred_selection: Proxy(game.PreferredSelection),
                quick_select_vtable: ?usize,
            },
        };
        pub const Functions = switch (game_id) {
            .t7 => struct {
                engineTick: ?*const game.EngineTickFunction = null,
                gameplayTick: ?*const game.GameplayTickFunction(.t7) = null,
                processInput: ?*const game.ProcessInputFunction(.t7) = null,
                processCancelRequirement: ?*const game.ProcessCancelRequirementFunction = null,
                unrealFree: ?*const game.UnrealFreeFunction = null,
                findUnrealClass: ?*const game.FindUnrealClassFunction = null,
                findUnrealObjectsOfClass: ?*const game.FindUnrealObjectsOfClassFunction = null,
                getViewPoint: ?*const game.GetViewPointFunction(.t7) = null,
                tearDownBattle: ?*const game.TearDownBattleFunction(.t7) = null,
                constructSnapshotRing: ?*const game.ConstructSnapshotRingFunction = null,
                constructSnapshot: ?*const game.ConstructSnapshotFunction = null,
                allocateSnapshotBuffers: ?*const game.AllocateSnapshotBuffersFunction = null,
                saveSnapshot: ?*const game.SaveSnapshotFunction(.t7) = null,
                loadSnapshot: ?*const game.LoadSnapshotFunction = null,
                destructSnapshot: ?*const game.DestructSnapshotFunction = null,
                getCharacterVisualA: ?*const game.GetCharacterVisualFunction = null,
                getCharacterVisualB: ?*const game.GetCharacterVisualFunction = null,
                updateCharacterVisual: ?*const game.UpdateCharacterVisualFunction = null,
                getText: ?*const game.GetTextFunction = null,
                isCharacterAllowed: ?*const game.IsCharacterAllowedFunction = null,
            },
            .t8 => struct {
                engineTick: ?*const game.EngineTickFunction = null,
                gameplayTick: ?*const game.GameplayTickFunction(.t8) = null,
                processInput: ?*const game.ProcessInputFunction(.t8) = null,
                processCancelRequirement: ?*const game.ProcessCancelRequirementFunction = null,
                unrealFree: ?*const game.UnrealFreeFunction = null,
                findUnrealClass: ?*const game.FindUnrealClassFunction = null,
                findUnrealObjectsOfClass: ?*const game.FindUnrealObjectsOfClassFunction = null,
                setRenderTargets: ?*const game.SetRenderTargetsFunction = null,
                getGlobalsMap: ?*const game.GetGlobalsMapFunction = null,
                findGlobalAddress: ?*const game.FindGlobalAddressFunction = null,
                getWallColliderRadius: ?*const game.GetWallColliderRadiusFunction = null,
                isReplay: ?*const game.IsReplayFunction = null,
                getViewPoint: ?*const game.GetViewPointFunction(.t8) = null,
                tearDownBattle: ?*const game.TearDownBattleFunction(.t8) = null,
                constructSnapshotRing: ?*const game.ConstructSnapshotRingFunction = null,
                constructSnapshot: ?*const game.ConstructSnapshotFunction = null,
                allocateSnapshotBuffers: ?*const game.AllocateSnapshotBuffersFunction = null,
                saveSnapshot: ?*const game.SaveSnapshotFunction(.t8) = null,
                loadSnapshot: ?*const game.LoadSnapshotFunction = null,
                destructSnapshot: ?*const game.DestructSnapshotFunction = null,
                findDataTable: ?*const game.FindDataTableFunction = null,
                findText: ?*const game.FindTextFunction = null,
                isCharacterAllowed: ?*const game.IsCharacterAllowedFunction = null,
            },
        };
        pub const UnrealClasses = struct {
            wall: ?*const game.UnrealClass = null,
            photo_mode_wall: ?*const game.UnrealClass = null,
            floor: ?*const game.UnrealClass = null,
            player_start: ?*const game.UnrealClass = null,
        };

        const pattern_cache_file_name = "pattern_cache_" ++ @tagName(game_id) ++ ".json";
        pub const max_walls = 256;
        pub const max_floors = 16;
        pub const max_player_starts = 32;

        pub fn init(
            allocator: std.mem.Allocator,
            io: std.Io,
            comptime game_hooks: type,
        ) Self {
            var cache = initPatternCache(allocator, io, pattern_cache_file_name) catch |err| block: {
                sdk.misc.error_context.append("Failed to initialize pattern cache.", .{});
                sdk.misc.error_context.logError(err);
                break :block null;
            };
            defer if (cache) |*pattern_cache| {
                deinitPatternCache(pattern_cache, io, pattern_cache_file_name);
            };
            return switch (game_id) {
                .t7 => t7Init(&cache, game_hooks),
                .t8 => t8Init(&cache, game_hooks),
            };
        }

        fn t7Init(cache: *?sdk.memory.PatternCache, comptime game_hooks: type) Self {
            return .{
                .game_version = .fromPointer("5.10" ++ .{0}),
                .player_1 = proxy("player_1", game.Player(.t7), .{
                    relativeOffset(i32, add(0x3, pattern(cache, "48 8B 35 ?? ?? ?? ?? 8B D9 48 8B"))),
                    0x0,
                }),
                .player_2 = proxy("player_2", game.Player(.t7), .{
                    relativeOffset(i32, add(0xC, pattern(cache, "48 8B 35 ?? ?? ?? ?? 8B D9 48 8B"))),
                    0x0,
                }),
                .main_player_info = proxy("main_player_info", game.PlayerInfo(.t7), .{
                    relativeOffset(i32, add(0x9, pattern(
                        cache,
                        "40 53 48 83 EC 20 48 8B 1D ?? ?? ?? ?? 48 85 DB 74 ?? 48 83 3D ?? ?? ?? ?? 00",
                    ))),
                    0x0,
                    0x0,
                    0x0,
                }),
                .secondary_player_info = proxy("secondary_player_info", game.PlayerInfo(.t7), .{
                    relativeOffset(i32, add(0x9, pattern(
                        cache,
                        "40 53 48 83 EC 20 48 8B 1D ?? ?? ?? ?? 48 85 DB 74 ?? 48 83 3D ?? ?? ?? ?? 00",
                    ))),
                    0x0,
                    0x8,
                    0x0,
                }),
                .match = pointer(
                    "match",
                    game.Match(.t7),
                    relativeOffset(i32, add(0x3, pattern(
                        cache,
                        "48 89 1D ?? ?? ?? ?? 48 89 5C 24 20 E8 ?? ?? ?? ?? 48 8B 74 24 48",
                    ))),
                ),
                .ruleset = pointer(
                    "ruleset",
                    game.Ruleset(.t7),
                    relativeOffset(i32, add(0x2, pattern(cache, "8B 05 ?? ?? ?? ?? 83 C0 9C"))),
                ),
                .cancel_requirements = pointer(
                    "cancel_requirements",
                    game.CancelRequirements,
                    @intFromPtr(&game_hooks.cancel_requirements),
                ),
                .replay_mode = proxy("replay_mode", game.ReplayMode, .{
                    add(0x1, relativeOffset(i32, add(0x3, pattern(
                        cache,
                        "48 83 3D ?? ?? ?? ?? 00 75 ?? B9 40 00 00 00",
                    )))),
                    0x38,
                    0x58,
                }),
                .camera_manager = proxy("camera_manager", game.CameraManager(.t7), .{
                    add(0x238, relativeOffset(i32, add(0x7, pattern(cache, "46 FF FF FF 48 8D 0D")))),
                    0x0,
                }),
                .depth_buffer = proxy("depth_buffer", game.DepthBuffer(.t7), .{
                    relativeOffset(i32, add(0x3, pattern(
                        cache,
                        "4C 8B 05 ?? ?? ?? ?? 48 8D 59 08",
                    ))),
                    0x8,
                    0x98,
                    0x0,
                }),
                .original_view_info = pointer(
                    "original_view_info",
                    game.ViewInfo(game_id),
                    @intFromPtr(&game_hooks.last_original_view_info),
                ),
                .overridden_view_info = pointer(
                    "overridden_view_info",
                    game.ViewInfo(game_id),
                    @intFromPtr(&game_hooks.last_overridden_view_info),
                ),
                .battle_generation = pointer(
                    "battle_generation",
                    u64,
                    @intFromPtr(&game_hooks.battle_generation),
                ),
                .allow_all_characters = pointer(
                    "allow_all_characters",
                    bool,
                    @intFromPtr(&game_hooks.allow_all_characters),
                ),
                .game_type = proxy("game_type", game.GameType(.t7), .{
                    relativeOffset(i32, add(0x1, pattern(cache, "05 ?? ?? ?? ?? 80 78 41"))),
                    0x3C,
                }),
                .player_selections = proxy("player_selections", game.PlayerSelections(game_id), .{
                    relativeOffset(i32, add(0x9, pattern(
                        cache,
                        "40 53 48 83 EC 20 48 8B 1D ?? ?? ?? ?? 48 85 DB 74 ?? 48 83 3D ?? ?? ?? ?? 00",
                    ))),
                    0x0,
                }),
                .snapshot_ring_size = integer("snapshot_ring_size", deref(u32, add(0xC, pattern(
                    cache,
                    "28 48 83 3D ?? ?? ?? ?? 00 75 ?? B9 ?? ?? ?? ?? E8 ?? ?? ?? ?? 48 85 C0 74 ?? 48 8B C8 E8",
                )))),
                .snapshot_size = integer("snapshot_size", deref(u32, add(0x3, pattern(
                    cache,
                    "48 69 FB ?? ?? ?? ?? 48 03 FA 48 85 DB 74 ?? 90 48 81 EF ?? ?? ?? ?? 48 8B CF E8",
                )))),
                .specific = .{
                    .wall_collider_radii = pointer(
                        "wall_collider_radii",
                        game.WallColliderRadii,
                        relativeOffset(i32, add(0x3, pattern(cache, "4C 8D 35 ?? ?? ?? ?? 44 89 A9"))),
                    ),
                    .character_list = proxy("character_list", game.BinaryList, .{
                        relativeOffset(i32, add(-0x19, pattern(cache, "40 41 8B EC"))),
                        0x28,
                        0x0,
                        0x0,
                        0x48,
                        0x0,
                    }),
                    .stage_list = proxy("stage_list", game.BinaryList, .{
                        relativeOffset(i32, add(-0x2B, pattern(cache, "B6 F6 B8 FF"))),
                        0x28,
                        0x0,
                        0x0,
                        0x48,
                        0x0,
                    }),
                    .text_manager = pointer(
                        "text_manager",
                        ?*const game.TextManager,
                        relativeOffset(i32, add(0x3, pattern(cache, "48 8B 0D ?? ?? ?? ?? 49 8B D0 E8"))),
                    ),
                    .game_sequence = proxy("game_sequence", game.GameSequence, .{
                        relativeOffset(i32, add(0x10, pattern(cache, "07 33 D2 E8 ?? ?? ?? ?? BA 01"))),
                        0x0,
                    }),
                    .game_mode = proxy("game_mode", game.GameMode, .{
                        add(0x1, relativeOffset(i32, add(-0x5, pattern(cache, "74 2F 8B 05")))),
                        0x0,
                    }),
                    .practice_manager = proxy("practice_manager", game.PracticeManager, .{
                        relativeOffset(i32, add(-0x8, pattern(cache, "07 C6 80 A9"))),
                        0x0,
                    }),
                    .battle_manager = proxy("battle_manager", game.BattleManager, .{
                        relativeOffset(i32, add(-0x8, pattern(cache, "85 60 7A"))),
                        0x0,
                    }),
                    .controller_disconnect_handler = proxy(
                        "controller_disconnect_handler",
                        game.ControllerDisconnectHandler,
                        .{
                            relativeOffset(i32, add(0x7, pattern(cache, "40 15 88 01"))),
                            0x0,
                        },
                    ),
                    .input_manager = proxy("input_manager", game.InputManager, .{
                        relativeOffset(i32, add(-0x7, pattern(cache, "75 30 B9 60"))),
                        0x0,
                    }),
                    .character_grid = proxy("character_grid", game.CharacterGrid, .{
                        relativeOffset(i32, add(0x8, pattern(cache, "AE B0 01 00 00 48 8B"))),
                        0x0,
                    }),
                    .main_menu_deleter = integer(
                        "main_menu_deleter",
                        relativeOffset(i32, add(0xE, pattern(cache, "8C 01 0F 00"))),
                    ),
                    .side_select_deleter = integer(
                        "side_select_deleter",
                        relativeOffset(i32, add(0xE, pattern(cache, "7C 88 11"))),
                    ),
                    .character_select_vtable = integer(
                        "character_select_vtable",
                        relativeOffset(i32, add(0x7, pattern(cache, "92 34 03 00"))),
                    ),
                },
                .functions = .{
                    .engineTick = functionPointer(
                        "engineTick",
                        game.EngineTickFunction,
                        relativeOffset(i32, add(-0x5, pattern(cache, "3D ?? ?? ?? ?? 00 74 EB"))),
                    ),
                    .gameplayTick = functionPointer(
                        "gameplayTick",
                        game.GameplayTickFunction(.t7),
                        pattern(cache, "48 83 EC 58 84 C9"),
                    ),
                    .processInput = functionPointer(
                        "processInput",
                        game.ProcessInputFunction(.t7),
                        pattern(
                            cache,
                            "48 89 5C 24 08 44 89 44 24 18 89 54 24 10 55 56 57 41 54 41 55 41 56 41 57 48 83 EC 20",
                        ),
                    ),
                    .processCancelRequirement = functionPointer(
                        "processCancelRequirement",
                        game.ProcessCancelRequirementFunction,
                        pattern(cache, "40 53 56 57 41 56 48 81 EC B8 00 00 00"),
                    ),
                    .unrealFree = functionPointer(
                        "unrealFree",
                        game.UnrealFreeFunction,
                        pattern(cache, "48 85 C9 74 ?? 53 48 83 EC 20 48 8B D9 48 8B 0D"),
                    ),
                    .findUnrealClass = functionPointer(
                        "findUnrealClass",
                        game.FindUnrealClassFunction,
                        relativeOffset(i32, add(0x8, pattern(cache, "45 33 C0 48 83 C9 FF E8"))),
                    ),
                    .findUnrealObjectsOfClass = functionPointer(
                        "findUnrealObjectsOfClass",
                        game.FindUnrealObjectsOfClassFunction,
                        pattern(
                            cache,
                            "48 89 5C 24 18 48 89 74 24 20 55 57 41 54 41 56 41 57 48 8D 6C 24 D1 48 81 EC A0 00 00 00",
                        ),
                    ),
                    .getViewPoint = functionPointer(
                        "getViewPoint",
                        game.GetViewPointFunction(.t7),
                        pattern(cache, "48 89 5C 24 08 48 89 6C 24 20 56 57 41 56 48 83 EC 30 45 8B F0"),
                    ),
                    .tearDownBattle = functionPointer(
                        "tearDownBattle",
                        game.TearDownBattleFunction(.t7),
                        add(-0x11, pattern(cache, "C6 05 ?? ?? ?? ?? 01 8B DE 66")),
                    ),
                    .constructSnapshotRing = functionPointer(
                        "constructSnapshotRing",
                        game.ConstructSnapshotRingFunction,
                        relativeOffset(i32, add(0x1E, pattern(
                            cache,
                            "28 48 83 3D ?? ?? ?? ?? 00 75 ?? B9 ?? ?? ?? ?? E8 ?? ?? ?? ?? 48 85 C0 74 ?? 48 8B C8 E8",
                        ))),
                    ),
                    .constructSnapshot = functionPointer(
                        "constructSnapshot",
                        game.ConstructSnapshotFunction,
                        add(-0x11, pattern(cache, "D9 BF 04 00 00 00 48")),
                    ),
                    .allocateSnapshotBuffers = functionPointer(
                        "allocateSnapshotBuffers",
                        game.AllocateSnapshotBuffersFunction,
                        add(-0x19, pattern(cache, "DB 48 8D B2")),
                    ),
                    .saveSnapshot = functionPointer(
                        "saveSnapshot",
                        game.SaveSnapshotFunction(.t7),
                        add(-0x1C, pattern(cache, "EC 20 4C 8B EA E8")),
                    ),
                    .loadSnapshot = functionPointer(
                        "loadSnapshot",
                        game.LoadSnapshotFunction,
                        add(-0x28, pattern(cache, "8D 85 10 E1")),
                    ),
                    .destructSnapshot = functionPointer(
                        "destructSnapshot",
                        game.DestructSnapshotFunction,
                        relativeOffset(i32, add(0x1B, pattern(
                            cache,
                            "48 69 FB ?? ?? ?? ?? 48 03 FA 48 85 DB 74 ?? 90 48 81 EF ?? ?? ?? ?? 48 8B CF E8",
                        ))),
                    ),
                    .getCharacterVisualA = functionPointer(
                        "getCharacterVisualA",
                        game.GetCharacterVisualFunction,
                        relativeOffset(i32, add(-0x20, pattern(cache, "7C ?? 40 38 3D"))),
                    ),
                    .getCharacterVisualB = functionPointer(
                        "getCharacterVisualB",
                        game.GetCharacterVisualFunction,
                        relativeOffset(i32, add(-0x11, pattern(cache, "7C ?? 40 38 3D"))),
                    ),
                    .updateCharacterVisual = functionPointer(
                        "updateCharacterVisual",
                        game.UpdateCharacterVisualFunction,
                        relativeOffset(i32, add(-0x18, pattern(cache, "7C ?? 40 38 3D"))),
                    ),
                    .getText = functionPointer(
                        "getText",
                        game.GetTextFunction,
                        relativeOffset(i32, add(0xB, pattern(cache, "48 8B 0D ?? ?? ?? ?? 49 8B D0 E8"))),
                    ),
                    .isCharacterAllowed = functionPointer(
                        "isCharacterAllowed",
                        game.IsCharacterAllowedFunction,
                        pattern(cache, "40 57 48 83 EC 20 8B FA FF"),
                    ),
                },
            };
        }

        fn t8Init(cache: *?sdk.memory.PatternCache, comptime game_hooks: type) Self {
            return .{
                .game_version = pointer(
                    "game_version",
                    game.Version(.t8),
                    relativeOffset(i32, add(0x3, pattern(
                        cache,
                        "4C 8D 2D ?? ?? ?? ?? 49 8B CD E8 ?? ?? ?? ?? 41 B9 3F 00 00 00",
                    ))),
                ),
                .player_1 = proxy("player_1", game.Player(.t8), .{
                    relativeOffset(i32, add(0x3, pattern(cache, "4C 89 35 ?? ?? ?? ?? 41 88 5E 28"))),
                    0x30,
                    0x0,
                }),
                .player_2 = proxy("player_2", game.Player(.t8), .{
                    relativeOffset(i32, add(0x3, pattern(cache, "4C 89 35 ?? ?? ?? ?? 41 88 5E 28"))),
                    0x38,
                    0x0,
                }),
                .main_player_info = proxy("main_player_info", game.PlayerInfo(.t8), .{
                    relativeOffset(i32, add(0xF, pattern(
                        cache,
                        "88 81 88 00 00 00 88 81 A8 00 00 00 48 8B 0D",
                    ))),
                    0x0,
                    0x0,
                    0x20,
                    0x0,
                }),
                .secondary_player_info = proxy("secondary_player_info", game.PlayerInfo(.t8), .{
                    relativeOffset(i32, add(0xF, pattern(
                        cache,
                        "88 81 88 00 00 00 88 81 A8 00 00 00 48 8B 0D",
                    ))),
                    0x0,
                    0x8,
                    0x20,
                    0x0,
                }),
                .match = .fromPointer(null), // Continuously updated address.
                .ruleset = .fromPointer(null), // Continuously updated address.
                .cancel_requirements = pointer(
                    "cancel_requirements",
                    game.CancelRequirements,
                    @intFromPtr(&game_hooks.cancel_requirements),
                ),
                .replay_mode = proxy("replay_mode", game.ReplayMode, .{
                    0x0, // Continuously updated address.
                    0x98,
                    0x70,
                }),
                .camera_manager = proxy("camera_manager", game.CameraManager(.t8), .{
                    0x0, // Continuously updated address.
                    0x0,
                }),
                .depth_buffer = proxy("depth_buffer", game.DepthBuffer(.t8), .{
                    @intFromPtr(&game_hooks.depth_buffer_address),
                    0x0,
                }),
                .original_view_info = pointer(
                    "original_view_info",
                    game.ViewInfo(game_id),
                    @intFromPtr(&game_hooks.last_original_view_info),
                ),
                .overridden_view_info = pointer(
                    "overridden_view_info",
                    game.ViewInfo(game_id),
                    @intFromPtr(&game_hooks.last_overridden_view_info),
                ),
                .battle_generation = pointer(
                    "battle_generation",
                    u64,
                    @intFromPtr(&game_hooks.battle_generation),
                ),
                .allow_all_characters = pointer(
                    "allow_all_characters",
                    bool,
                    @intFromPtr(&game_hooks.allow_all_characters),
                ),
                .game_type = proxy("game_type", game.GameType(.t8), .{
                    relativeOffset(i32, add(0xB, pattern(cache, "F9 FF 0F 85 ?? ?? ?? ?? 48 8D 0D ?? ?? ?? ?? E8"))),
                }),
                .player_selections = proxy("player_selections", game.PlayerSelections(game_id), .{
                    relativeOffset(i32, add(0xF, pattern(
                        cache,
                        "88 81 88 00 00 00 88 81 A8 00 00 00 48 8B 0D",
                    ))),
                    0x0,
                }),
                .snapshot_ring_size = integer("snapshot_ring_size", deref(u32, add(0x1, pattern(
                    cache,
                    "B9 ?? ?? ?? ?? 48 8B D8 E8 ?? ?? ?? ?? 48 85 C0 74 ?? 48 8B C8 E8",
                )))),
                .snapshot_size = integer("snapshot_size", deref(u32, add(0x6, pattern(
                    cache,
                    "E8 ?? ?? ?? ?? BA ?? ?? ?? ?? 48 8B CF E8 ?? ?? ?? ?? C7 43",
                )))),
                .specific = .{
                    .cinematic_controller = proxy("cinematic_controller", game.CinematicController, .{
                        relativeOffset(i32, add(0x1A, pattern(
                            cache,
                            "48 8B C4 48 89 58 08 48 89 68 10 48 89 70 18 57 48 81 EC ?? 01 00 00 48 8B 1D",
                        ))),
                        0x20,
                        0x0,
                    }),
                    .tick_owner = proxy("tick_owner", game.TickOwner, .{ @intFromPtr(&game_hooks.tick_owner_address), 0x0 }),
                    .data_table_registry = pointer(
                        "data_table_registry",
                        ?*const game.DataTableRegistry,
                        relativeOffset(i32, add(0x4, pattern(cache, "28 48 8B 0D ?? ?? ?? ?? BA 02"))),
                    ),
                    .text_tables = proxy("text_tables", ?*const game.TextTables, .{
                        relativeOffset(i32, add(0x12, pattern(cache, "24 20 48 8B CB 0F 95"))),
                        0x0,
                        0x0,
                        0x0,
                    }),
                    .practice_task = proxy("practice_task", game.PracticeTask, .{
                        relativeOffset(i32, add(0x7, pattern(cache, "45 0F BE F1"))),
                        0x0,
                    }),
                    .pause_menu_pages = proxy("pause_menu_pages", game.PauseMenuPages, .{
                        add(-0x10, relativeOffset(i32, add(-0x5, pattern(cache, "CF 89 4D DC")))),
                    }),
                    .mode_manager = proxy("mode_manager", game.ModeManager, .{
                        relativeOffset(i32, add(0x1A, pattern(
                            cache,
                            "48 8B C4 48 89 58 08 48 89 68 10 48 89 70 18 57 48 81 EC ?? 01 00 00 48 8B 1D",
                        ))),
                        0x0,
                    }),
                    .session_manager = proxy("session_manager", game.SessionManager, .{
                        relativeOffset(i32, add(-0x6, pattern(cache, "C9 74 0E BA 05"))),
                        0x0,
                    }),
                    .main_menu_controller = proxy("main_menu_controller", game.MainMenuController, .{
                        relativeOffset(i32, add(0x7, pattern(cache, "A0 00 00 00 48 89 1D"))),
                        0x98,
                        0x0,
                    }),
                    .preferred_selection = proxy("preferred_selection", game.PreferredSelection, .{
                        relativeOffset(i32, add(-0xC, pattern(cache, "68 1B 00 00 E9 ?? ?? ?? ?? C3"))),
                        0x120328,
                    }),
                    .quick_select_vtable = integer(
                        "quick_select_vtable",
                        relativeOffset(i32, add(-0x6, pattern(cache, "03 33 C0 48 89 83 28 03"))),
                    ),
                },
                .functions = .{
                    .engineTick = functionPointer(
                        "engineTick",
                        game.EngineTickFunction,
                        relativeOffset(i32, add(-0x5, pattern(cache, "3D ?? ?? ?? ?? 00 74 EB"))),
                    ),
                    .gameplayTick = functionPointer(
                        "gameplayTick",
                        game.GameplayTickFunction(.t8),
                        pattern(cache, "48 8B C4 48 89 58 08 48 89 68 10 48 89 70 18 57 48 81 EC ?? 01 00 00 48 8B 1D"),
                    ),
                    .processInput = functionPointer(
                        "processInput",
                        game.ProcessInputFunction(.t8),
                        pattern(cache, "48 8B C4 44 89 48 20 44 89 40 18 48 89 48 08 53 57"),
                    ),
                    .processCancelRequirement = functionPointer(
                        "processCancelRequirement",
                        game.ProcessCancelRequirementFunction,
                        pattern(cache, "48 89 4C 24 08 55 53 56 57 41 54 41 55 41 56 48 8D AC 24 30 FF FF FF 48 81 EC D0 01 00 00 8B 39"),
                    ),
                    .unrealFree = functionPointer(
                        "unrealFree",
                        game.UnrealFreeFunction,
                        pattern(cache, "48 85 C9 74 ?? 53 48 83 EC 20 48 8B D9 48 8B 0D"),
                    ),
                    .findUnrealClass = functionPointer(
                        "findUnrealClass",
                        game.FindUnrealClassFunction,
                        relativeOffset(i32, add(0x7, pattern(cache, "45 33 C0 49 8B CF E8 ?? ?? ?? ?? 48 8B 4C 24 60"))),
                    ),
                    .findUnrealObjectsOfClass = functionPointer(
                        "findUnrealObjectsOfClass",
                        game.FindUnrealObjectsOfClassFunction,
                        relativeOffset(i32, add(0x1, pattern(cache, "E8 ?? ?? ?? ?? 90 48 89 6C 24 30"))),
                    ),
                    .setRenderTargets = functionPointer(
                        "setRenderTargets",
                        game.SetRenderTargetsFunction,
                        pattern(cache, "4C 8B DC 53 55 56 57 41 55 41 57"),
                    ),
                    .getGlobalsMap = functionPointer(
                        "getGlobalsMap",
                        game.GetGlobalsMapFunction,
                        relativeOffset(i32, add(0x1, pattern(
                            cache,
                            "E8 ?? ?? ?? ?? 48 8D 15 ?? ?? ?? ?? 48 8B C8 E8 ?? ?? ?? ?? 48 0F BE CB 48 83 C0 40",
                        ))),
                    ),
                    .findGlobalAddress = functionPointer(
                        "findGlobalAddress",
                        game.FindGlobalAddressFunction,
                        relativeOffset(i32, add(0x10, pattern(
                            cache,
                            "E8 ?? ?? ?? ?? 48 8D 15 ?? ?? ?? ?? 48 8B C8 E8 ?? ?? ?? ?? 48 0F BE CB 48 83 C0 40",
                        ))),
                    ),
                    .getWallColliderRadius = functionPointer(
                        "getWallColliderRadius",
                        game.GetWallColliderRadiusFunction,
                        pattern(cache, "48 89 5C 24 08 57 48 83 EC 30 48 63 DA 48 8B F9 48"),
                    ),
                    .isReplay = functionPointer(
                        "isReplay",
                        game.IsReplayFunction,
                        pattern(cache, "48 89 5C 24 08 57 48 83 EC 20 C6 01 00"),
                    ),
                    .getViewPoint = functionPointer(
                        "getViewPoint",
                        game.GetViewPointFunction(.t8),
                        pattern(cache, "48 8B C4 48 89 58 10 48 89 68 18 56 57 41 57 48 81 EC B0 00 00 00 0F 29 70 D8"),
                    ),
                    .tearDownBattle = functionPointer(
                        "tearDownBattle",
                        game.TearDownBattleFunction(.t8),
                        add(-0x9, pattern(cache, "30 48 8B 05 ?? ?? ?? ?? 48 8B F9 8B 15")),
                    ),
                    .constructSnapshotRing = functionPointer(
                        "constructSnapshotRing",
                        game.ConstructSnapshotRingFunction,
                        relativeOffset(i32, add(0x16, pattern(
                            cache,
                            "B9 ?? ?? ?? ?? 48 8B D8 E8 ?? ?? ?? ?? 48 85 C0 74 ?? 48 8B C8 E8",
                        ))),
                    ),
                    .constructSnapshot = functionPointer(
                        "constructSnapshot",
                        game.ConstructSnapshotFunction,
                        add(-0x19, pattern(cache, "20 48 8B F1 E8 ?? ?? ?? ?? 48 8D 4E 40")),
                    ),
                    .allocateSnapshotBuffers = functionPointer(
                        "allocateSnapshotBuffers",
                        game.AllocateSnapshotBuffersFunction,
                        add(-0x25, pattern(cache, "84 24 ?? ?? ?? ?? 4C 8B F1 0F")),
                    ),
                    .saveSnapshot = functionPointer(
                        "saveSnapshot",
                        game.SaveSnapshotFunction(.t8),
                        add(-0x2B, pattern(cache, "44 38 41 22")),
                    ),
                    .loadSnapshot = functionPointer(
                        "loadSnapshot",
                        game.LoadSnapshotFunction,
                        add(-0x10, pattern(cache, "79 ?? 00 4C 8B FA 0F 84")),
                    ),
                    .destructSnapshot = functionPointer(
                        "destructSnapshot",
                        game.DestructSnapshotFunction,
                        relativeOffset(i32, add(0x1, pattern(
                            cache,
                            "E8 ?? ?? ?? ?? BA ?? ?? ?? ?? 48 8B CF E8 ?? ?? ?? ?? C7 43",
                        ))),
                    ),
                    .findDataTable = functionPointer(
                        "findDataTable",
                        game.FindDataTableFunction,
                        relativeOffset(i32, add(0xE, pattern(cache, "28 48 8B 0D ?? ?? ?? ?? BA 02"))),
                    ),
                    .findText = functionPointer(
                        "findText",
                        game.FindTextFunction,
                        relativeOffset(i32, add(-0x38, pattern(cache, "CE 48 8B 90 08"))),
                    ),
                    .isCharacterAllowed = functionPointer(
                        "isCharacterAllowed",
                        game.IsCharacterAllowedFunction,
                        pattern(
                            cache,
                            "48 89 5C 24 10 48 89 74 24 18 55 57 41 56 48 8D 6C 24 F0 48 81 EC 10 01 00 00 48 8B 05 ?? ?? ?? ?? 48 33 C4 48 89 45 00 8B FA",
                        ),
                    ),
                },
            };
        }

        pub fn testingInit(params: struct {
            game_version: ?*const game.Version(game_id) = null,
            player_1: ?*const game.Player(game_id) = null,
            player_2: ?*const game.Player(game_id) = null,
            main_player_info: ?*const game.PlayerInfo(game_id) = null,
            secondary_player_info: ?*const game.PlayerInfo(game_id) = null,
            match: ?*const game.Match(game_id) = null,
            ruleset: ?*const game.Ruleset(game_id) = null,
            cancel_requirements: ?*const game.CancelRequirements = null,
            replay_mode: ?*const game.ReplayMode = null,
            camera_manager: ?*const game.CameraManager(game_id) = null,
            depth_buffer: ?*const game.DepthBuffer(game_id) = null,
            original_view_info: ?*const game.ViewInfo(game_id) = null,
            overridden_view_info: ?*const game.ViewInfo(game_id) = null,
            battle_generation: ?*const u64 = null,
            allow_all_characters: ?*const bool = null,
            player_selections: ?*const game.PlayerSelections(game_id) = null,
            game_type: ?*const game.GameType(game_id) = null,
            snapshot_ring_size: ?usize = null,
            snapshot_size: ?usize = null,
            specific: switch (game_id) {
                .t7 => struct {
                    wall_collider_radii: ?*const game.WallColliderRadii = null,
                    character_list: ?*const game.BinaryList = null,
                    stage_list: ?*const game.BinaryList = null,
                    text_manager: ?*const ?*const game.TextManager = null,
                    game_sequence: ?*const game.GameSequence = null,
                    game_mode: ?*const game.GameMode = null,
                    practice_manager: ?*const game.PracticeManager = null,
                    battle_manager: ?*const game.BattleManager = null,
                    controller_disconnect_handler: ?*const game.ControllerDisconnectHandler = null,
                    input_manager: ?*const game.InputManager = null,
                    character_grid: ?*const game.CharacterGrid = null,
                    main_menu_deleter: ?usize = null,
                    side_select_deleter: ?usize = null,
                    character_select_vtable: ?usize = null,
                },
                .t8 => struct {
                    cinematic_controller: ?*const game.CinematicController = null,
                    tick_owner: ?*const game.TickOwner = null,
                    data_table_registry: ?*const ?*const game.DataTableRegistry = null,
                    text_tables: ?*const ?*const game.TextTables = null,
                    practice_task: ?*const game.PracticeTask = null,
                    pause_menu_pages: ?*const game.PauseMenuPages = null,
                    mode_manager: ?*const game.ModeManager = null,
                    session_manager: ?*const game.SessionManager = null,
                    main_menu_controller: ?*const game.MainMenuController = null,
                    preferred_selection: ?*const game.PreferredSelection = null,
                    quick_select_vtable: ?usize = null,
                },
            } = .{},
            walls: []const game.Wall(game_id) = &.{},
            floors: []const game.Floor(game_id) = &.{},
            player_starts: []const game.PlayerStart(game_id) = &.{},
            functions: Functions = .{},
            unreal_classes: UnrealClasses = .{},
            catalog: game.Catalog = .{},
        }) Self {
            if (!builtin.is_test) {
                @compileError("This function is only supposed to be called from inside tests.");
            }
            const makePointerArray = struct {
                fn call(
                    comptime Element: type,
                    comptime capacity: usize,
                    slice: []const Element,
                ) Array(capacity, Pointer(Element), .fromPointer(null), false) {
                    var result: Array(capacity, Pointer(Element), .fromPointer(null), false) = .empty;
                    for (slice) |*element| {
                        result.append(.fromPointer(element)) catch @panic("Slice does not fit into the array.");
                    }
                    return result;
                }
            }.call;
            return .{
                .game_version = .fromPointer(params.game_version),
                .player_1 = .fromPointer(params.player_1),
                .player_2 = .fromPointer(params.player_2),
                .main_player_info = .fromPointer(params.main_player_info),
                .secondary_player_info = .fromPointer(params.secondary_player_info),
                .match = .fromPointer(params.match),
                .ruleset = .fromPointer(params.ruleset),
                .cancel_requirements = .fromPointer(params.cancel_requirements),
                .replay_mode = .fromPointer(params.replay_mode),
                .camera_manager = .fromPointer(params.camera_manager),
                .depth_buffer = .fromPointer(params.depth_buffer),
                .original_view_info = .fromPointer(params.original_view_info),
                .overridden_view_info = .fromPointer(params.overridden_view_info),
                .battle_generation = .fromPointer(params.battle_generation),
                .allow_all_characters = .fromPointer(params.allow_all_characters),
                .player_selections = .fromPointer(params.player_selections),
                .game_type = .fromPointer(params.game_type),
                .snapshot_ring_size = params.snapshot_ring_size,
                .snapshot_size = params.snapshot_size,
                .specific = switch (game_id) {
                    .t7 => .{
                        .wall_collider_radii = .fromPointer(params.specific.wall_collider_radii),
                        .character_list = .fromPointer(params.specific.character_list),
                        .stage_list = .fromPointer(params.specific.stage_list),
                        .text_manager = .fromPointer(params.specific.text_manager),
                        .game_sequence = .fromPointer(params.specific.game_sequence),
                        .game_mode = .fromPointer(params.specific.game_mode),
                        .practice_manager = .fromPointer(params.specific.practice_manager),
                        .battle_manager = .fromPointer(params.specific.battle_manager),
                        .controller_disconnect_handler = .fromPointer(params.specific.controller_disconnect_handler),
                        .input_manager = .fromPointer(params.specific.input_manager),
                        .character_grid = .fromPointer(params.specific.character_grid),
                        .main_menu_deleter = params.specific.main_menu_deleter,
                        .side_select_deleter = params.specific.side_select_deleter,
                        .character_select_vtable = params.specific.character_select_vtable,
                    },
                    .t8 => .{
                        .cinematic_controller = .fromPointer(params.specific.cinematic_controller),
                        .tick_owner = .fromPointer(params.specific.tick_owner),
                        .data_table_registry = .fromPointer(params.specific.data_table_registry),
                        .text_tables = .fromPointer(params.specific.text_tables),
                        .practice_task = .fromPointer(params.specific.practice_task),
                        .pause_menu_pages = .fromPointer(params.specific.pause_menu_pages),
                        .mode_manager = .fromPointer(params.specific.mode_manager),
                        .session_manager = .fromPointer(params.specific.session_manager),
                        .main_menu_controller = .fromPointer(params.specific.main_menu_controller),
                        .preferred_selection = .fromPointer(params.specific.preferred_selection),
                        .quick_select_vtable = params.specific.quick_select_vtable,
                    },
                },
                .walls = makePointerArray(game.Wall(game_id), max_walls, params.walls),
                .floors = makePointerArray(game.Floor(game_id), max_floors, params.floors),
                .player_starts = makePointerArray(game.PlayerStart(game_id), max_player_starts, params.player_starts),
                .functions = params.functions,
                .unreal_classes = params.unreal_classes,
                .catalog = params.catalog,
            };
        }

        pub fn updateEngineAddresses(self: *Self) void {
            self.updateGameplayAddresses();
            self.updateUnrealClasses();
            self.updateUnrealObjectAddresses(&self.walls, self.unreal_classes.wall);
            self.updateUnrealObjectAddresses(&self.floors, self.unreal_classes.floor);
            self.updateUnrealObjectAddresses(&self.player_starts, self.unreal_classes.player_start);
            self.updateCatalog();
        }

        pub fn updateGameplayAddresses(self: *Self) void {
            switch (game_id) {
                .t7 => return,
                .t8 => {},
            }
            const getGlobalsMap = self.functions.getGlobalsMap orelse return;
            const findGlobalAddress = self.functions.findGlobalAddress orelse return;
            const map = getGlobalsMap();
            self.match.address = findGlobalAddress(map, &.match);
            self.ruleset.address = findGlobalAddress(map, &.ruleset);
            self.replay_mode.trail.buffer[0] = offsetGlobalAddress(findGlobalAddress(map, &.replay), 0x8);
            self.camera_manager.trail.buffer[0] = offsetGlobalAddress(findGlobalAddress(map, &.camera_root), 0x288);
        }

        fn updateCatalog(self: *Self) void {
            if (self.catalog.characters == null) {
                self.catalog.characters = game.Catalog.charactersFromMemory(game_id, self);
            }
            if (self.catalog.stages == null) {
                self.catalog.stages = game.Catalog.stagesFromMemory(game_id, self);
            }
        }

        fn offsetGlobalAddress(address: usize, offset: usize) usize {
            if (address == 0) {
                return 0;
            }
            return address +| offset;
        }

        fn updateUnrealClasses(self: *Self) void {
            const findClass = self.functions.findUnrealClass orelse return;
            const w = std.unicode.utf8ToUtf16LeStringLiteral;
            const classes = &self.unreal_classes;
            if (classes.wall == null) {
                classes.wall = switch (game_id) {
                    .t7 => findClass(null, w("/Script/TekkenGame.TekkenWallActor"), true),
                    .t8 => findClass(null, w("/Script/Polaris.PolarisStageWallActor"), true),
                };
            }
            if (classes.photo_mode_wall == null) {
                classes.photo_mode_wall = switch (game_id) {
                    .t7 => null,
                    .t8 => findClass(null, w("/Script/Polaris.PolarisPhotoModeWallActor"), true),
                };
            }
            if (classes.player_start == null) {
                classes.player_start = switch (game_id) {
                    .t7 => findClass(null, w("/Script/TekkenGame.TekkenPlayerStart"), true),
                    .t8 => findClass(null, w("/Script/Polaris.PolarisBattlePlayerStart"), true),
                };
            }
            if (classes.floor == null) {
                classes.floor = switch (game_id) {
                    .t7 => findClass(null, w("/Script/TekkenGame.TekkenFloorActor"), true),
                    .t8 => findClass(null, w("/Script/Polaris.PolarisStageFloorActor"), true),
                };
            }
        }

        fn updateUnrealObjectAddresses(
            self: *const Self,
            addresses: anytype,
            class_maybe: ?*const game.UnrealClass,
        ) void {
            if (@typeInfo(@TypeOf(addresses)) != .pointer) {
                @compileError(
                    "Expecting the pointers to be passed by reference but got type: " ++ @typeName(@TypeOf(addresses)),
                );
            }
            const findUnrealObjectsOfClass = self.functions.findUnrealObjectsOfClass orelse return;
            const unrealFree = self.functions.unrealFree orelse return;
            const class = class_maybe orelse return;

            var list = game.UnrealArrayList(*game.UnrealObject).empty;
            findUnrealObjectsOfClass(class, &list, true, .default_exclude, .{});
            defer list.free(unrealFree);

            const slice = list.asSlice();
            addresses.* = .empty;
            for (slice) |element| {
                addresses.append(.{ .address = @intFromPtr(element) }) catch {};
            }
        }

        fn initPatternCache(
            allocator: std.mem.Allocator,
            io: std.Io,
            file_name: []const u8,
        ) !sdk.memory.PatternCache {
            const main_module = sdk.os.Module.getMain() catch |err| {
                sdk.misc.error_context.append("Failed to get main module.", .{});
                return err;
            };
            const range = main_module.getMemoryRange() catch |err| {
                sdk.misc.error_context.append("Failed to get main module memory range.", .{});
                return err;
            };
            var cache = sdk.memory.PatternCache.init(allocator, range);
            loadPatternCache(&cache, io, file_name) catch |err| {
                sdk.misc.error_context.append("Failed to load memory pattern cache. Using empty cache.", .{});
                sdk.misc.error_context.logWarning(err);
            };
            return cache;
        }

        fn deinitPatternCache(
            cache: *sdk.memory.PatternCache,
            io: std.Io,
            file_name: []const u8,
        ) void {
            savePatternCache(cache, io, file_name) catch |err| {
                sdk.misc.error_context.append("Failed to save memory pattern cache.", .{});
                sdk.misc.error_context.logWarning(err);
            };
            cache.deinit();
        }

        fn loadPatternCache(
            cache: *sdk.memory.PatternCache,
            io: std.Io,
            file_name: []const u8,
        ) !void {
            const executable_timestamp = sdk.os.getExecutableTimestamp() catch |err| {
                sdk.misc.error_context.append("Failed to get executable timestamp.", .{});
                return err;
            };
            return cache.load(io, file_name, executable_timestamp);
        }

        fn savePatternCache(
            cache: *sdk.memory.PatternCache,
            io: std.Io,
            file_name: []const u8,
        ) !void {
            const executable_timestamp = sdk.os.getExecutableTimestamp() catch |err| {
                sdk.misc.error_context.append("Failed to get executable timestamp.", .{});
                return err;
            };
            return cache.save(io, file_name, executable_timestamp);
        }
    };
}

fn proxy(name: []const u8, comptime Type: type, offsets: anytype) sdk.memory.Proxy(Type) {
    if (@typeInfo(@TypeOf(offsets)) != .array) {
        const coerced: [offsets.len]anyerror!usize = offsets;
        return proxy(name, Type, coerced);
    }
    var last_error: ?anyerror = null;
    var mapped_offsets: [offsets.len]?usize = undefined;
    for (offsets, 0..) |offset, i| {
        if (offset) |o| {
            mapped_offsets[i] = o;
        } else |err| {
            last_error = err;
            mapped_offsets[i] = null;
        }
    }
    if (last_error) |err| {
        if (!builtin.is_test) {
            sdk.misc.error_context.append("Failed to resolve proxy: {s}", .{name});
            sdk.misc.error_context.logError(err);
        }
    }
    return .fromArray(mapped_offsets);
}

fn pointer(name: []const u8, comptime Type: type, address: anyerror!usize) sdk.memory.Pointer(Type) {
    const addr = address catch |err| {
        if (!builtin.is_test) {
            sdk.misc.error_context.append("Failed to resolve pointer: {s}", .{name});
            sdk.misc.error_context.logError(err);
        }
        return .{ .address = 0 };
    };
    return .{ .address = addr };
}

fn integer(name: []const u8, result: anyerror!usize) ?usize {
    return result catch |err| {
        if (!builtin.is_test) {
            sdk.misc.error_context.append("Failed to resolve integer: {s}", .{name});
            sdk.misc.error_context.logError(err);
        }
        return null;
    };
}

fn functionPointer(name: []const u8, comptime Function: type, address: anyerror!usize) ?*const Function {
    const addr = address catch |err| {
        if (!builtin.is_test) {
            sdk.misc.error_context.append("Failed to resolve function pointer: {s}", .{name});
            sdk.misc.error_context.logError(err);
        }
        return null;
    };
    if (!sdk.os.isMemoryReadable(addr, 6)) {
        if (!builtin.is_test) {
            sdk.misc.error_context.new("The memory address is not readable: 0x{X}", .{addr});
            sdk.misc.error_context.append("Failed to resolve function pointer: {s}", .{name});
            sdk.misc.error_context.logError(error.NotReadable);
        }
        return null;
    }
    return @ptrFromInt(addr);
}

fn pattern(pattern_cache: *?sdk.memory.PatternCache, comptime pattern_string: []const u8) !usize {
    const cache = if (pattern_cache.*) |*c| c else {
        sdk.misc.error_context.new("No memory pattern cache to find the memory pattern in.", .{});
        return error.NoPatternCache;
    };
    const memory_pattern = sdk.memory.Pattern.fromComptime(pattern_string);
    const address = cache.findAddress(&memory_pattern) catch |err| {
        sdk.misc.error_context.append("Failed to find address of memory pattern: {f}", .{memory_pattern});
        return err;
    };
    return address;
}

fn deref(comptime Type: type, address: anyerror!usize) !usize {
    if (Type != u8 and Type != u16 and Type != u32 and Type != u64) {
        @compileError("Unsupported deref type: " ++ @typeName(Type));
    }
    const addr = try address;
    const value = sdk.memory.dereferenceMisaligned(Type, addr) catch |err| {
        sdk.misc.error_context.append("Failed to dereference {s} on memory address: 0x{X}", .{ @typeName(Type), addr });
        return err;
    };
    return @intCast(value);
}

fn relativeOffset(comptime Offset: type, address: anyerror!usize) !usize {
    const addr = try address;
    const offset_address = sdk.memory.resolveRelativeOffset(Offset, addr) catch |err| {
        sdk.misc.error_context.append(
            "Failed to resolve {s} relative memory offset at address: 0x{X}",
            .{ @typeName(Offset), addr },
        );
        return err;
    };
    return offset_address;
}

fn add(comptime addition: comptime_int, address: anyerror!usize) !usize {
    const addr = try address;
    if (addition >= 0) {
        return std.math.add(usize, addr, addition) catch |err| {
            sdk.misc.error_context.new("Adding 0x{X} to address 0x{X} resulted in an overflow.", .{ addition, addr });
            return err;
        };
    } else {
        return std.math.sub(usize, addr, -addition) catch |err| {
            sdk.misc.error_context.new("Adding -0x{X} to address 0x{X} resulted in an overflow.", .{ -addition, addr });
            return err;
        };
    }
}

const testing = std.testing;

test "proxy should construct a proxy from offsets" {
    const byte_proxy = proxy("byte_proxy", u8, .{ 1, 2, 3 });
    try testing.expectEqualSlices(?usize, &.{ 1, 2, 3 }, byte_proxy.trail.getOffsets());
}

test "proxy should map errors to null values" {
    sdk.misc.error_context.new("Test error.", .{});
    const byte_proxy = proxy("byte_proxy", u8, .{ 1, error.Test, 2, error.Test });
    try testing.expectEqualSlices(?usize, &.{ 1, null, 2, null }, byte_proxy.trail.getOffsets());
}

test "pointer should return a pointer with the provided address when an address is provided" {
    const ptr = pointer("test", u32, 123);
    try testing.expectEqual(123, ptr.address);
}

test "pointer should return a pointer with zero address when error is provided" {
    const ptr = pointer("test", u32, error.Test);
    try testing.expectEqual(0, ptr.address);
}

test "integer should return the provided value when a value is provided" {
    try testing.expectEqual(123, integer("test", 123));
}

test "integer should return null when error is provided" {
    try testing.expectEqual(null, integer("test", error.Test));
}

test "functionPointer should return a function pointer when address is valid" {
    const function = struct {
        fn call(a: i32, b: i32) i32 {
            return a + b;
        }
    }.call;
    const function_pointer = functionPointer("function", @TypeOf(function), @intFromPtr(&function));
    try testing.expectEqual(function, function_pointer);
}

test "functionPointer should return null when address is error" {
    const function_pointer = functionPointer("function", fn (i32, i32) i32, error.Test);
    try testing.expectEqual(null, function_pointer);
}

test "functionPointer should return null when address is not readable" {
    const function_pointer = functionPointer("function", fn (i32, i32) i32, std.math.maxInt(usize));
    try testing.expectEqual(null, function_pointer);
}

test "pattern should return correct value when pattern exists" {
    const data = [_]u8{ 0x0, 0x1, 0x2, 0x3, 0x4, 0x5, 0x6, 0x7, 0x8, 0x9 };
    const range = sdk.memory.Range.fromPointer(&data);
    var cache: ?sdk.memory.PatternCache = sdk.memory.PatternCache.init(testing.allocator, range);
    defer if (cache) |*c| c.deinit();
    try testing.expectEqual(@intFromPtr(&data[4]), pattern(&cache, "04 ?? ?? 07"));
}

test "pattern should error when no cache" {
    var cache: ?sdk.memory.PatternCache = null;
    try testing.expectError(error.NoPatternCache, pattern(&cache, "04 ?? ?? 07"));
}

test "pattern should error when pattern does not exist" {
    const data = [_]u8{ 0x0, 0x1, 0x2, 0x3, 0x4, 0x5, 0x6, 0x7, 0x8, 0x9 };
    const range = sdk.memory.Range.fromPointer(&data);
    var cache: ?sdk.memory.PatternCache = sdk.memory.PatternCache.init(testing.allocator, range);
    defer if (cache) |*c| c.deinit();
    try testing.expectError(error.NotFound, pattern(&cache, "05 ?? ?? 02"));
}

test "deref should return correct value when memory is readable" {
    const value: u64 = 0xFF00;
    const address = @intFromPtr(&value) + 1;
    try testing.expectEqual(0xFF, deref(u32, address));
}

test "deref should return error when error argument" {
    try testing.expectError(error.Test, deref(u64, error.Test));
}

test "deref should return error when memory is not readable" {
    try testing.expectError(error.NotReadable, deref(u64, 0));
}

test "relativeOffset should return correct value when good offset address" {
    const data = [_]u8{ 3, 1, 2, 3, 4 };
    const offset_address = relativeOffset(u8, @intFromPtr(&data[0]));
    try testing.expectEqual(@intFromPtr(&data[data.len - 1]), offset_address);
}

test "relativeOffset should error when error argument" {
    try testing.expectError(error.Test, relativeOffset(u8, error.Test));
}

test "relativeOffset should error when bad offset address" {
    try testing.expectError(error.NotReadable, relativeOffset(u8, std.math.maxInt(usize)));
}

test "add should return correct value when no overflow and positive argument" {
    try testing.expectEqual(3, add(1, 2));
    try testing.expectEqual(3, add(-2, 5));
}

test "add should error when error argument" {
    try testing.expectError(error.Test, add(1, error.Test));
}

test "add should error when address space overflows" {
    try testing.expectError(error.Overflow, add(1, std.math.maxInt(usize)));
    try testing.expectError(error.Overflow, add(-1, 0));
}

test "updateEngineAddresses should fill the catalog once the game data is available" {
    const CharacterList = extern struct {
        header: game.BinaryList,
        entries: [1]game.CharacterListEntry(.t7),
    };
    const StageList = extern struct {
        header: game.BinaryList,
        entries: [1]game.StageListEntry(.t7),
    };
    const Mock = struct {
        fn getText(_: *const game.TextManager, key: [*:0]const u8) callconv(.c) [*:0]const u8 {
            const span = std.mem.span(key);
            if (std.mem.eql(u8, span, "character_key_1")) return "CHARACTER 1";
            if (std.mem.eql(u8, span, "stage_key_1")) return "STAGE 1";
            return "";
        }
    };
    const character_list = CharacterList{
        .header = .{ .len = 1 },
        .entries = .{.{ .id = 0, .category = .playable, .name_text_key = "character_key_1" }},
    };
    const stage_list = StageList{
        .header = .{ .len = 1 },
        .entries = .{.{ .id = 0, .flags = .{ .is_selectable = true }, .name_text_key = "stage_key_1" }},
    };
    const manager: ?*const game.TextManager = @ptrFromInt(0x10);
    var memory = Memory(.t7).testingInit(.{
        .specific = .{
            .character_list = &character_list.header,
            .stage_list = &stage_list.header,
            .text_manager = &manager,
        },
    });

    memory.updateEngineAddresses();
    try testing.expectEqual(null, memory.catalog.characters);
    try testing.expectEqual(null, memory.catalog.stages);

    memory.functions.getText = Mock.getText;
    memory.updateEngineAddresses();
    const characters = memory.catalog.characters orelse return error.TestUnexpectedResult;
    try testing.expectEqual(1, characters.len);
    try testing.expectEqualStrings("CHARACTER 1", characters.buffer[0].name.asSlice());
    const stages = memory.catalog.stages orelse return error.TestUnexpectedResult;
    try testing.expectEqual(1, stages.len);
    try testing.expectEqualStrings("STAGE 1", stages.buffer[0].name.asSlice());
}

test "updateEngineAddresses should keep the catalog lists after they were filled" {
    var characters = game.Catalog.Entities.empty;
    try characters.append(.{ .id = 0, .name = .fromSliceTrimmed("CHARACTER 1"), .kind = .regular });
    var memory = Memory(.t7).testingInit(.{
        .catalog = .{ .characters = characters, .stages = null },
    });

    memory.updateEngineAddresses();

    const kept_characters = memory.catalog.characters orelse return error.TestUnexpectedResult;
    try testing.expectEqual(1, kept_characters.len);
    try testing.expectEqualStrings("CHARACTER 1", kept_characters.buffer[0].name.asSlice());
    try testing.expectEqual(null, memory.catalog.stages);
}
