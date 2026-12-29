const std = @import("std");
const sdk = @import("../../sdk/root.zig");

pub const Input = packed struct(u13) {
    forward: bool = false,
    back: bool = false,
    up: bool = false,
    down: bool = false,
    _removed_left: bool = false,
    _removed_right: bool = false,
    button_1: bool = false,
    button_2: bool = false,
    button_3: bool = false,
    button_4: bool = false,
    special_style: bool = false,
    rage: bool = false,
    heat: bool = false,

    const Self = @This();
    const SelfWithoutFunctions = @Struct(
        .@"packed",
        @typeInfo(Self).@"struct".backing_integer,
        @typeInfo(Self).@"struct".field_names,
        @typeInfo(Self).@"struct".field_types,
        @typeInfo(Self).@"struct".field_attrs,
    );
    const Notation = sdk.misc.BoundedString(max_notation_len);
    const max_notation_len: usize = 32;
    const notation_characters = "fFbBuUdD1234sSrRhH+ \t\n\r";
    const notation_pattern: []const u8 = block: {
        var pattern: []const u8 = "^[";
        for (notation_characters) |character| {
            pattern = pattern ++ switch (character) {
                '\t' => "\\t",
                '\n' => "\\n",
                '\r' => "\\r",
                else => &[_]u8{character},
            };
        }
        break :block pattern ++ "]*$";
    };
    const notation_description: []const u8 =
        "Input in Tekken notation: directions u, d, f and b, which combine like df, " ++
        "followed by buttons 1, 2, 3, 4, SS (special style), R (rage) and H (heat), which are joined with +. " ++
        "For example: df1+2. An empty string is no input.";

    pub fn clean(self: Self) Self {
        var cleaned = self;
        if (cleaned.forward and cleaned.back) {
            cleaned.forward = false;
            cleaned.back = false;
        }
        if (cleaned.up and cleaned.down) {
            cleaned.up = false;
            cleaned.down = false;
        }
        return cleaned;
    }

    pub fn sanitize(self: *Self) void {
        self._removed_left = false;
        self._removed_right = false;
    }

    pub fn parse(string: []const u8) Self {
        var self = Self{};
        var iterator = (std.unicode.Utf8View{ .bytes = string }).iterator();
        while (iterator.nextCodepointSlice()) |codepoint| {
            if (codepoint.len != 1) {
                continue;
            }
            switch (codepoint[0]) {
                'f', 'F' => self.forward = true,
                'b', 'B' => self.back = true,
                'u', 'U' => self.up = true,
                'd', 'D' => self.down = true,
                '1' => self.button_1 = true,
                '2' => self.button_2 = true,
                '3' => self.button_3 = true,
                '4' => self.button_4 = true,
                's', 'S' => self.special_style = true,
                'r', 'R' => self.rage = true,
                'h', 'H' => self.heat = true,
                else => {},
            }
        }
        return self.clean();
    }

    pub fn parseStrict(string: []const u8) !Self {
        for (string) |character| {
            if (std.mem.findScalar(u8, notation_characters, character) == null) {
                sdk.misc.error_context.new("Invalid character in input notation \"{s}\": {c}", .{ string, character });
                return error.InvalidInputNotation;
            }
        }
        return parse(string);
    }

    pub fn format(self: Self, writer: *std.Io.Writer) std.Io.Writer.Error!void {
        if (self.up and !self.down) {
            try writer.writeByte('u');
        }
        if (self.down and !self.up) {
            try writer.writeByte('d');
        }
        if (self.forward and !self.back) {
            try writer.writeByte('f');
        }
        if (self.back and !self.forward) {
            try writer.writeByte('b');
        }
        var is_first = true;
        if (self.button_1) {
            if (!is_first) {
                try writer.writeByte('+');
            }
            try writer.writeByte('1');
            is_first = false;
        }
        if (self.button_2) {
            if (!is_first) {
                try writer.writeByte('+');
            }
            try writer.writeByte('2');
            is_first = false;
        }
        if (self.button_3) {
            if (!is_first) {
                try writer.writeByte('+');
            }
            try writer.writeByte('3');
            is_first = false;
        }
        if (self.button_4) {
            if (!is_first) {
                try writer.writeByte('+');
            }
            try writer.writeByte('4');
            is_first = false;
        }
        if (self.special_style) {
            if (!is_first) {
                try writer.writeByte('+');
            }
            try writer.writeAll("SS");
            is_first = false;
        }
        if (self.rage) {
            if (!is_first) {
                try writer.writeByte('+');
            }
            try writer.writeByte('R');
            is_first = false;
        }
        if (self.heat) {
            if (!is_first) {
                try writer.writeByte('+');
            }
            try writer.writeByte('H');
            is_first = false;
        }
    }

    pub fn writeJson(self: *const Self, writer: *std.Io.Writer, whitespace: *const sdk.io.JsonWhitespace) !void {
        var buffer: [max_notation_len]u8 = undefined;
        var notation_writer = std.Io.Writer.fixed(&buffer);
        self.format(&notation_writer) catch |err| {
            sdk.misc.error_context.new("Failed to format input notation.", .{});
            return err;
        };
        const notation: []const u8 = notation_writer.buffered();
        sdk.io.writeJsonValueInner([]const u8, &notation, writer, whitespace, null) catch |err| {
            sdk.misc.error_context.append("Failed to write input notation.", .{});
            return err;
        };
    }

    pub fn readJson(
        self: *Self,
        reader: *std.json.Reader,
        allocator: std.mem.Allocator,
        default: ?*const Self,
        options: *const sdk.io.JsonReadOptions,
    ) !void {
        _ = default;
        const token_type = reader.peekNextTokenType() catch |err| {
            sdk.misc.error_context.new("Failed to peek input token type.", .{});
            return err;
        };
        switch (token_type) {
            .string => {
                var notation: Notation = undefined;
                sdk.io.readJsonValueInner(Notation, reader, allocator, &notation, null, options) catch |err| {
                    sdk.misc.error_context.append("Failed to read input notation.", .{});
                    return err;
                };
                self.* = parseStrict(notation.asSlice()) catch |err| {
                    sdk.misc.error_context.append("Failed to parse input notation.", .{});
                    return err;
                };
            },
            .object_begin => {
                var without_functions: SelfWithoutFunctions = undefined;
                sdk.io.readJsonValueInner(SelfWithoutFunctions, reader, allocator, &without_functions, &.{}, options) catch |err| {
                    sdk.misc.error_context.append("Failed to read input flags.", .{});
                    return err;
                };
                self.* = @bitCast(without_functions);
            },
            else => {
                sdk.misc.error_context.new("Expected input notation string but got: {s}", .{@tagName(token_type)});
                return error.UnexpectedToken;
            },
        }
    }

    pub fn writeJsonSchema(
        writer: *std.Io.Writer,
        whitespace: *const sdk.io.JsonWhitespace,
        options: *const sdk.io.JsonSchemaOptions,
    ) !void {
        _ = options;
        const indented_whitespace = whitespace.indented();
        writer.writeByte('{') catch |err| {
            sdk.misc.error_context.new("Failed to write schema begin token.", .{});
            return err;
        };
        const string_type: []const u8 = "string";
        writeSchemaKeyword(writer, &indented_whitespace, "type", []const u8, &string_type, .not_last) catch |err| {
            sdk.misc.error_context.append("Failed to write type keyword.", .{});
            return err;
        };
        writeSchemaKeyword(writer, &indented_whitespace, "maxLength", usize, &max_notation_len, .not_last) catch |err| {
            sdk.misc.error_context.append("Failed to write max length keyword.", .{});
            return err;
        };
        writeSchemaKeyword(writer, &indented_whitespace, "pattern", []const u8, &notation_pattern, .not_last) catch |err| {
            sdk.misc.error_context.append("Failed to write pattern keyword.", .{});
            return err;
        };
        writeSchemaKeyword(writer, &indented_whitespace, "description", []const u8, &notation_description, .last) catch |err| {
            sdk.misc.error_context.append("Failed to write description keyword.", .{});
            return err;
        };
        whitespace.write(writer) catch |err| {
            sdk.misc.error_context.append("Failed to write schema end token whitespace.", .{});
            return err;
        };
        writer.writeByte('}') catch |err| {
            sdk.misc.error_context.new("Failed to write schema end token.", .{});
            return err;
        };
    }

    fn writeSchemaKeyword(
        writer: *std.Io.Writer,
        whitespace: *const sdk.io.JsonWhitespace,
        comptime name: []const u8,
        comptime Value: type,
        value: *const Value,
        position: enum { not_last, last },
    ) !void {
        whitespace.write(writer) catch |err| {
            sdk.misc.error_context.append("Failed to write keyword whitespace.", .{});
            return err;
        };
        writer.writeAll("\"" ++ name ++ "\":") catch |err| {
            sdk.misc.error_context.new("Failed to write keyword name.", .{});
            return err;
        };
        whitespace.writeSpace(writer) catch |err| {
            sdk.misc.error_context.append("Failed to write keyword value whitespace.", .{});
            return err;
        };
        sdk.io.writeJsonValueInner(Value, value, writer, whitespace, null) catch |err| {
            sdk.misc.error_context.append("Failed to write keyword value.", .{});
            return err;
        };
        if (position == .not_last) {
            writer.writeByte(',') catch |err| {
                sdk.misc.error_context.new("Failed to write keyword separator.", .{});
                return err;
            };
        }
    }
};

