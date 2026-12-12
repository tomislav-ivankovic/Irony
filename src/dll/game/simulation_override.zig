const std = @import("std");

pub const SimulationOverride = struct {
    mode: Mode = .realtime,
    frame_time_target: u64 = default_frame_time_target,
    frame_number: std.atomic.Value(u64) = .init(0),
    last_frame_number: u64 = 0,
    deadline: ?std.Io.Timestamp = null,
    last_end: ?std.Io.Timestamp = null,
    speed_progress: f32 = 0,

    const Self = @This();
    pub const Mode = union(enum) {
        realtime: void,
        paused: void,
        speed: f32,
        fast: Fast,

        pub const Fast = struct {
            max_ticks: usize,
        };
    };
    pub const Decision = enum {
        dont_tick,
        tick,
        last_tick,
    };
    pub const default_frame_time_target = std.time.ns_per_s / 10;
    const max_rest_of_frame = std.time.ns_per_s;

    pub fn markNewFrame(self: *Self) void {
        _ = self.frame_number.fetchAdd(1, .monotonic);
    }

    pub fn begin(self: *Self, now: std.Io.Timestamp) Ticks {
        const frame_number = self.frame_number.load(.monotonic);
        if (frame_number != self.last_frame_number) {
            self.last_frame_number = frame_number;
            self.deadline = .{ .nanoseconds = now.nanoseconds + self.getBudget(now) };
        }
        if (self.mode != .speed) {
            self.speed_progress = 0;
        }
        return .{ .override = self };
    }

    fn getBudget(self: *const Self, now: std.Io.Timestamp) u64 {
        const rest_of_frame = if (self.last_end) |last_end| block: {
            const nanoseconds = now.nanoseconds - last_end.nanoseconds;
            if (nanoseconds < 0 or nanoseconds > max_rest_of_frame) {
                break :block self.frame_time_target / 2;
            }
            break :block @as(u64, @intCast(nanoseconds));
        } else self.frame_time_target / 2;
        return self.frame_time_target -| rest_of_frame;
    }

    pub const Ticks = struct {
        override: *Self,
        ticks_run: usize = 0,
        speed_ticks: ?usize = null,

        pub fn next(self: *Ticks, now: std.Io.Timestamp) Decision {
            switch (self.override.mode) {
                .realtime => return self.decide(self.ticks_run == 0, true),
                .paused => return .dont_tick,
                .speed => |speed| {
                    const speed_ticks = self.getSpeedTicks(speed);
                    const is_last = self.ticks_run + 1 >= speed_ticks or !self.isBeforeDeadline(now);
                    return self.decide(self.ticks_run < speed_ticks, is_last);
                },
                .fast => |fast| {
                    const is_last = fast.max_ticks <= 1 or !self.isBeforeDeadline(now);
                    return self.decide(fast.max_ticks > 0, is_last);
                },
            }
        }

        pub fn end(self: *const Ticks, now: std.Io.Timestamp) void {
            self.override.last_end = now;
        }

        fn decide(self: *Ticks, should_tick: bool, is_last: bool) Decision {
            if (!should_tick) {
                return .dont_tick;
            }
            self.ticks_run += 1;
            return switch (is_last) {
                false => .tick,
                true => .last_tick,
            };
        }

        fn getSpeedTicks(self: *Ticks, speed: f32) usize {
            if (self.speed_ticks) |speed_ticks| {
                return speed_ticks;
            }
            self.override.speed_progress += @max(speed, 0);
            const speed_ticks = @floor(self.override.speed_progress);
            self.override.speed_progress -= speed_ticks;
            self.speed_ticks = @intFromFloat(speed_ticks);
            return self.speed_ticks.?;
        }

        fn isBeforeDeadline(self: *const Ticks, now: std.Io.Timestamp) bool {
            const deadline = self.override.deadline orelse return false;
            return now.nanoseconds < deadline.nanoseconds;
        }
    };
};

const testing = std.testing;

fn timestamp(nanoseconds: i96) std.Io.Timestamp {
    return .{ .nanoseconds = nanoseconds };
}

