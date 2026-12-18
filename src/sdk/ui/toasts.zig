const std = @import("std");
const builtin = @import("builtin");
const imgui = @import("imgui");
const log = @import("../log/root.zig");
const math = @import("../math/root.zig");
const misc = @import("../misc/root.zig");
const ui = @import("root.zig");

pub const ToastType = union(enum) {
    default,
    info,
    success,
    warn,
    err,
    custom: imgui.ImVec4,

    const Self = @This();

    pub fn getColor(self: Self) imgui.ImVec4 {
        return switch (self) {
            .default => .{ .x = 1, .y = 1, .z = 1, .w = 1 },
            .info => .{ .x = 0, .y = 1, .z = 1, .w = 1 },
            .success => .{ .x = 0.5, .y = 1, .z = 0.5, .w = 1 },
            .warn => .{ .x = 1, .y = 1, .z = 0, .w = 1 },
            .err => .{ .x = 1, .y = 0.5, .z = 0.5, .w = 1 },
            .custom => |color| color,
        };
    }
};

const Toast = struct {
    message: [:0]const u8,
    color: imgui.ImVec4,
    duration: f32,
    life_time: f32,

    const Self = @This();

    pub fn getBufferRegion(self: *const Self) []const u8 {
        const message = self.message;
        return message[0..(message.len + 1)];
    }
};

pub const ToastsConfig = struct {
    buffer_size: usize = 2048,
    max_toasts: usize = 32,
    margin: f32 = 8.0,
    default_duration: f32 = 5.0,
    fly_in_time: f32 = 0.15,
    fly_out_time: f32 = 0.5,
};

