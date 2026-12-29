const std = @import("std");
const sdk = @import("sdk/root.zig");

test {
    _ = @import("sdk/dx11/context.zig");
    _ = @import("sdk/dx11/error.zig");
    _ = @import("sdk/dx11/functions.zig");
    _ = @import("sdk/dx11/hooks.zig");
    _ = @import("sdk/dx11/misc.zig");
    _ = @import("sdk/dx11/shader.zig");
    _ = @import("sdk/dx11/shader_config.zig");
    _ = @import("sdk/dx11/testing_context.zig");

    _ = @import("sdk/dx12/context.zig");
    _ = @import("sdk/dx12/descriptor_heap_allocator.zig");
    _ = @import("sdk/dx12/error.zig");
    _ = @import("sdk/dx12/functions.zig");
    _ = @import("sdk/dx12/hooks.zig");
    _ = @import("sdk/dx12/misc.zig");
    _ = @import("sdk/dx12/shader.zig");
    _ = @import("sdk/dx12/shader_config.zig");
    _ = @import("sdk/dx12/testing_context.zig");

    _ = @import("sdk/io/irony.zig");
    _ = @import("sdk/io/json.zig");
    _ = @import("sdk/io/virtual_cwd_io.zig");
    _ = @import("sdk/io/zstd.zig");

    _ = @import("sdk/log/buffer.zig");
    _ = @import("sdk/log/composite.zig");
    _ = @import("sdk/log/console.zig");
    _ = @import("sdk/log/file.zig");
    _ = @import("sdk/log/message.zig");

    _ = @import("sdk/math/convex_hull.zig");
    _ = @import("sdk/math/easing.zig");
    _ = @import("sdk/math/intersection.zig");
    _ = @import("sdk/math/matrix.zig");
    _ = @import("sdk/math/raycasting.zig");
    _ = @import("sdk/math/shapes.zig");
    _ = @import("sdk/math/vector.zig");

    _ = @import("sdk/mcp/json_rpc.zig");
    _ = @import("sdk/mcp/server.zig");
    _ = @import("sdk/mcp/http.zig");

    _ = @import("sdk/memory/bitfield.zig");
    _ = @import("sdk/memory/boolean.zig");
    _ = @import("sdk/memory/converted_value.zig");
    _ = @import("sdk/memory/cpp_list.zig");
    _ = @import("sdk/memory/cpp_vector.zig");
    _ = @import("sdk/memory/hooking.zig");
    _ = @import("sdk/memory/misc.zig");
    _ = @import("sdk/memory/memory_usage_allocator.zig");
    _ = @import("sdk/memory/pattern.zig");
    _ = @import("sdk/memory/pattern_cache.zig");
    _ = @import("sdk/memory/pointer.zig");
    _ = @import("sdk/memory/pointer_trail.zig");
    _ = @import("sdk/memory/proxy.zig");
    _ = @import("sdk/memory/range.zig");
    _ = @import("sdk/memory/struct_with_offsets.zig");

    _ = @import("sdk/misc/bounded_array.zig");
    _ = @import("sdk/misc/bounded_string.zig");
    _ = @import("sdk/misc/call_queue.zig");
    _ = @import("sdk/misc/circular_buffer.zig");
    _ = @import("sdk/misc/error_context.zig");
    _ = @import("sdk/misc/meta.zig");
    _ = @import("sdk/misc/task.zig");
    _ = @import("sdk/misc/timer.zig");
    _ = @import("sdk/misc/timestamp.zig");
    _ = @import("sdk/misc/version.zig");

    _ = @import("sdk/os/error.zig");
    _ = @import("sdk/os/memory.zig");
    _ = @import("sdk/os/misc.zig");
    _ = @import("sdk/os/module.zig");
    _ = @import("sdk/os/process.zig");
    _ = @import("sdk/os/process_id.zig");
    _ = @import("sdk/os/raw_input_hook.zig");
    _ = @import("sdk/os/remote_slice.zig");
    _ = @import("sdk/os/remote_thread.zig");
    _ = @import("sdk/os/shared_value.zig");
    _ = @import("sdk/os/window_procedure.zig");

    _ = @import("sdk/ui/allocator.zig");
    _ = @import("sdk/ui/backend.zig");
    _ = @import("sdk/ui/context.zig");
    _ = @import("sdk/ui/testing_context.zig");
    _ = @import("sdk/ui/data.zig");
    _ = @import("sdk/ui/keyboard.zig");
    _ = @import("sdk/ui/test_context.zig");
    _ = @import("sdk/ui/toasts.zig");

    _ = @import("injector.zig");
    _ = @import("injector/injected_module.zig");
    _ = @import("injector/process_loop.zig");

    _ = @import("dll.zig");
    _ = @import("dll/event_bus.zig");

    _ = @import("dll/core/automation.zig");
    _ = @import("dll/core/camera_director.zig");
    _ = @import("dll/core/controller.zig");
    _ = @import("dll/core/core.zig");
    _ = @import("dll/core/frame_pipeline.zig");
    _ = @import("dll/core/hit_detector.zig");
    _ = @import("dll/core/move_detector.zig");
    _ = @import("dll/core/move_measurer.zig");
    _ = @import("dll/core/practice_setup.zig");
    _ = @import("dll/core/recent_operations.zig");
    _ = @import("dll/core/save_states.zig");
    _ = @import("dll/core/simulation.zig");
    _ = @import("dll/core/tai_editor.zig");
    _ = @import("dll/core/tai_recording_coordinator.zig");
    _ = @import("dll/core/throw_escape_detector.zig");
    _ = @import("dll/core/tool_assisted_input.zig");

    _ = @import("dll/game/capturer.zig");
    _ = @import("dll/game/catalog.zig");
    _ = @import("dll/game/conversions.zig");
    _ = @import("dll/game/frame_detector.zig");
    _ = @import("dll/game/hooks.zig");
    _ = @import("dll/game/input_override.zig");
    _ = @import("dll/game/memory.zig");
    _ = @import("dll/game/online.zig");
    _ = @import("dll/game/practice_setup.zig");
    _ = @import("dll/game/simulation_override.zig");
    _ = @import("dll/game/snapshots.zig");
    _ = @import("dll/game/types.zig");

    _ = @import("dll/mcp/camera.zig");
    _ = @import("dll/mcp/catalog.zig");
    _ = @import("dll/mcp/diagnostics.zig");
    _ = @import("dll/mcp/frames.zig");
    _ = @import("dll/mcp/misc.zig");
    _ = @import("dll/mcp/practice_setup.zig");
    _ = @import("dll/mcp/recording.zig");
    _ = @import("dll/mcp/save_states.zig");
    _ = @import("dll/mcp/server.zig");
    _ = @import("dll/mcp/simulation.zig");
    _ = @import("dll/mcp/tai.zig");

    _ = @import("dll/model/camera.zig");
    _ = @import("dll/model/floor_gimmicks.zig");
    _ = @import("dll/model/frame.zig");
    _ = @import("dll/model/hit_lines.zig");
    _ = @import("dll/model/hurt_cylinders.zig");
    _ = @import("dll/model/input.zig");
    _ = @import("dll/model/misc.zig");
    _ = @import("dll/model/player_collider.zig");
    _ = @import("dll/model/player.zig");
    _ = @import("dll/model/projectiles.zig");
    _ = @import("dll/model/realignment.zig");
    _ = @import("dll/model/recording.zig");
    _ = @import("dll/model/settings.zig");
    _ = @import("dll/model/skeleton.zig");
    _ = @import("dll/model/throw_escape.zig");
    _ = @import("dll/model/wall_collider.zig");
    _ = @import("dll/model/walls.zig");

    _ = @import("dll/rendering/lines.zig");
    _ = @import("dll/rendering/rendering.zig");
    _ = @import("dll/rendering/shapes.zig");
    _ = @import("dll/rendering/triangles.zig");

    _ = @import("dll/ui/about.zig");
    _ = @import("dll/ui/camera_menu.zig");
    _ = @import("dll/ui/captured_frame.zig");
    _ = @import("dll/ui/colliders.zig");
    _ = @import("dll/ui/confirm_dialog.zig");
    _ = @import("dll/ui/control_hints.zig");
    _ = @import("dll/ui/details.zig");
    _ = @import("dll/ui/dialog.zig");
    _ = @import("dll/ui/file_menu.zig");
    _ = @import("dll/ui/forward_directions.zig");
    _ = @import("dll/ui/free_look_camera.zig");
    _ = @import("dll/ui/game_memory.zig");
    _ = @import("dll/ui/hit_lines.zig");
    _ = @import("dll/ui/hurt_cylinders.zig");
    _ = @import("dll/ui/ingame_camera.zig");
    _ = @import("dll/ui/logs.zig");
    _ = @import("dll/ui/main_window.zig");
    _ = @import("dll/ui/match_bar.zig");
    _ = @import("dll/ui/measure_tool.zig");
    _ = @import("dll/ui/memory_usage.zig");
    _ = @import("dll/ui/menu_bar.zig");
    _ = @import("dll/ui/message_window.zig");
    _ = @import("dll/ui/navigation_layout.zig");
    _ = @import("dll/ui/playback_controls.zig");
    _ = @import("dll/ui/practice_setup.zig");
    _ = @import("dll/ui/projectiles.zig");
    _ = @import("dll/ui/quadrant_layout.zig");
    _ = @import("dll/ui/save_states.zig");
    _ = @import("dll/ui/settings.zig");
    _ = @import("dll/ui/shapes.zig");
    _ = @import("dll/ui/simulation_controls.zig");
    _ = @import("dll/ui/skeletons.zig");
    _ = @import("dll/ui/stage.zig");
    _ = @import("dll/ui/tai.zig");
    _ = @import("dll/ui/tai_controls.zig");
    _ = @import("dll/ui/tai_table.zig");
    _ = @import("dll/ui/ui.zig");
    _ = @import("dll/ui/version_info.zig");
    _ = @import("dll/ui/view.zig");
    _ = @import("dll/ui/view_camera.zig");
    _ = @import("dll/ui/views.zig");
    _ = @import("dll/ui/windows.zig");
}

/// Called by the custom test runner (src/test_runner.zig).
pub const test_runner_hooks = struct {
    pub fn beforeTest() void {
        sdk.misc.error_context.clear();
    }

    /// Returns null when the error context is empty.
    pub fn formatErrorContext(allocator: std.mem.Allocator) ?[]const u8 {
        if (sdk.misc.error_context.items.len == 0) {
            return null;
        }
        return std.fmt.allocPrint(allocator, "{f}", .{sdk.misc.error_context}) catch @panic("Out of memory.");
    }

    /// Returns the number of memory leaks detected by the UI testing context.
    pub fn afterAllTests() usize {
        return sdk.ui.deinitTestingContextAndDetectLeaks();
    }
};
