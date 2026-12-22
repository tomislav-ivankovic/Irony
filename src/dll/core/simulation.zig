const std = @import("std");
const model = @import("../model/root.zig");
const game = @import("../game/root.zig");

pub const Simulation = struct {
    mode: Mode = .realtime,
    speed: f32 = 0.5,
    advance: ?Advance = null,
    is_allowed: bool = false,

    const Self = @This();
    pub const Mode = enum {
        realtime,
        paused,
        speed,

        pub fn getName(self: @This()) [:0]const u8 {
            return switch (self) {
                .realtime => "Realtime",
                .paused => "Paused",
                .speed => "Speed",
            };
        }
    };
    pub const Advance = struct {
        total_frames: usize,
        frames_left: usize,
        owner: Owner,

        pub const Owner = enum {
            user,
            tool_assisted_input,
        };
    };

    pub fn setMode(self: *Self, mode: Mode) void {
        if (self.advance != null) {
            std.log.info("Cancelled advancing the simulation because the simulation mode changed.", .{});
            self.advance = null;
        }
        if (self.mode != mode) {
            std.log.info("Simulation mode changed to: {s}", .{mode.getName()});
        }
        self.mode = mode;
    }

    pub fn requestAdvance(self: *Self, frames: usize, owner: Advance.Owner) void {
        if (frames == 0) {
            return;
        }
        std.log.info("Advancing the simulation by {} frames. (owner: {t})", .{ frames, owner });
        self.advance = .{ .total_frames = frames, .frames_left = frames, .owner = owner };
    }

    pub fn update(self: *Self, source: ?model.Source, is_online: ?bool) void {
        self.updateIsAllowed(source, is_online);
    }

    pub fn beforeTick(
        self: *Self,
        source: ?model.Source,
        is_online: ?bool,
        is_tool_assisted_input_playing: bool,
        simulation_override: *game.SimulationOverride,
    ) void {
        self.updateIsAllowed(source, is_online);
        if (self.advance) |advance| {
            if (advance.owner == .tool_assisted_input and !is_tool_assisted_input_playing) {
                std.log.info("Cancelled advancing the simulation because tool assisted input stopped playing.", .{});
                self.advance = null;
            }
        }
        simulation_override.mode = self.getOverrideMode();
    }

    pub fn processFrame(self: *Self) void {
        const advance = if (self.advance) |*a| a else return;
        advance.frames_left -|= 1;
        if (advance.frames_left == 0) {
            std.log.info("Finished advancing the simulation.", .{});
            self.advance = null;
        }
    }

    fn getOverrideMode(self: *const Self) game.SimulationOverride.Mode {
        if (!self.is_allowed) {
            return .realtime;
        }
        if (self.advance) |advance| {
            return .{ .fast = .{ .max_ticks = advance.frames_left } };
        }
        return switch (self.mode) {
            .realtime => .realtime,
            .paused => .paused,
            .speed => .{ .speed = self.speed },
        };
    }

    fn updateIsAllowed(self: *Self, source: ?model.Source, is_online: ?bool) void {
        self.is_allowed = isAllowed(source, is_online);
        if (self.is_allowed) {
            return;
        }
        if (self.mode != .realtime or self.advance != null) {
            std.log.info("Simulation mode reset to realtime because simulation control is not allowed here.", .{});
        }
        self.mode = .realtime;
        self.advance = null;
    }

    fn isAllowed(source_maybe: ?model.Source, is_online: ?bool) bool {
        const source = source_maybe orelse return false;
        return switch (source) {
            .practice, .replay_playback => true,
            .live_game => is_online == false,
            .replay_loading => false,
        };
    }
};

const testing = std.testing;

test "should set override mode to the selected mode" {
    var simulation = Simulation{};
    var override = game.SimulationOverride{};

    simulation.setMode(.paused);
    simulation.beforeTick(.practice, false, false, &override);
    try testing.expectEqual(game.SimulationOverride.Mode.paused, override.mode);

    simulation.speed = 2;
    simulation.setMode(.speed);
    simulation.beforeTick(.practice, false, false, &override);
    try testing.expectEqual(game.SimulationOverride.Mode{ .speed = 2 }, override.mode);

    simulation.setMode(.realtime);
    simulation.beforeTick(.replay_playback, false, false, &override);
    try testing.expectEqual(game.SimulationOverride.Mode.realtime, override.mode);
}