pub fn Toasts(comptime config: ToastsConfig) type {
    return struct {
        var io_maybe: ?std.Io = null;
        var toasts = misc.CircularBuffer(config.max_toasts, Toast){};
        var buffer: [config.buffer_size]u8 = undefined;
        var mutex = std.Io.Mutex.init;

        pub fn setIo(io: std.Io) void {
            io_maybe = io;
        }

        const Print = *const fn (writer: *std.Io.Writer, args: *const anyopaque) std.Io.Writer.Error!void;

        pub fn send(toast_type: ToastType, duration: ?f32, comptime fmt: []const u8, args: anytype) void {
            const print = struct {
                fn call(writer: *std.Io.Writer, args_pointer: *const anyopaque) std.Io.Writer.Error!void {
                    const typed_args_pointer: *const @TypeOf(args) = @ptrCast(@alignCast(args_pointer));
                    return writer.print(fmt, typed_args_pointer.*);
                }
            }.call;
            sendOpaque(toast_type, duration, print, &args);
        }

        fn sendOpaque(toast_type: ToastType, duration: ?f32, print: Print, args: *const anyopaque) void {
            const io = io_maybe orelse return;
            mutex.lock(io) catch return;
            defer mutex.unlock(io);
            const last_toast = toasts.getLast() catch {
                addToast(&buffer, toast_type, duration, print, args) catch return;
                return;
            };
            const last_buffer_region = last_toast.getBufferRegion();
            const start_index = (&last_buffer_region[0] - &buffer[0]) + last_buffer_region.len;
            addToast(buffer[start_index..], toast_type, duration, print, args) catch {
                addToast(&buffer, toast_type, duration, print, args) catch return;
            };
        }

        fn addToast(
            write_region: []u8,
            toast_type: ToastType,
            duration: ?f32,
            print: Print,
            args: *const anyopaque,
        ) !void {
            const message = printMessage(write_region, print, args) catch |err| {
                clearBufferRegion(write_region);
                return err;
            };
            const toast = Toast{
                .message = message,
                .color = toast_type.getColor(),
                .duration = duration orelse config.default_duration,
                .life_time = 0.0,
            };
            clearBufferRegion(toast.getBufferRegion());
            _ = toasts.addToBack(toast);
        }

        fn printMessage(write_region: []u8, print: Print, args: *const anyopaque) ![:0]const u8 {
            var writer = std.Io.Writer.fixed(write_region);
            try print(&writer, args);
            try writer.writeByte(0);
            return write_region[0..(writer.end - 1) :0];
        }

        fn clearBufferRegion(region: []const u8) void {
            while (toasts.getFirst() catch null) |toast| {
                if (!math.doSlicesIntersect(u8, toast.getBufferRegion(), region)) {
                    break;
                }
                _ = toasts.removeFirst() catch unreachable;
            }
        }

        pub fn update(delta_time: f32) void {
            const io = io_maybe orelse return;
            mutex.lock(io) catch return;
            defer mutex.unlock(io);
            for (0..toasts.len) |index| {
                const toast = toasts.get(index) catch unreachable;
                toast.life_time += delta_time;
            }
            while (toasts.getFirst() catch null) |toast| {
                if (toast.life_time < toast.duration) {
                    break;
                }
                _ = toasts.removeFirst() catch unreachable;
            }
        }

        pub fn draw() void {
            const io = io_maybe orelse return;
            mutex.lock(io) catch return;
            defer mutex.unlock(io);
            const work_position = imgui.igGetMainViewport().*.WorkPos;
            var index: usize = 0;
            var current_y: f32 = work_position.y;
            for (0..toasts.len) |i| {
                const toast = toasts.get(i) catch unreachable;
                if (toast.life_time >= toast.duration) {
                    continue;
                }
                drawToast(toast, index, work_position.x, &current_y);
                index += 1;
            }
        }

        fn drawToast(toast: *const Toast, index: usize, left_x: f32, current_y: *f32) void {
            var window_name_buffer: [32]u8 = undefined;
            const window_name = std.mem.printSentinel(&window_name_buffer, "toast-{}", .{index}, 0) catch unreachable;
            const window_flags = imgui.ImGuiWindowFlags_AlwaysAutoResize |
                imgui.ImGuiWindowFlags_NoDecoration |
                imgui.ImGuiWindowFlags_NoInputs |
                imgui.ImGuiWindowFlags_NoSavedSettings |
                imgui.ImGuiWindowFlags_NoFocusOnAppearing;

            const text_size = imgui.igCalcTextSize(toast.message, null, false, -1.0);
            const window_size = imgui.ImVec2{
                .x = text_size.x + (2 * imgui.igGetStyle().*.WindowPadding.x),
                .y = text_size.y + (2 * imgui.igGetStyle().*.WindowPadding.y),
            };
            const min_x = left_x - (window_size.x + config.margin);
            const max_x = left_x + config.margin;
            const animation_factor = getToastAnimationFactor(toast);
            const window_position = imgui.ImVec2{
                .x = min_x + (animation_factor * (max_x - min_x)),
                .y = current_y.* + config.margin,
            };
            current_y.* = window_position.y + window_size.y;

            imgui.igPushStyleVar_Float(imgui.ImGuiStyleVar_WindowBorderSize, 0);
            defer imgui.igPopStyleVar(1);
            imgui.igSetNextWindowPos(window_position, imgui.ImGuiCond_Always, .{});
            imgui.igSetNextWindowSize(window_size, imgui.ImGuiCond_Always);
            _ = imgui.igBegin(window_name, null, window_flags);
            defer imgui.igEnd();

            drawColoredText(toast.color, toast.message);
        }

        fn getToastAnimationFactor(toast: *const Toast) f32 {
            if (toast.duration < config.fly_in_time + config.fly_out_time) {
                return 1.0;
            }
            if (toast.life_time < config.fly_in_time) {
                return toast.life_time / config.fly_in_time;
            }
            const remaining_life_time = toast.duration - toast.life_time;
            if (remaining_life_time < config.fly_out_time) {
                return remaining_life_time / config.fly_out_time;
            }
            return 1.0;
        }

        pub fn logFn(
            comptime level: std.log.Level,
            comptime scope: @EnumLiteral(),
            comptime format: []const u8,
            args: anytype,
        ) void {
            logMessage(&.fromParams(level, scope, format, &args));
        }

        pub fn logMessage(message: *const log.Message) void {
            const toast_type: ToastType = switch (message.level) {
                .err => .err,
                .warn => .warn,
                else => return,
            };
            sendOpaque(toast_type, null, message.print, message.args);
        }
    };
}

fn drawColoredText(color: imgui.ImVec4, text: [:0]const u8) void {
    if (builtin.is_test) {
        const pos = imgui.igGetCursorScreenPos();
        const size = imgui.igCalcTextSize(text, null, false, -1.0);
        const rect = imgui.ImRect{ .Min = pos, .Max = .{ .x = pos.x + size.x, .y = pos.y + size.y } };
        imgui.teItemAdd(imgui.igGetCurrentContext(), imgui.igGetID_Str(text), &rect, null);
    }
    imgui.igTextColored(color, "%s", text.ptr);
}

const testing = std.testing;