const testing = std.testing;

test "clean should remove simultaneous opposite directional inputs" {
    try testing.expectEqual(
        Input{ .forward = true, .button_1 = true },
        (Input{ .up = true, .down = true, .forward = true, .button_1 = true }).clean(),
    );
    try testing.expectEqual(
        Input{ .up = true, .button_2 = true },
        (Input{ .up = true, .forward = true, .back = true, .button_2 = true }).clean(),
    );
}

test "sanitize should clear the removed screen directions of old recordings" {
    var input = Input{ .forward = true, ._removed_left = true, ._removed_right = true, .button_1 = true };
    input.sanitize();
    try testing.expectEqual(Input{ .forward = true, .button_1 = true }, input);
}

test "parse should return correct value" {
    try testing.expectEqual(
        Input{ .down = true, .back = true, .button_1 = true, .button_2 = true },
        Input.parse("db1+2"),
    );
    try testing.expectEqual(
        Input{ .up = true, .forward = true, .button_3 = true, .button_4 = true },
        Input.parse("uf3+4"),
    );
    try testing.expectEqual(
        Input{ .special_style = true, .heat = true, .rage = true },
        Input.parse("SS+H+R"),
    );
    try testing.expectEqual(
        Input{ .down = true, .back = true, .button_1 = true, .button_2 = true, .special_style = true },
        Input.parse(".d B,12-s\n"),
    );
}