test "should run exactly one tick per call in realtime mode" {
    var override = SimulationOverride{ .mode = .realtime, .frame_time_target = 100 };
    override.markNewFrame();
    var ticks = override.begin(timestamp(1000));
    try testing.expectEqual(SimulationOverride.Decision.last_tick, ticks.next(timestamp(1000)));
    try testing.expectEqual(SimulationOverride.Decision.dont_tick, ticks.next(timestamp(1001)));
}

test "should run no ticks in paused mode" {
    var override = SimulationOverride{ .mode = .paused, .frame_time_target = 100 };
    override.markNewFrame();
    var ticks = override.begin(timestamp(1000));
    try testing.expectEqual(SimulationOverride.Decision.dont_tick, ticks.next(timestamp(1000)));
}

test "should simulate fast until the deadline of half the frame time when there is no previous call" {
    var override = SimulationOverride{ .mode = .{ .fast = .{ .max_ticks = 100 } }, .frame_time_target = 100 };
    override.markNewFrame();
    var ticks = override.begin(timestamp(1000));
    try testing.expectEqual(SimulationOverride.Decision.tick, ticks.next(timestamp(1000)));
    try testing.expectEqual(SimulationOverride.Decision.tick, ticks.next(timestamp(1049)));
    try testing.expectEqual(SimulationOverride.Decision.last_tick, ticks.next(timestamp(1050)));
}

test "should subtract the rest of the frame from the frame time when simulating fast" {
    var override = SimulationOverride{ .mode = .{ .fast = .{ .max_ticks = 100 } }, .frame_time_target = 100 };
    override.markNewFrame();
    var ticks = override.begin(timestamp(1000));
    ticks.end(timestamp(1050));
    override.markNewFrame();
    ticks = override.begin(timestamp(1080));
    try testing.expectEqual(SimulationOverride.Decision.tick, ticks.next(timestamp(1080)));
    try testing.expectEqual(SimulationOverride.Decision.tick, ticks.next(timestamp(1149)));
    try testing.expectEqual(SimulationOverride.Decision.last_tick, ticks.next(timestamp(1150)));
}

test "should run a single tick when the rest of the frame is longer than the frame time" {
    var override = SimulationOverride{ .mode = .{ .fast = .{ .max_ticks = 100 } }, .frame_time_target = 100 };
    override.markNewFrame();
    var ticks = override.begin(timestamp(1000));
    ticks.end(timestamp(1050));
    override.markNewFrame();
    ticks = override.begin(timestamp(1200));
    try testing.expectEqual(SimulationOverride.Decision.last_tick, ticks.next(timestamp(1200)));
}

test "should use half the frame time as the rest of the frame when the previous call ended too long ago" {
    var override = SimulationOverride{ .mode = .{ .fast = .{ .max_ticks = 100 } }, .frame_time_target = 100 };
    override.markNewFrame();
    var ticks = override.begin(timestamp(1000));
    ticks.end(timestamp(1050));
    override.markNewFrame();
    const now = 1050 + 2 * std.time.ns_per_s;
    ticks = override.begin(timestamp(now));
    try testing.expectEqual(SimulationOverride.Decision.tick, ticks.next(timestamp(now + 49)));
    try testing.expectEqual(SimulationOverride.Decision.last_tick, ticks.next(timestamp(now + 50)));
}

test "should share the deadline between calls inside the same frame" {
    var override = SimulationOverride{ .mode = .{ .fast = .{ .max_ticks = 100 } }, .frame_time_target = 100 };
    override.markNewFrame();
    var ticks = override.begin(timestamp(1000));
    ticks.end(timestamp(1060));
    ticks = override.begin(timestamp(1060));
    try testing.expectEqual(SimulationOverride.Decision.last_tick, ticks.next(timestamp(1060)));
}

test "should run a single tick when simulating fast before the first frame" {
    var override = SimulationOverride{ .mode = .{ .fast = .{ .max_ticks = 100 } }, .frame_time_target = 100 };
    var ticks = override.begin(timestamp(1000));
    try testing.expectEqual(SimulationOverride.Decision.last_tick, ticks.next(timestamp(1000)));
}