test "should render correct messages at correct time" {
    const toasts = Toasts(.{
        .buffer_size = 2048,
        .max_toasts = 32,
        .margin = 8.0,
        .default_duration = 5.0,
        .fly_in_time = 0.0,
        .fly_out_time = 0.0,
    });
    toasts.setIo(testing.io);
    const Test = struct {
        fn guiFunction(_: ui.TestContext) !void {
            toasts.draw();
        }

        fn testFunction(ctx: ui.TestContext) !void {
            toasts.send(.default, 1.0, "Message: {}", .{1});
            toasts.send(.info, null, "Message: {}", .{2});
            toasts.send(.success, 2.0, "Message: {}", .{3});
            toasts.send(.warn, 6.0, "Message: {}", .{4});
            toasts.send(.err, 3.0, "Message: {}", .{5});

            toasts.update(0.5); //t = 0.5
            ctx.yield(1);

            try ctx.expectItemExists("//toast-0/Message: 1");
            try ctx.expectItemExists("//toast-1/Message: 2");
            try ctx.expectItemExists("//toast-2/Message: 3");
            try ctx.expectItemExists("//toast-3/Message: 4");
            try ctx.expectItemExists("//toast-4/Message: 5");
            try ctx.expectItemNotExists("//toast-5");

            toasts.update(1.0); // t = 1.5
            ctx.yield(1);

            try ctx.expectItemExists("//toast-0/Message: 2");
            try ctx.expectItemExists("//toast-1/Message: 3");
            try ctx.expectItemExists("//toast-2/Message: 4");
            try ctx.expectItemExists("//toast-3/Message: 5");
            try ctx.expectItemNotExists("//toast-4");

            toasts.update(1.0); // t = 2.5
            ctx.yield(1);

            try ctx.expectItemExists("//toast-0/Message: 2");
            try ctx.expectItemExists("//toast-1/Message: 4");
            try ctx.expectItemExists("//toast-2/Message: 5");
            try ctx.expectItemNotExists("//toast-3");

            toasts.update(1.0); // t = 3.5
            toasts.send(.default, 0.5, "Message: {}", .{6}); // lasts until t = 4.0
            ctx.yield(1);

            try ctx.expectItemExists("//toast-0/Message: 2");
            try ctx.expectItemExists("//toast-1/Message: 4");
            try ctx.expectItemExists("//toast-2/Message: 6");
            try ctx.expectItemNotExists("//toast-3");

            toasts.update(1.0); // t = 4.5
            ctx.yield(1);

            try ctx.expectItemExists("//toast-0/Message: 2");
            try ctx.expectItemExists("//toast-1/Message: 4");
            try ctx.expectItemNotExists("//toast-2");

            toasts.update(1.0); // t = 5.5
            ctx.yield(1);

            try ctx.expectItemExists("//toast-0/Message: 4");
            try ctx.expectItemNotExists("//toast-1");

            toasts.update(1.0); // t = 6.5
            ctx.yield(1);

            try ctx.expectItemNotExists("//toast-0");
        }
    };
    const context = try ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should draw toasts below the main menu bar" {
    const toasts = Toasts(.{
        .buffer_size = 2048,
        .max_toasts = 32,
        .margin = 8.0,
        .default_duration = 5.0,
        .fly_in_time = 0.0,
        .fly_out_time = 0.0,
    });
    toasts.setIo(testing.io);
    const Test = struct {
        fn guiFunction(_: ui.TestContext) !void {
            if (imgui.igBeginMainMenuBar()) {
                imgui.igEndMainMenuBar();
            }
            toasts.draw();
        }

        fn testFunction(ctx: ui.TestContext) !void {
            toasts.send(.default, null, "Message.", .{});
            ctx.yield(2);
            const menu_bar = ctx.windowInfo("//##MainMenuBar", 0).RectFull;
            const toast = ctx.windowInfo("//toast-0", 0).RectFull;
            try testing.expectApproxEqAbs(menu_bar.Max.y + 8.0, toast.Min.y, 1);
            try testing.expectApproxEqAbs(menu_bar.Min.x + 8.0, toast.Min.x, 1);
        }
    };
    const context = try ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should discard earliest toasts when exceeding max toasts" {
    const toasts = Toasts(.{
        .buffer_size = 2048,
        .max_toasts = 2,
        .margin = 8.0,
        .default_duration = 5.0,
        .fly_in_time = 0.0,
        .fly_out_time = 0.0,
    });
    toasts.setIo(testing.io);
    const Test = struct {
        fn guiFunction(_: ui.TestContext) !void {
            toasts.draw();
        }

        fn testFunction(ctx: ui.TestContext) !void {
            toasts.send(.default, null, "Message: 1", .{});
            toasts.send(.default, null, "Message: 2", .{});
            ctx.yield(1);

            try ctx.expectItemExists("//toast-0/Message: 1");
            try ctx.expectItemExists("//toast-1/Message: 2");
            try ctx.expectItemNotExists("//toast-2");

            toasts.send(.default, null, "Message: 3", .{});
            ctx.yield(1);

            try ctx.expectItemExists("//toast-0/Message: 2");
            try ctx.expectItemExists("//toast-1/Message: 3");
            try ctx.expectItemNotExists("//toast-2");

            toasts.send(.default, null, "Message: 4", .{});
            ctx.yield(1);

            try ctx.expectItemExists("//toast-0/Message: 3");
            try ctx.expectItemExists("//toast-1/Message: 4");
            try ctx.expectItemNotExists("//toast-2");
        }
    };
    const context = try ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should discard earliest entries when exceeding buffer size" {
    const toasts = Toasts(.{
        .buffer_size = 22,
        .max_toasts = 32,
        .margin = 8.0,
        .default_duration = 5.0,
        .fly_in_time = 0.0,
        .fly_out_time = 0.0,
    });
    toasts.setIo(testing.io);
    const Test = struct {
        fn guiFunction(_: ui.TestContext) !void {
            toasts.draw();
        }

        fn testFunction(ctx: ui.TestContext) !void {
            toasts.send(.default, null, "Message: 1", .{});
            toasts.send(.default, null, "Message: 2", .{});
            ctx.yield(1);

            try ctx.expectItemExists("//toast-0/Message: 1");
            try ctx.expectItemExists("//toast-1/Message: 2");
            try ctx.expectItemNotExists("//toast-2");

            toasts.send(.default, null, "Message: 3", .{});
            ctx.yield(1);

            try ctx.expectItemExists("//toast-0/Message: 2");
            try ctx.expectItemExists("//toast-1/Message: 3");
            try ctx.expectItemNotExists("//toast-2");

            toasts.send(.default, null, "Message: 123", .{});
            ctx.yield(1);

            try ctx.expectItemExists("//toast-0/Message: 123");
            try ctx.expectItemNotExists("//toast-1");
        }
    };
    const context = try ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should discard all toasts when message is larger than the buffer" {
    const toasts = Toasts(.{
        .buffer_size = 12,
        .max_toasts = 32,
        .margin = 8.0,
        .default_duration = 5.0,
        .fly_in_time = 0.0,
        .fly_out_time = 0.0,
    });
    toasts.setIo(testing.io);
    const Test = struct {
        fn guiFunction(_: ui.TestContext) !void {
            toasts.draw();
        }

        fn testFunction(ctx: ui.TestContext) !void {
            toasts.send(.default, null, "Message: 1", .{});
            ctx.yield(1);

            try ctx.expectItemExists("//toast-0/Message: 1");
            try ctx.expectItemNotExists("//toast-1");

            toasts.send(.default, null, "Message: 123", .{});
            ctx.yield(1);

            try ctx.expectItemNotExists("//toast-0");
        }
    };
    const context = try ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}

test "should send toasts only for warning and error logs" {
    const toasts = Toasts(.{
        .buffer_size = 2048,
        .max_toasts = 32,
        .margin = 8.0,
        .default_duration = 1.0,
        .fly_in_time = 0.0,
        .fly_out_time = 0.0,
    });
    toasts.setIo(testing.io);
    const Test = struct {
        fn guiFunction(_: ui.TestContext) !void {
            toasts.draw();
        }

        fn testFunction(ctx: ui.TestContext) !void {
            toasts.logFn(.debug, std.log.default_log_scope, "Message: {}", .{1});
            toasts.logFn(.info, std.log.default_log_scope, "Message: {}", .{2});
            toasts.logFn(.warn, std.log.default_log_scope, "Message: {}", .{3});
            toasts.logFn(.err, std.log.default_log_scope, "Message: {}", .{4});
            ctx.yield(1);

            try ctx.expectItemExists("//toast-0/Message: 3");
            try ctx.expectItemExists("//toast-1/Message: 4");
            try ctx.expectItemNotExists("//toast-2");
        }
    };
    const context = try ui.getTestingContext();
    try context.runTest(.{}, Test.guiFunction, Test.testFunction);
}