test "should simulate fast the requested number of frames and then return to the selected mode" {
    var simulation = Simulation{};
    var override = game.SimulationOverride{};

    simulation.setMode(.paused);
    simulation.requestAdvance(3, .user);
    simulation.beforeTick(.practice, false, false, &override);
    try testing.expectEqual(game.SimulationOverride.Mode{ .fast = .{ .max_ticks = 3 } }, override.mode);
    simulation.processFrame();
    simulation.beforeTick(.practice, false, false, &override);
    try testing.expectEqual(game.SimulationOverride.Mode{ .fast = .{ .max_ticks = 2 } }, override.mode);
    simulation.processFrame();
    simulation.beforeTick(.practice, false, false, &override);
    try testing.expectEqual(game.SimulationOverride.Mode{ .fast = .{ .max_ticks = 1 } }, override.mode);
    simulation.processFrame();
    simulation.beforeTick(.practice, false, false, &override);
    try testing.expectEqual(game.SimulationOverride.Mode.paused, override.mode);
    try testing.expectEqual(null, simulation.advance);
    try testing.expectEqual(.paused, simulation.mode);
}

test "should not advance when zero frames are requested" {
    var simulation = Simulation{};
    simulation.requestAdvance(0, .user);
    try testing.expectEqual(null, simulation.advance);
}

test "should cancel advancing when the mode changes" {
    var simulation = Simulation{};
    var override = game.SimulationOverride{};

    simulation.requestAdvance(10, .user);
    simulation.setMode(.speed);
    simulation.beforeTick(.practice, false, false, &override);
    try testing.expectEqual(null, simulation.advance);
    try testing.expectEqual(game.SimulationOverride.Mode{ .speed = simulation.speed }, override.mode);
}

test "should cancel advancing owned by tool assisted input only when it stops playing" {
    var simulation = Simulation{};
    var override = game.SimulationOverride{};

    simulation.requestAdvance(10, .tool_assisted_input);
    simulation.beforeTick(.practice, false, true, &override);
    try testing.expectEqual(
        Simulation.Advance{
            .total_frames = 10,
            .frames_left = 10,
            .owner = .tool_assisted_input,
        },
        simulation.advance,
    );
    simulation.beforeTick(.practice, false, false, &override);
    try testing.expectEqual(null, simulation.advance);
    try testing.expectEqual(game.SimulationOverride.Mode.realtime, override.mode);

    simulation.requestAdvance(10, .user);
    simulation.beforeTick(.practice, false, false, &override);
    try testing.expectEqual(
        Simulation.Advance{ .total_frames = 10, .frames_left = 10, .owner = .user },
        simulation.advance,
    );
}

test "should not count frames when not advancing" {
    var simulation = Simulation{};
    simulation.processFrame();
    try testing.expectEqual(null, simulation.advance);
}

test "should reset to realtime and simulate in realtime when not allowed" {
    var simulation = Simulation{};
    var override = game.SimulationOverride{};

    simulation.setMode(.paused);
    simulation.requestAdvance(10, .user);
    simulation.beforeTick(.live_game, true, false, &override);
    try testing.expectEqual(false, simulation.is_allowed);
    try testing.expectEqual(.realtime, simulation.mode);
    try testing.expectEqual(null, simulation.advance);
    try testing.expectEqual(game.SimulationOverride.Mode.realtime, override.mode);

    simulation.setMode(.paused);
    simulation.beforeTick(.live_game, null, false, &override);
    try testing.expectEqual(false, simulation.is_allowed);
    try testing.expectEqual(.realtime, simulation.mode);

    simulation.setMode(.paused);
    simulation.update(null, false);
    try testing.expectEqual(false, simulation.is_allowed);
    try testing.expectEqual(.realtime, simulation.mode);

    simulation.update(.practice, false);
    try testing.expectEqual(true, simulation.is_allowed);
}

test "should allow simulation control in an offline live game" {
    var simulation = Simulation{};
    var override = game.SimulationOverride{};

    simulation.setMode(.paused);
    simulation.beforeTick(.live_game, false, false, &override);
    try testing.expectEqual(true, simulation.is_allowed);
    try testing.expectEqual(game.SimulationOverride.Mode.paused, override.mode);
}