test "should format correctly" {
    const input_1 = Input{ .down = true, .back = true, .button_1 = true, .button_2 = true };
    const input_2 = Input{ .up = true, .forward = true, .button_3 = true, .button_4 = true };
    const input_3 = Input{ .special_style = true, .heat = true, .rage = true };
    const string = try testing.allocator.print("{f}, {f}, {f}", .{ input_1, input_2, input_3 });
    defer testing.allocator.free(string);
    try testing.expectEqualStrings("db1+2, uf3+4, SS+R+H", string);
}

test "parseStrict should parse notation with whitespace and fail on characters that are not part of it" {
    try testing.expectEqual(
        Input{ .down = true, .forward = true, .button_1 = true, .button_2 = true },
        try Input.parseStrict("df+1+2"),
    );
    try testing.expectEqual(
        Input{ .down = true, .forward = true, .button_1 = true, .button_2 = true },
        try Input.parseStrict(" df + 1\t+2\r\n"),
    );
    try testing.expectEqual(Input{}, try Input.parseStrict(""));
    defer sdk.misc.error_context.clear();
    try testing.expectError(error.InvalidInputNotation, Input.parseStrict("df+x"));
    const message = try testing.allocator.print("{f}", .{sdk.misc.error_context});
    defer testing.allocator.free(message);
    try testing.expectEqualStrings("1) Invalid character in input notation \"df+x\": x\n", message);
}

test "writeJson should write the input as notation" {
    const Value = struct { a: Input, b: Input };
    const value = Value{
        .a = .{ .down = true, .back = true, .button_1 = true, .button_2 = true },
        .b = .{},
    };
    var buffer: [128]u8 = undefined;
    var writer = std.Io.Writer.fixed(&buffer);
    try sdk.io.writeJsonValue(Value, &value, &writer, &.{ .new_line = .{} }, null);
    try testing.expectEqualStrings(
        \\{
        \\  "a": "db1+2",
        \\  "b": ""
        \\}
    , writer.buffered());
}

test "readJson should read notation and the old object of flags without the screen directions" {
    const Value = struct { a: Input, b: Input };
    var reader = std.Io.Reader.fixed(
        \\{
        \\  "a": "uf+3+4",
        \\  "b": {
        \\    "forward": true,
        \\    "back": false,
        \\    "up": false,
        \\    "down": false,
        \\    "left": false,
        \\    "right": true,
        \\    "button_1": true,
        \\    "button_2": false,
        \\    "button_3": false,
        \\    "button_4": false,
        \\    "special_style": false,
        \\    "rage": false,
        \\    "heat": true
        \\  }
        \\}
    );
    try testing.expectEqual(Value{
        .a = .{ .up = true, .forward = true, .button_3 = true, .button_4 = true },
        .b = .{ .forward = true, .button_1 = true, .heat = true },
    }, try sdk.io.readJsonValue(Value, &reader, null, &.strict));
}

test "readJson should fail on invalid notation" {
    var reader = std.Io.Reader.fixed("\"df+x\"");
    defer sdk.misc.error_context.clear();
    try testing.expectError(error.InvalidInputNotation, sdk.io.readJsonValue(Input, &reader, null, &.strict));
}

test "writeJsonSchema should describe the input as a notation string" {
    var buffer: [512]u8 = undefined;
    var writer = std.Io.Writer.fixed(&buffer);
    try sdk.io.writeJsonSchema(Input, &writer, &.{ .new_line = .{} }, &.output);
    try testing.expectEqualStrings(
        \\{
        \\  "type": "string",
        \\  "maxLength": 32,
        \\  "pattern": "^[fFbBuUdD1234sSrRhH+ \\t\\n\\r]*$",
        \\  "description": "Input in Tekken notation: directions u, d, f and b, which combine like df, followed by buttons 1, 2, 3, 4, SS (special style), R (rage) and H (heat), which are joined with +. For example: df1+2. An empty string is no input."
        \\}
    , writer.buffered());
}
