const std = @import("std");
const imgui = @import("imgui");
const sdk = @import("../../sdk/root.zig");
const core = @import("../core/root.zig");
const ui = @import("root.zig");

pub const Tai = struct {
    table: ui.TaiTable(.{}),
    controls: ui.TaiControls,
    controls_height: f32 = 0,

    const Self = @This();

    pub fn init(allocator: std.mem.Allocator) Self {
        return .{
            .table = .init(allocator),
            .controls = .{},
        };
    }

    pub fn deinit(self: *Self) void {
        self.table.deinit();
    }

    pub fn draw(
        self: *Self,
        controller: *core.Controller,
        tai: *core.ToolAssistedInput,
        coordinator: *core.TaiRecordingCoordinator,
        save_states: *const core.SaveStates(.{}),
    ) void {
        const available_size = imgui.igGetContentRegionAvail();
        const table_height = available_size.y - self.controls_height;

        if (imgui.igBeginChild_Str("table", .{ .y = table_height }, 0, imgui.ImGuiWindowFlags_NoMove)) {
            self.table.draw(tai, controller, &self.controls.enable_player_1, &self.controls.enable_player_2);
        }
        imgui.igEndChild();
        if (imgui.igBeginChild_Str("controls", .{}, 0, 0)) {
            const start_y = imgui.igGetCursorPosY();
            self.controls.draw(tai, coordinator, &self.table.editor.selection, save_states);
            self.controls_height = imgui.igGetCursorPosY() - start_y;
        }
        imgui.igEndChild();
    }
};
