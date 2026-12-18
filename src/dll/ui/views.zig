const imgui = @import("imgui");
const model = @import("../model/root.zig");
const rendering = @import("../rendering/root.zig");
const ui = @import("root.zig");

pub const Views = struct {
    quadrant_layout: ui.QuadrantLayout = .{},
    view: ui.View = .{},

    const Self = @This();
    const QuadrantContext = struct {
        self: *Self,
        settings: *const model.Settings,
        details: *const ui.Details,
        frame: ?*const model.Frame,
        previous_frame: ?*const model.Frame,
    };

    pub fn processFrame(self: *Self, settings: *const model.Settings, frame: *const model.Frame) void {
        self.view.processFrame(settings, frame);
    }

    pub fn update(self: *Self, delta_time: f32) void {
        self.view.update(delta_time);
    }

    pub fn draw(
        self: *Self,
        settings: *const model.Settings,
        details: *const ui.Details,
        frame: ?*const model.Frame,
        previous_frame: ?*const model.Frame,
    ) void {
        const context = QuadrantContext{
            .self = self,
            .settings = settings,
            .details = details,
            .frame = frame,
            .previous_frame = previous_frame,
        };
        self.quadrant_layout.draw(context, &.{
            .top_left = .{ .id = "front", .content = drawFrontView, .window_flags = imgui.ImGuiWindowFlags_NoMove },
            .top_right = .{ .id = "side", .content = drawSideView, .window_flags = imgui.ImGuiWindowFlags_NoMove },
            .bottom_left = .{ .id = "top", .content = drawTopView, .window_flags = imgui.ImGuiWindowFlags_NoMove },
            .bottom_right = .{ .id = "details", .content = drawDetails },
        });
    }

    pub fn draw3D(
        self: *const Self,
        shape_renderer: *rendering.Shapes,
        settings: *const model.Settings,
        frame: *const model.Frame,
        previous_frame: ?*const model.Frame,
    ) void {
        self.view.draw3D(shape_renderer, settings, frame, previous_frame);
    }

    fn drawFrontView(context: QuadrantContext) void {
        const frame = context.frame orelse return;
        context.self.view.draw(context.settings, frame, context.previous_frame, .front);
    }

    fn drawSideView(context: QuadrantContext) void {
        const frame = context.frame orelse return;
        context.self.view.draw(context.settings, frame, context.previous_frame, .side);
    }

    fn drawTopView(context: QuadrantContext) void {
        const frame = context.frame orelse return;
        context.self.view.draw(context.settings, frame, context.previous_frame, .top);
    }

    fn drawDetails(context: QuadrantContext) void {
        context.details.draw(&context.settings.details);
    }
};
