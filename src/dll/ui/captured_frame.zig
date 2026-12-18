const std = @import("std");
const builtin = @import("builtin");
const imgui = @import("imgui");
const sdk = @import("../../sdk/root.zig");
const model = @import("../model/root.zig");

pub fn drawCapturedFrame(frame: ?*const model.Frame) void {
    if (frame) |f| {
        inline for (@typeInfo(model.Frame).@"struct".field_names) |field_name| {
            sdk.ui.drawData(field_name, &@field(f, field_name));
        }
    } else {
        imgui.igText("No frame captured.");
        if (builtin.is_test) {
            const rect = imgui.ImRect{
                .Min = imgui.igGetItemRectMin(),
                .Max = imgui.igGetItemRectMax(),
            };
            imgui.teItemAdd(imgui.igGetCurrentContext(), imgui.igGetID_Str("No frame captured."), &rect, null);
        }
    }
}

const testing = std.testing;

test "should draw no frame captured when frame is null" {
    const Test = struct {
        fn guiFunction(_: sdk.ui.TestContext) !void {
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            drawCapturedFrame(null);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("Window");
            try ctx.expectItemExists("No frame captured.");
        }
    };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should draw frame struct fields when frame is not null" {
    const Test = struct {
        const frame = model.Frame{};

        fn guiFunction(_: sdk.ui.TestContext) !void {
            _ = imgui.igBegin("Window", null, 0);
            defer imgui.igEnd();
            drawCapturedFrame(&frame);
        }

        fn testFunction(ctx: sdk.ui.TestContext) !void {
            ctx.setRef("Window");
            for (@typeInfo(model.Frame).@"struct".field_names) |field_name| {
                try ctx.expectItemExists(field_name);
            }
        }
    };
    const context = try sdk.ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}