test "should not run more ticks than the fast mode allows" {
    var override = SimulationOverride{ .mode = .{ .fast = .{ .max_ticks = 2 } }, .frame_time_target = 100 };
    override.markNewFrame();
    var ticks = override.begin(timestamp(1000));
    try testing.expectEqual(SimulationOverride.Decision.tick, ticks.next(timestamp(1000)));
    override.mode = .{ .fast = .{ .max_ticks = 1 } };
    try testing.expectEqual(SimulationOverride.Decision.last_tick, ticks.next(timestamp(1001)));

    override.mode = .{ .fast = .{ .max_ticks = 0 } };
    ticks = override.begin(timestamp(1002));
    try testing.expectEqual(SimulationOverride.Decision.dont_tick, ticks.next(timestamp(1002)));
}

test "should stop running ticks when the mode changes to paused between ticks" {
    var override = SimulationOverride{ .mode = .{ .fast = .{ .max_ticks = 100 } }, .frame_time_target = 100 };
    override.markNewFrame();
    var ticks = override.begin(timestamp(1000));
    try testing.expectEqual(SimulationOverride.Decision.tick, ticks.next(timestamp(1000)));
    override.mode = .paused;
    try testing.expectEqual(SimulationOverride.Decision.dont_tick, ticks.next(timestamp(1001)));
}

test "should run ticks at the specified speed" {
    var override = SimulationOverride{ .mode = .{ .speed = 0.5 }, .frame_time_target = 100 };
    override.markNewFrame();

    var ticks = override.begin(timestamp(1000));
    try testing.expectEqual(SimulationOverride.Decision.dont_tick, ticks.next(timestamp(1000)));
    ticks = override.begin(timestamp(1001));
    try testing.expectEqual(SimulationOverride.Decision.last_tick, ticks.next(timestamp(1001)));
    try testing.expectEqual(SimulationOverride.Decision.dont_tick, ticks.next(timestamp(1002)));

    override.mode = .{ .speed = 2 };
    ticks = override.begin(timestamp(1003));
    try testing.expectEqual(SimulationOverride.Decision.tick, ticks.next(timestamp(1003)));
    try testing.expectEqual(SimulationOverride.Decision.last_tick, ticks.next(timestamp(1004)));
    try testing.expectEqual(SimulationOverride.Decision.dont_tick, ticks.next(timestamp(1005)));

    override.mode = .{ .speed = 1.5 };
    ticks = override.begin(timestamp(1006));
    try testing.expectEqual(SimulationOverride.Decision.last_tick, ticks.next(timestamp(1006)));
    try testing.expectEqual(SimulationOverride.Decision.dont_tick, ticks.next(timestamp(1007)));
    ticks = override.begin(timestamp(1008));
    try testing.expectEqual(SimulationOverride.Decision.tick, ticks.next(timestamp(1008)));
    try testing.expectEqual(SimulationOverride.Decision.last_tick, ticks.next(timestamp(1009)));
    try testing.expectEqual(SimulationOverride.Decision.dont_tick, ticks.next(timestamp(1010)));
}

test "should not run additional speed ticks after the deadline" {
    var override = SimulationOverride{ .mode = .{ .speed = 4 }, .frame_time_target = 100 };
    override.markNewFrame();
    var ticks = override.begin(timestamp(1000));
    try testing.expectEqual(SimulationOverride.Decision.tick, ticks.next(timestamp(1000)));
    try testing.expectEqual(SimulationOverride.Decision.last_tick, ticks.next(timestamp(1050)));
}

test "should forget the speed progress when the mode is not speed" {
    var override = SimulationOverride{ .mode = .{ .speed = 0.5 }, .frame_time_target = 100 };
    override.markNewFrame();
    var ticks = override.begin(timestamp(1000));
    try testing.expectEqual(SimulationOverride.Decision.dont_tick, ticks.next(timestamp(1000)));
    override.mode = .realtime;
    ticks = override.begin(timestamp(1001));
    _ = ticks.next(timestamp(1001));
    override.mode = .{ .speed = 0.5 };
    ticks = override.begin(timestamp(1002));
    try testing.expectEqual(SimulationOverride.Decision.dont_tick, ticks.next(timestamp(1002)));
}
