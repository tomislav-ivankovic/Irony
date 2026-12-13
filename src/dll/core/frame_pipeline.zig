const build_info = @import("build_info");
const core = @import("../core/root.zig");
const game = @import("../game/root.zig");
const model = @import("../model/root.zig");

pub const FramePipeline = struct {
    capturer: game.Capturer(build_info.game) = .{},
    throw_escape_detector: core.ThrowEscapeDetector(.{
        .one_plus_two_mode = switch (build_info.game) {
            .t7 => .strict,
            .t8 => .forgiving,
        },
    }) = .{},
    hit_detector: core.HitDetector = .{},
    move_detector: core.MoveDetector = .{},
    move_measurer: core.MoveMeasurer = .{},

    const Self = @This();

    pub fn captureFrame(self: *Self, game_memory: *const game.Memory(build_info.game)) model.Frame {
        var frame = self.capturer.captureFrame(game_memory);
        self.throw_escape_detector.detect(&frame);
        self.hit_detector.detect(&frame);
        self.move_detector.detect(&frame);
        self.move_measurer.measure(&frame);
        return frame;
    }
};
