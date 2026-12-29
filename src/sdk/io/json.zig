const std = @import("std");
const builtin = @import("builtin");
const misc = @import("../misc/root.zig");

const buffer_size = 1024;
const max_object_fields = 256;

pub const JsonWhitespace = union(enum) {
    none: void,
    space: void,
    new_line: NewLine,

    const Self = @This();
    pub const NewLine = struct {
        current_indentation: usize = 0,
        indentation_string: []const u8 = "  ",
    };

    pub fn indented(self: *const Self) Self {
        switch (self.*) {
            .none => return .none,
            .space => return .space,
            .new_line => |n| {
                var new_line = n;
                new_line.current_indentation += 1;
                return .{ .new_line = new_line };
            },
        }
    }

    pub fn singleLine(self: *const Self) Self {
        return switch (self.*) {
            .none => .none,
            .space, .new_line => .space,
        };
    }

    pub fn write(self: *const Self, writer: *std.Io.Writer) !void {
        switch (self.*) {
            .none => {},
            .space => {
                writer.writeByte(' ') catch |err| {
                    misc.error_context.new("Failed to write space character.", .{});
                    return err;
                };
            },
            .new_line => |*new_line| {
                writer.writeByte('\n') catch |err| {
                    misc.error_context.new("Failed to write new line character.", .{});
                    return err;
                };
                for (0..new_line.current_indentation) |index| {
                    writer.writeAll(new_line.indentation_string) catch |err| {
                        misc.error_context.new("Failed to write indentation: {}", .{index});
                        return err;
                    };
                }
            },
        }
    }

    pub fn writeSpace(self: *const Self, writer: *std.Io.Writer) !void {
        switch (self.*) {
            .none => {},
            .space, .new_line => {
                writer.writeByte(' ') catch |err| {
                    misc.error_context.new("Failed to write space character.", .{});
                    return err;
                };
            },
        }
    }
};

pub const JsonSelection = struct {
    root_info: *const TypeInfo,
    nodes: misc.BoundedArray(max_nodes, Node, undefined, false),

    const Self = @This();
    const max_nodes = 256;
    const max_token_len = 128;
    const NodeIndex = u16;
    const Node = struct {
        info: *const TypeInfo,
        step: Step,
        is_whole: bool,
        first_child: ?NodeIndex,
        next_sibling: ?NodeIndex,
    };
    const Step = union(enum) {
        root: void,
        field: usize,
        index: usize,
        every: void,
        entry: usize,
        variant: usize,
    };

    pub fn fromJsonPointers(comptime Type: type, json_pointers: []const []const u8) !Self {
        const root_info = TypeInfo.fromType(Type);
        var selection = Self{ .root_info = root_info, .nodes = .empty };
        selection.nodes.append(.{
            .info = root_info,
            .step = .root,
            .is_whole = false,
            .first_child = null,
            .next_sibling = null,
        }) catch unreachable;
        for (json_pointers) |json_pointer| {
            selection.addJsonPointer(json_pointer) catch |err| {
                misc.error_context.append("Failed to select JSON pointer: {s}", .{json_pointer});
                return err;
            };
        }
        return selection;
    }

    fn addJsonPointer(self: *Self, json_pointer: []const u8) !void {
        var node_index: NodeIndex = 0;
        if (json_pointer.len == 0) {
            self.nodes.asSlice()[node_index].is_whole = true;
            return;
        }
        if (json_pointer[0] != '/') {
            misc.error_context.new("JSON pointer must be empty or start with \"/\".", .{});
            return error.InvalidJsonPointer;
        }
        var tokens = std.mem.splitScalar(u8, json_pointer[1..], '/');
        while (tokens.next()) |escaped_token| {
            const node = &self.nodes.asSlice()[node_index];
            if (node.is_whole) {
                return;
            }
            var token_buffer: [max_token_len]u8 = undefined;
            const token = unescapeToken(&token_buffer, escaped_token) catch |err| {
                misc.error_context.append("Failed to read JSON pointer token: {s}", .{escaped_token});
                return err;
            };
            const info = unwrapOptionals(node.info);
            const step = resolveStep(info, token) catch |err| {
                misc.error_context.append("Failed to resolve JSON pointer token: {s}", .{token});
                return err;
            };
            node_index = self.findOrAddChild(node_index, step, getStepInfo(info, step)) catch |err| {
                misc.error_context.append("Failed to add selected part: {s}", .{token});
                return err;
            };
        }
        self.nodes.asSlice()[node_index].is_whole = true;
    }

    fn findOrAddChild(self: *Self, parent_index: NodeIndex, step: Step, info: *const TypeInfo) !NodeIndex {
        var child_index = self.nodes.asSlice()[parent_index].first_child;
        while (child_index) |index| {
            const child = &self.nodes.asSlice()[index];
            if (std.meta.eql(child.step, step)) {
                return index;
            }
            child_index = child.next_sibling;
        }
        const new_index: NodeIndex = @intCast(self.nodes.len);
        self.nodes.append(.{
            .info = info,
            .step = step,
            .is_whole = false,
            .first_child = null,
            .next_sibling = self.nodes.asSlice()[parent_index].first_child,
        }) catch |err| {
            misc.error_context.new("Selection has more than {} parts.", .{max_nodes});
            return err;
        };
        self.nodes.asSlice()[parent_index].first_child = new_index;
        return new_index;
    }

    fn resolveStep(info: *const TypeInfo, token: []const u8) !Step {
        const is_wildcard = std.mem.eql(u8, token, "*");
        switch (info.kind) {
            .@"struct" => |*@"struct"| {
                if (is_wildcard) {
                    misc.error_context.new("Wildcard can only select array elements and enum array keys.", .{});
                    return error.WildcardNotAllowed;
                }
                for (@"struct".fields, 0..) |*field, index| {
                    if (std.mem.eql(u8, field.name, token)) {
                        return .{ .field = index };
                    }
                }
                misc.error_context.new("Unknown field \"{s}\". Known fields: {f}", .{
                    token,
                    NameList{ .struct_fields = @"struct".fields },
                });
                return error.UnknownField;
            },
            .array => |*array| {
                if (is_wildcard) {
                    return .every;
                }
                const index = parseIndex(token) catch |err| {
                    misc.error_context.append("Failed to parse array index.", .{});
                    return err;
                };
                if (index >= array.len) {
                    misc.error_context.new(
                        "Index {} is out of range. The array has {} elements.",
                        .{ index, array.len },
                    );
                    return error.IndexOutOfRange;
                }
                return .{ .index = index };
            },
            .bounded_array => |*array| {
                if (array.is_string) {
                    misc.error_context.new("Can not select a part of a string: \"{s}\"", .{token});
                    return error.NotSelectable;
                }
                if (is_wildcard) {
                    return .every;
                }
                const index = parseIndex(token) catch |err| {
                    misc.error_context.append("Failed to parse array index.", .{});
                    return err;
                };
                if (index >= array.max_len) {
                    misc.error_context.new(
                        "Index {} is out of range. The array has at most {} elements.",
                        .{ index, array.max_len },
                    );
                    return error.IndexOutOfRange;
                }
                return .{ .index = index };
            },
            .slice => |*slice| {
                if (slice.is_string) {
                    misc.error_context.new("Can not select a part of a string: \"{s}\"", .{token});
                    return error.NotSelectable;
                }
                if (is_wildcard) {
                    return .every;
                }
                return .{ .index = parseIndex(token) catch |err| {
                    misc.error_context.append("Failed to parse array index.", .{});
                    return err;
                } };
            },
            .enum_array => |*array| {
                if (is_wildcard) {
                    return .every;
                }
                for (array.entries, 0..) |*entry, index| {
                    if (std.mem.eql(u8, entry.name, token)) {
                        return .{ .entry = index };
                    }
                }
                misc.error_context.new(
                    "Unknown key \"{s}\". Known keys: {f}",
                    .{ token, NameList{ .enum_array_entries = array.entries } },
                );
                return error.UnknownKey;
            },
            .@"union" => |*@"union"| {
                if (is_wildcard) {
                    misc.error_context.new("Wildcard can only select array elements and enum array keys.", .{});
                    return error.WildcardNotAllowed;
                }
                for (@"union".names, 0..) |name, index| {
                    if (std.mem.eql(u8, name, token)) {
                        return .{ .variant = index };
                    }
                }
                misc.error_context.new(
                    "Unknown variant \"{s}\". Known variants: {f}",
                    .{ token, NameList{ .names = @"union".names } },
                );
                return error.UnknownVariant;
            },
            .void, .primitive_value, .@"enum", .optional, .tuple, .@"packed", .custom => {
                misc.error_context.new(
                    "Can not select a part of a value that has no selectable parts: \"{s}\"",
                    .{token},
                );
                return error.NotSelectable;
            },
        }
    }

    fn getStepInfo(info: *const TypeInfo, step: Step) *const TypeInfo {
        return switch (step) {
            .root => info,
            .field => |index| info.kind.@"struct".fields[index].info,
            .index, .every => switch (info.kind) {
                .array => |*array| array.element,
                .bounded_array => |*array| array.element,
                .slice => |*slice| slice.element,
                .enum_array => |*array| array.value,
                else => unreachable,
            },
            .entry => info.kind.enum_array.value,
            .variant => |index| info.kind.@"union".variants[index],
        };
    }

    fn parseIndex(token: []const u8) !usize {
        const has_leading_zero = token.len > 1 and token[0] == '0';
        const index = std.fmt.parseInt(usize, token, 10) catch null;
        if (has_leading_zero or index == null) {
            misc.error_context.new("Expected an array index or \"*\" but got: \"{s}\"", .{token});
            return error.InvalidArrayIndex;
        }
        return index.?;
    }

    fn unescapeToken(buffer: []u8, token: []const u8) ![]const u8 {
        var writer = std.Io.Writer.fixed(buffer);
        var index: usize = 0;
        while (index < token.len) : (index += 1) {
            const character = token[index];
            if (character != '~') {
                writer.writeByte(character) catch {
                    misc.error_context.new("JSON pointer token is too long: {s}", .{token});
                    return error.TokenTooLong;
                };
                continue;
            }
            const escaped: u8 = if (index + 1 < token.len) switch (token[index + 1]) {
                '0' => '~',
                '1' => '/',
                else => 0,
            } else 0;
            if (escaped == 0) {
                misc.error_context.new("Invalid escape sequence in JSON pointer token: {s}", .{token});
                return error.InvalidJsonPointer;
            }
            writer.writeByte(escaped) catch {
                misc.error_context.new("JSON pointer token is too long: {s}", .{token});
                return error.TokenTooLong;
            };
            index += 1;
        }
        return writer.buffered();
    }

    fn unwrapOptionals(info: *const TypeInfo) *const TypeInfo {
        var current = info;
        while (current.kind == .optional) {
            current = current.kind.optional.payload;
        }
        return current;
    }

    const NameList = union(enum) {
        struct_fields: []const TypeInfo.StructField,
        enum_array_entries: []const TypeInfo.EnumArrayEntry,
        names: []const [:0]const u8,

        pub fn format(self: NameList, writer: *std.Io.Writer) std.Io.Writer.Error!void {
            switch (self) {
                .struct_fields => |fields| for (fields, 0..) |*field, index| {
                    try writer.print("{s}{s}", .{ if (index == 0) "" else ", ", field.name });
                },
                .enum_array_entries => |entries| for (entries, 0..) |*entry, index| {
                    try writer.print("{s}{s}", .{ if (index == 0) "" else ", ", entry.name });
                },
                .names => |names| for (names, 0..) |name, index| {
                    try writer.print("{s}{s}", .{ if (index == 0) "" else ", ", name });
                },
            }
        }
    };
};

pub const JsonReadOptions = struct {
    invalid_value: enum { fail, use_default },
    too_short: enum { fail, use_default },
    too_long: enum { fail, truncate },
    end_of_document: enum { require, ignore },

    const Self = @This();

    pub const strict = Self{
        .invalid_value = .fail,
        .too_short = .fail,
        .too_long = .fail,
        .end_of_document = .require,
    };
    pub const lenient = Self{
        .invalid_value = .use_default,
        .too_short = .use_default,
        .too_long = .truncate,
        .end_of_document = .ignore,
    };
};

pub const JsonSchemaOptions = struct {
    default_values: enum { include, exclude },
    required_fields: enum { without_default, all },

    const Self = @This();

    pub const input = Self{
        .default_values = .include,
        .required_fields = .without_default,
    };
    pub const output = Self{
        .default_values = .exclude,
        .required_fields = .all,
    };
};

pub const JsonStringWriter = struct {
    vtable: std.Io.Writer.VTable,
    des_writer: *std.Io.Writer,
    buffer: []u8,

    const Self = @This();

    pub fn fromWriter(des_writer: *std.Io.Writer, buffer: []u8) Self {
        return .{
            .vtable = .{ .drain = drain },
            .des_writer = des_writer,
            .buffer = buffer,
        };
    }

    pub fn writer(self: *Self) std.Io.Writer {
        return .{
            .vtable = &self.vtable,
            .buffer = self.buffer,
        };
    }

    fn drain(w: *std.Io.Writer, data: []const []const u8, splat: usize) std.Io.Writer.Error!usize {
        const self: *Self = @constCast(@fieldParentPtr("vtable", w.vtable));
        try self.escape(w.buffer[0..w.end]);
        w.end = 0;
        var consumed: usize = 0;
        for (data[0..(data.len - 1)]) |chunk| {
            try self.escape(chunk);
            consumed += chunk.len;
        }
        const last_chunk = data[data.len - 1];
        for (0..splat) |_| {
            try self.escape(last_chunk);
            consumed += last_chunk.len;
        }
        return consumed;
    }

    fn escape(self: *Self, bytes: []const u8) std.Io.Writer.Error!void {
        try std.json.Stringify.encodeJsonStringChars(bytes, .{}, self.des_writer);
    }
};

pub fn writeJsonValue(
    comptime Type: type,
    value: *const Type,
    writer: *std.Io.Writer,
    whitespace: *const JsonWhitespace,
    selection: ?*const JsonSelection,
) !void {
    return writeValueWithSelection(writer, TypeInfo.fromType(Type), @ptrCast(value), whitespace, selection) catch |err| {
        misc.error_context.append("Failed to write root value.", .{});
        return err;
    };
}

pub fn readJsonValue(
    comptime Type: type,
    reader: *std.Io.Reader,
    default: ?*const Type,
    options: *const JsonReadOptions,
) !Type {
    comptime assertReadable(Type);
    var buffer: [buffer_size]u8 = undefined;
    var allocator = std.heap.FixedBufferAllocator.init(&buffer);
    var json_reader = std.json.Reader.init(allocator.allocator(), reader);
    defer json_reader.deinit();
    var value: Type = undefined;
    readValue(&json_reader, allocator.allocator(), TypeInfo.fromType(Type), &value, default, options) catch |err| {
        misc.error_context.append("Failed to read root value.", .{});
        return err;
    };
    readEndOfDocument(&json_reader, options) catch |err| {
        misc.error_context.append("Failed to read end of document after the root value.", .{});
        return err;
    };
    return value;
}

pub fn writeJsonValueInner(
    comptime Type: type,
    value: *const Type,
    writer: *std.Io.Writer,
    whitespace: *const JsonWhitespace,
    selection: ?*const JsonSelection,
) !void {
    return writeValueWithSelection(writer, TypeInfo.fromType(Type), @ptrCast(value), whitespace, selection) catch |err| {
        misc.error_context.append("Failed to write inner value.", .{});
        return err;
    };
}

pub fn readJsonValueInner(
    comptime Type: type,
    reader: *std.json.Reader,
    allocator: std.mem.Allocator,
    value: *Type,
    default: ?*const Type,
    options: *const JsonReadOptions,
) !void {
    comptime assertReadable(Type);
    readValue(reader, allocator, TypeInfo.fromType(Type), value, default, options) catch |err| {
        misc.error_context.append("Failed to read inner value.", .{});
        return err;
    };
}

pub fn writeLargeJsonArray(
    Element: type,
    slice: []const Element,
    writer: *std.Io.Writer,
    selection: ?*const JsonSelection,
) !void {
    return writeLargeArray(Element, slice, writer, selection) catch |err| {
        misc.error_context.append("Failed to write root array.", .{});
        return err;
    };
}

pub fn readLargeJsonArray(
    Element: type,
    allocator: std.mem.Allocator,
    reader: *std.Io.Reader,
    default_element: ?*const Element,
    options: *const JsonReadOptions,
) !std.ArrayList(Element) {
    comptime assertReadable(Element);
    var buffer: [buffer_size]u8 = undefined;
    var buffer_allocator = std.heap.FixedBufferAllocator.init(&buffer);
    var json_reader = std.json.Reader.init(buffer_allocator.allocator(), reader);
    defer json_reader.deinit();
    var list = readLargeArray(
        Element,
        allocator,
        &json_reader,
        buffer_allocator.allocator(),
        default_element,
        options,
    ) catch |err| {
        misc.error_context.append("Failed to read root array.", .{});
        return err;
    };
    errdefer list.deinit(allocator);
    readEndOfDocument(&json_reader, options) catch |err| {
        misc.error_context.append("Failed to read end of document after the root array.", .{});
        return err;
    };
    return list;
}

pub fn writeLargeJsonArrayInner(
    Element: type,
    slice: []const Element,
    writer: *std.Io.Writer,
    selection: ?*const JsonSelection,
) !void {
    return writeLargeArray(Element, slice, writer, selection) catch |err| {
        misc.error_context.append("Failed to write inner array.", .{});
        return err;
    };
}

pub fn readLargeJsonArrayInner(
    Element: type,
    allocator: std.mem.Allocator,
    reader: *std.json.Reader,
    scratch_allocator: std.mem.Allocator,
    default_element: ?*const Element,
    options: *const JsonReadOptions,
) !std.ArrayList(Element) {
    comptime assertReadable(Element);
    return readLargeArray(Element, allocator, reader, scratch_allocator, default_element, options) catch |err| {
        misc.error_context.append("Failed to read inner array.", .{});
        return err;
    };
}

pub fn seekJsonField(reader: *std.json.Reader, scratch_allocator: std.mem.Allocator, name: []const u8) !void {
    const begin_token = reader.next() catch |err| {
        misc.error_context.new("Failed to read object begin token.", .{});
        return switch (err) {
            error.OutOfMemory => error.ValueTooLong,
            else => err,
        };
    };
    if (begin_token != .object_begin) {
        misc.error_context.new("Expected object begin token but got: {s}", .{@tagName(begin_token)});
        return error.UnexpectedToken;
    }
    while (true) {
        const token = reader.nextAllocMax(scratch_allocator, .alloc_always, buffer_size) catch |err| {
            misc.error_context.new("Failed to read next object field token.", .{});
            return switch (err) {
                error.OutOfMemory => error.ValueTooLong,
                else => err,
            };
        };
        defer freeIfAllocated(scratch_allocator, token);
        const key = switch (token) {
            .allocated_string => |string| string,
            .object_end => {
                misc.error_context.new("Failed to find field inside JSON object: {s}", .{name});
                return error.FieldNotFound;
            },
            else => {
                misc.error_context.new("Expected string or object end token but got: {s}", .{@tagName(token)});
                return error.UnexpectedToken;
            },
        };
        if (std.mem.eql(u8, key, name)) {
            return;
        }
        reader.skipValue() catch |err| {
            misc.error_context.new("Failed to skip field value: {s}", .{key});
            return switch (err) {
                error.OutOfMemory => error.ValueTooLong,
                else => err,
            };
        };
    }
}

pub fn writeJsonSchema(
    Type: type,
    writer: *std.Io.Writer,
    whitespace: *const JsonWhitespace,
    options: *const JsonSchemaOptions,
) !void {
    return writeRootSchema(writer, TypeInfo.fromType(Type), whitespace, options) catch |err| {
        misc.error_context.append("Failed to write root schema.", .{});
        return err;
    };
}

pub fn writeJsonSchemaInner(
    Type: type,
    writer: *std.Io.Writer,
    whitespace: *const JsonWhitespace,
    options: *const JsonSchemaOptions,
) !void {
    return writeRootSchema(writer, TypeInfo.fromType(Type), whitespace, options) catch |err| {
        misc.error_context.append("Failed to write inner schema.", .{});
        return err;
    };
}

fn writeLargeArray(
    Element: type,
    slice: []const Element,
    writer: *std.Io.Writer,
    selection: ?*const JsonSelection,
) !void {
    writer.writeAll("[\n") catch |err| {
        misc.error_context.new("Failed to write array start token.", .{});
        return err;
    };
    for (slice, 0..) |*element, index| {
        errdefer misc.error_context.append("Failed to write array element at index: {}", .{index});
        writeValueWithSelection(writer, TypeInfo.fromType(Element), @ptrCast(element), &.none, selection) catch |err| {
            misc.error_context.append("Failed to write element value.", .{});
            return err;
        };
        if (index < slice.len - 1) {
            writer.writeAll(",\n") catch |err| {
                misc.error_context.new("Failed to write next element separator.", .{});
                return err;
            };
        }
    }
    writer.writeByte(']') catch |err| {
        misc.error_context.new("Failed to write array end token.", .{});
        return err;
    };
}

fn readLargeArray(
    Element: type,
    allocator: std.mem.Allocator,
    reader: *std.json.Reader,
    scratch_allocator: std.mem.Allocator,
    default_element: ?*const Element,
    options: *const JsonReadOptions,
) !std.ArrayList(Element) {
    const begin_token = reader.next() catch |err| {
        misc.error_context.new("Failed to read array begin token.", .{});
        return switch (err) {
            error.OutOfMemory => error.ValueTooLong,
            else => err,
        };
    };
    if (begin_token != .array_begin) {
        misc.error_context.new("Expected array begin token but got: {s}", .{@tagName(begin_token)});
        return error.UnexpectedToken;
    }

    var list = std.ArrayList(Element).empty;
    errdefer list.deinit(allocator);
    var index: usize = 0;
    while (true) {
        errdefer misc.error_context.append("Failed to read array element at index: {}", .{index});
        const token_type = reader.peekNextTokenType() catch |err| {
            misc.error_context.new("Failed to peek element token type.", .{});
            return err;
        };
        if (token_type == .array_end) {
            break;
        }
        var element: Element = undefined;
        const element_info = TypeInfo.fromType(Element);
        readValue(reader, scratch_allocator, element_info, &element, default_element, options) catch |err| {
            misc.error_context.append("Failed to read element value.", .{});
            return err;
        };
        list.append(allocator, element) catch |err| {
            misc.error_context.new("Failed to append read element to the result list.", .{});
            return err;
        };
        index += 1;
    }

    _ = reader.next() catch |err| {
        misc.error_context.new("Failed to read array end token.", .{});
        return switch (err) {
            error.OutOfMemory => error.ValueTooLong,
            else => err,
        };
    };
    return list;
}

fn readEndOfDocument(reader: *std.json.Reader, options: *const JsonReadOptions) !void {
    switch (options.end_of_document) {
        .ignore => return,
        .require => {},
    }
    const token_type = reader.peekNextTokenType() catch |err| {
        misc.error_context.new("Failed to peek the token type after the root value.", .{});
        return err;
    };
    if (token_type != .end_of_document) {
        misc.error_context.new("Expected end of document token but got: {s}", .{@tagName(token_type)});
        return error.UnexpectedToken;
    }
}

fn writeValueWithSelection(
    writer: *std.Io.Writer,
    info: *const TypeInfo,
    value_pointer: *const anyopaque,
    whitespace: *const JsonWhitespace,
    selection: ?*const JsonSelection,
) anyerror!void {
    const selected = selection orelse return writeValue(writer, info, value_pointer, whitespace);
    std.debug.assert(selected.root_info == info);
    const root = [_]JsonSelection.NodeIndex{0};
    return writeSelectedValue(writer, selected, info, value_pointer, whitespace, &root);
}

const max_applicable_selection_nodes = 64;
const SelectionNodeIndexes = misc.BoundedArray(max_applicable_selection_nodes, JsonSelection.NodeIndex, 0, false);

// Writes the parts of a value that are selected by any of the given selection nodes.
fn writeSelectedValue(
    writer: *std.Io.Writer,
    selection: *const JsonSelection,
    info: *const TypeInfo,
    value_pointer: *const anyopaque,
    whitespace: *const JsonWhitespace,
    node_indexes: []const JsonSelection.NodeIndex,
) anyerror!void {
    for (node_indexes) |node_index| {
        if (selection.nodes.asSlice()[node_index].is_whole) {
            return writeValue(writer, info, value_pointer, whitespace);
        }
    }
    switch (info.kind) {
        .optional => |*optional| {
            if (!optional.ops.isSome(value_pointer)) {
                writer.writeAll("null") catch |err| {
                    misc.error_context.new("Failed to write optional's null value.", .{});
                    return err;
                };
                return;
            }
            const payload_pointer = optional.ops.getPayload(@constCast(value_pointer));
            return writeSelectedValue(writer, selection, optional.payload, payload_pointer, whitespace, node_indexes);
        },
        .@"struct" => |*@"struct"| {
            var object = SelectedContainer.begin(writer, whitespace, '{', '}') catch |err| {
                misc.error_context.append("Failed to begin selected struct.", .{});
                return err;
            };
            for (@"struct".fields, 0..) |*field, index| {
                const children = collectSelectedChildren(selection, node_indexes, .{ .field = index }, null) catch |err| {
                    misc.error_context.append("Failed to collect selection of struct field: {s}", .{field.name});
                    return err;
                };
                if (children.len == 0) {
                    continue;
                }
                object.key(field.name) catch |err| {
                    misc.error_context.append("Failed to write selected struct field name: {s}", .{field.name});
                    return err;
                };
                const field_pointer = offsetConstPointer(value_pointer, field.offset);
                const field_whitespace = &object.inner_whitespace;
                writeSelectedValue(writer, selection, field.info, field_pointer, field_whitespace, children.asSlice()) catch |err| {
                    misc.error_context.append("Failed to write selected struct field: {s}", .{field.name});
                    return err;
                };
            }
            object.end() catch |err| {
                misc.error_context.append("Failed to end selected struct.", .{});
                return err;
            };
        },
        .enum_array => |*array| {
            var object = SelectedContainer.begin(writer, whitespace, '{', '}') catch |err| {
                misc.error_context.append("Failed to begin selected enum array.", .{});
                return err;
            };
            for (array.entries, 0..) |*entry, index| {
                const children = collectSelectedChildren(selection, node_indexes, .{ .entry = index }, .every) catch |err| {
                    misc.error_context.append("Failed to collect selection of enum array entry: {s}", .{entry.name});
                    return err;
                };
                if (children.len == 0) {
                    continue;
                }
                object.key(entry.name) catch |err| {
                    misc.error_context.append("Failed to write selected enum array entry key: {s}", .{entry.name});
                    return err;
                };
                const entry_pointer = offsetConstPointer(value_pointer, entry.offset);
                const entry_whitespace = &object.inner_whitespace;
                writeSelectedValue(writer, selection, array.value, entry_pointer, entry_whitespace, children.asSlice()) catch |err| {
                    misc.error_context.append("Failed to write selected enum array entry: {s}", .{entry.name});
                    return err;
                };
            }
            object.end() catch |err| {
                misc.error_context.append("Failed to end selected enum array.", .{});
                return err;
            };
        },
        .array => |*array| {
            writeSelectedElements(writer, selection, array.element, value_pointer, array.len, whitespace, node_indexes) catch |err| {
                misc.error_context.append("Failed to write selected array.", .{});
                return err;
            };
        },
        .bounded_array => |*array| {
            const buffer_pointer = offsetConstPointer(value_pointer, array.buffer_offset);
            const len = array.ops.getLen(value_pointer);
            writeSelectedElements(writer, selection, array.element, buffer_pointer, len, whitespace, node_indexes) catch |err| {
                misc.error_context.append("Failed to write selected bounded array.", .{});
                return err;
            };
        },
        .slice => |*slice| {
            const items = slice.ops.getItems(value_pointer);
            writeSelectedElements(writer, selection, slice.element, items.pointer, items.len, whitespace, node_indexes) catch |err| {
                misc.error_context.append("Failed to write selected slice.", .{});
                return err;
            };
        },
        .@"union" => |*@"union"| {
            const variant_index = @"union".ops.getActiveFieldIndex(value_pointer);
            const name = @"union".names[variant_index];
            const children = collectSelectedChildren(selection, node_indexes, .{ .variant = variant_index }, null) catch |err| {
                misc.error_context.append("Failed to collect selection of union variant: {s}", .{name});
                return err;
            };
            if (children.len == 0) {
                writer.writeAll("{}") catch |err| {
                    misc.error_context.new("Failed to write unselected union variant.", .{});
                    return err;
                };
                return;
            }
            writer.writeByte('{') catch |err| {
                misc.error_context.new("Failed to write union begin token.", .{});
                return err;
            };
            whitespace.writeSpace(writer) catch |err| {
                misc.error_context.append("Failed to write union's tag whitespace.", .{});
                return err;
            };
            std.json.Stringify.encodeJsonString(name, .{}, writer) catch |err| {
                misc.error_context.new("Failed to write union's tag: {s}", .{name});
                return err;
            };
            writer.writeByte(':') catch |err| {
                misc.error_context.new("Failed to write union's tag payload separator: {s}", .{name});
                return err;
            };
            whitespace.writeSpace(writer) catch |err| {
                misc.error_context.append("Failed to write union's tag payload whitespace.", .{});
                return err;
            };
            const payload_pointer = @"union".ops.getFieldPointer(@constCast(value_pointer), variant_index);
            const payload_info = @"union".variants[variant_index];
            writeSelectedValue(writer, selection, payload_info, payload_pointer, whitespace, children.asSlice()) catch |err| {
                misc.error_context.append("Failed to write selected union's payload: {s}", .{name});
                return err;
            };
            whitespace.writeSpace(writer) catch |err| {
                misc.error_context.append("Failed to write union end token whitespace.", .{});
                return err;
            };
            writer.writeByte('}') catch |err| {
                misc.error_context.new("Failed to write union end token.", .{});
                return err;
            };
        },
        .void, .primitive_value, .@"enum", .tuple, .@"packed", .custom => unreachable,
    }
}

fn writeSelectedElements(
    writer: *std.Io.Writer,
    selection: *const JsonSelection,
    element_info: *const TypeInfo,
    elements_pointer: *const anyopaque,
    len: usize,
    whitespace: *const JsonWhitespace,
    node_indexes: []const JsonSelection.NodeIndex,
) anyerror!void {
    var array = SelectedContainer.begin(writer, whitespace, '[', ']') catch |err| {
        misc.error_context.append("Failed to begin selected array.", .{});
        return err;
    };
    for (0..len) |index| {
        array.next() catch |err| {
            misc.error_context.append("Failed to write selected array element separator at index: {}", .{index});
            return err;
        };
        const children = collectSelectedChildren(selection, node_indexes, .{ .index = index }, .every) catch |err| {
            misc.error_context.append("Failed to collect selection of array element at index: {}", .{index});
            return err;
        };
        if (children.len == 0) {
            writer.writeAll("{}") catch |err| {
                misc.error_context.new("Failed to write unselected array element at index: {}", .{index});
                return err;
            };
            continue;
        }
        const element_pointer = offsetConstPointer(elements_pointer, index * element_info.size);
        const element_whitespace = &array.inner_whitespace;
        writeSelectedValue(writer, selection, element_info, element_pointer, element_whitespace, children.asSlice()) catch |err| {
            misc.error_context.append("Failed to write selected array element at index: {}", .{index});
            return err;
        };
    }
    array.end() catch |err| {
        misc.error_context.append("Failed to end selected array.", .{});
        return err;
    };
}

fn collectSelectedChildren(
    selection: *const JsonSelection,
    node_indexes: []const JsonSelection.NodeIndex,
    step: JsonSelection.Step,
    alternative_step: ?JsonSelection.Step,
) !SelectionNodeIndexes {
    var children = SelectionNodeIndexes.empty;
    for (node_indexes) |node_index| {
        var child_index = selection.nodes.asSlice()[node_index].first_child;
        while (child_index) |index| {
            const child = &selection.nodes.asSlice()[index];
            const matches = std.meta.eql(child.step, step) or
                (alternative_step != null and std.meta.eql(child.step, alternative_step.?));
            if (matches) {
                children.append(index) catch |err| {
                    misc.error_context.new("Selection applies more than {} parts to one value.", .{max_applicable_selection_nodes});
                    return err;
                };
            }
            child_index = child.next_sibling;
        }
    }
    return children;
}

// Writes containers the same way writeValue does, but only with the members that are added.
const SelectedContainer = struct {
    writer: *std.Io.Writer,
    whitespace: *const JsonWhitespace,
    inner_whitespace: JsonWhitespace,
    end_token: u8,
    is_empty: bool,

    const Self = @This();

    fn begin(writer: *std.Io.Writer, whitespace: *const JsonWhitespace, begin_token: u8, end_token: u8) !Self {
        writer.writeByte(begin_token) catch |err| {
            misc.error_context.new("Failed to write begin token.", .{});
            return err;
        };
        return .{
            .writer = writer,
            .whitespace = whitespace,
            .inner_whitespace = whitespace.indented(),
            .end_token = end_token,
            .is_empty = true,
        };
    }

    fn next(self: *Self) !void {
        if (!self.is_empty) {
            self.writer.writeByte(',') catch |err| {
                misc.error_context.new("Failed to write separator.", .{});
                return err;
            };
        }
        self.inner_whitespace.write(self.writer) catch |err| {
            misc.error_context.append("Failed to write separator whitespace.", .{});
            return err;
        };
        self.is_empty = false;
    }

    fn key(self: *Self, name: []const u8) !void {
        self.next() catch |err| {
            misc.error_context.append("Failed to write key separator.", .{});
            return err;
        };
        std.json.Stringify.encodeJsonString(name, .{}, self.writer) catch |err| {
            misc.error_context.new("Failed to write key: {s}", .{name});
            return err;
        };
        self.writer.writeByte(':') catch |err| {
            misc.error_context.new("Failed to write key value separator.", .{});
            return err;
        };
        self.inner_whitespace.writeSpace(self.writer) catch |err| {
            misc.error_context.append("Failed to write key value whitespace.", .{});
            return err;
        };
    }

    fn end(self: *Self) !void {
        if (!self.is_empty) {
            self.whitespace.write(self.writer) catch |err| {
                misc.error_context.append("Failed to write end token whitespace.", .{});
                return err;
            };
        }
        self.writer.writeByte(self.end_token) catch |err| {
            misc.error_context.new("Failed to write end token.", .{});
            return err;
        };
    }
};

fn writeValue(
    writer: *std.Io.Writer,
    info: *const TypeInfo,
    value_pointer: *const anyopaque,
    whitespace: *const JsonWhitespace,
) anyerror!void {
    switch (info.kind) {
        .void => writeVoid(writer) catch |err| {
            misc.error_context.append("Failed to write void.", .{});
            return err;
        },
        .primitive_value => |ops| ops.write(writer, value_pointer) catch |err| {
            misc.error_context.append("Failed to write primitive value.", .{});
            return err;
        },
        .@"enum" => |*@"enum"| {
            const tag_name = @"enum".names[@"enum".ops.getIndex(value_pointer)];
            std.json.Stringify.encodeJsonString(tag_name, .{}, writer) catch |err| {
                misc.error_context.new("Failed to write enum value: {s}", .{tag_name});
                return err;
            };
        },
        .optional => |*optional| {
            if (optional.ops.isSome(value_pointer)) {
                const payload_pointer = optional.ops.getPayload(@constCast(value_pointer));
                writeValue(writer, optional.payload, payload_pointer, whitespace) catch |err| {
                    misc.error_context.append("Failed to write optional's payload.", .{});
                    return err;
                };
            } else {
                writer.writeAll("null") catch |err| {
                    misc.error_context.new("Failed to write optional's null value.", .{});
                    return err;
                };
            }
        },
        .array => |*array| {
            const indented_whitespace = whitespace.indented();
            writer.writeByte('[') catch |err| {
                misc.error_context.new("Failed to write array begin token.", .{});
                return err;
            };
            indented_whitespace.write(writer) catch |err| {
                misc.error_context.append("Failed to write first element whitespace.", .{});
                return err;
            };
            for (0..array.len) |index| {
                errdefer misc.error_context.append("Failed to write array element at index: {}", .{index});
                const element_pointer = offsetConstPointer(value_pointer, index * array.element.size);
                writeValue(writer, array.element, element_pointer, &indented_whitespace) catch |err| {
                    misc.error_context.append("Failed to write element value.", .{});
                    return err;
                };
                if (index < array.len - 1) {
                    writer.writeByte(',') catch |err| {
                        misc.error_context.new("Failed to write next element separator.", .{});
                        return err;
                    };
                    indented_whitespace.write(writer) catch |err| {
                        misc.error_context.append("Failed to write next element whitespace.", .{});
                        return err;
                    };
                }
            }
            whitespace.write(writer) catch |err| {
                misc.error_context.append("Failed to write array end token whitespace.", .{});
                return err;
            };
            writer.writeByte(']') catch |err| {
                misc.error_context.new("Failed to write array end token.", .{});
                return err;
            };
        },
        .tuple => |*tuple| {
            const indented_whitespace = whitespace.indented();
            writer.writeByte('[') catch |err| {
                misc.error_context.new("Failed to write tuple begin token.", .{});
                return err;
            };
            indented_whitespace.write(writer) catch |err| {
                misc.error_context.append("Failed to write first field whitespace.", .{});
                return err;
            };
            for (tuple.fields, 0..) |*field, index| {
                errdefer misc.error_context.append("Failed to write tuple field: {}", .{index});
                const field_pointer = offsetConstPointer(value_pointer, field.offset);
                writeValue(writer, field.info, field_pointer, &indented_whitespace) catch |err| {
                    misc.error_context.append("Failed to write field value.", .{});
                    return err;
                };
                if (index < tuple.fields.len - 1) {
                    writer.writeByte(',') catch |err| {
                        misc.error_context.new("Failed to write next field separator.", .{});
                        return err;
                    };
                    indented_whitespace.write(writer) catch |err| {
                        misc.error_context.append("Failed to write next field whitespace.", .{});
                        return err;
                    };
                }
            }
            whitespace.write(writer) catch |err| {
                misc.error_context.append("Failed to write tuple end token whitespace.", .{});
                return err;
            };
            writer.writeByte(']') catch |err| {
                misc.error_context.new("Failed to write tuple end token.", .{});
                return err;
            };
        },
        .@"struct" => |*@"struct"| {
            const indented_whitespace = whitespace.indented();
            writer.writeByte('{') catch |err| {
                misc.error_context.new("Failed to write struct begin token.", .{});
                return err;
            };
            indented_whitespace.write(writer) catch |err| {
                misc.error_context.append("Failed to write first field whitespace.", .{});
                return err;
            };
            for (@"struct".fields, 0..) |*field, index| {
                errdefer misc.error_context.append("Failed to write struct field: {s}", .{field.name});
                std.json.Stringify.encodeJsonString(field.name, .{}, writer) catch |err| {
                    misc.error_context.new("Failed to write field name.", .{});
                    return err;
                };
                writer.writeByte(':') catch |err| {
                    misc.error_context.new("Failed to write name value separator.", .{});
                    return err;
                };
                indented_whitespace.writeSpace(writer) catch |err| {
                    misc.error_context.append("Failed to write field value whitespace.", .{});
                    return err;
                };
                const field_pointer = offsetConstPointer(value_pointer, field.offset);
                writeValue(writer, field.info, field_pointer, &indented_whitespace) catch |err| {
                    misc.error_context.append("Failed to write field value.", .{});
                    return err;
                };
                if (index < @"struct".fields.len - 1) {
                    writer.writeByte(',') catch |err| {
                        misc.error_context.new("Failed to write next field separator.", .{});
                        return err;
                    };
                    indented_whitespace.write(writer) catch |err| {
                        misc.error_context.append("Failed to write next field whitespace.", .{});
                        return err;
                    };
                }
            }
            whitespace.write(writer) catch |err| {
                misc.error_context.append("Failed to write struct end token whitespace.", .{});
                return err;
            };
            writer.writeByte('}') catch |err| {
                misc.error_context.new("Failed to write struct end token.", .{});
                return err;
            };
        },
        .@"union" => |*@"union"| {
            const field_index = @"union".ops.getActiveFieldIndex(value_pointer);
            const tag_name = @"union".names[field_index];
            writer.writeByte('{') catch |err| {
                misc.error_context.new("Failed to write union begin token.", .{});
                return err;
            };
            whitespace.writeSpace(writer) catch |err| {
                misc.error_context.append("Failed to write union's tag whitespace.", .{});
                return err;
            };
            std.json.Stringify.encodeJsonString(tag_name, .{}, writer) catch |err| {
                misc.error_context.new("Failed to write union's tag: {s}", .{tag_name});
                return err;
            };
            writer.writeByte(':') catch |err| {
                misc.error_context.new("Failed to write union's tag payload separator: {s}", .{tag_name});
                return err;
            };
            whitespace.writeSpace(writer) catch |err| {
                misc.error_context.append("Failed to write union's tag payload whitespace.", .{});
                return err;
            };
            const payload_pointer = @"union".ops.getFieldPointer(@constCast(value_pointer), field_index);
            writeValue(writer, @"union".variants[field_index], payload_pointer, whitespace) catch |err| {
                misc.error_context.append("Failed to write union's payload: {s}", .{tag_name});
                return err;
            };
            whitespace.writeSpace(writer) catch |err| {
                misc.error_context.append("Failed to write union end token whitespace.", .{});
                return err;
            };
            writer.writeByte('}') catch |err| {
                misc.error_context.new("Failed to write union end token.", .{});
                return err;
            };
        },
        .@"packed" => |ops| ops.write(writer, value_pointer, whitespace) catch |err| {
            misc.error_context.append("Failed to write packed value.", .{});
            return err;
        },
        .bounded_array => |*array| {
            const len = array.ops.getLen(value_pointer);
            const buffer_pointer = offsetConstPointer(value_pointer, array.buffer_offset);
            if (array.is_string) {
                const string = @as([*]const u8, @ptrCast(buffer_pointer))[0..len];
                std.json.Stringify.encodeJsonString(string, .{}, writer) catch |err| {
                    misc.error_context.new("Failed to write bounded string value: {s}", .{string});
                    return err;
                };
                return;
            }
            const indented_whitespace = whitespace.indented();
            writer.writeByte('[') catch |err| {
                misc.error_context.new("Failed to write bounded array begin token.", .{});
                return err;
            };
            indented_whitespace.write(writer) catch |err| {
                misc.error_context.append("Failed to write first element whitespace.", .{});
                return err;
            };
            for (0..len) |index| {
                errdefer misc.error_context.append("Failed to write bounded array element: {}", .{index});
                const element_pointer = offsetConstPointer(buffer_pointer, index * array.element.size);
                writeValue(writer, array.element, element_pointer, &indented_whitespace) catch |err| {
                    misc.error_context.append("Failed to write element value.", .{});
                    return err;
                };
                if (index < len - 1) {
                    writer.writeByte(',') catch |err| {
                        misc.error_context.new("Failed to write next element separator.", .{});
                        return err;
                    };
                    indented_whitespace.write(writer) catch |err| {
                        misc.error_context.append("Failed to write next element whitespace.", .{});
                        return err;
                    };
                }
            }
            whitespace.write(writer) catch |err| {
                misc.error_context.append("Failed to write bounded array end token whitespace.", .{});
                return err;
            };
            writer.writeByte(']') catch |err| {
                misc.error_context.new("Failed to write bounded array end token.", .{});
                return err;
            };
        },
        .slice => |*slice| {
            const items = slice.ops.getItems(value_pointer);
            if (slice.is_string) {
                const string = @as([*]const u8, @ptrCast(items.pointer))[0..items.len];
                std.json.Stringify.encodeJsonString(string, .{}, writer) catch |err| {
                    misc.error_context.new("Failed to write string slice value: {s}", .{string});
                    return err;
                };
                return;
            }
            const indented_whitespace = whitespace.indented();
            writer.writeByte('[') catch |err| {
                misc.error_context.new("Failed to write slice begin token.", .{});
                return err;
            };
            indented_whitespace.write(writer) catch |err| {
                misc.error_context.append("Failed to write first element whitespace.", .{});
                return err;
            };
            for (0..items.len) |index| {
                errdefer misc.error_context.append("Failed to write slice element: {}", .{index});
                const element_pointer = offsetConstPointer(items.pointer, index * slice.element.size);
                writeValue(writer, slice.element, element_pointer, &indented_whitespace) catch |err| {
                    misc.error_context.append("Failed to write element value.", .{});
                    return err;
                };
                if (index < items.len - 1) {
                    writer.writeByte(',') catch |err| {
                        misc.error_context.new("Failed to write next element separator.", .{});
                        return err;
                    };
                    indented_whitespace.write(writer) catch |err| {
                        misc.error_context.append("Failed to write next element whitespace.", .{});
                        return err;
                    };
                }
            }
            whitespace.write(writer) catch |err| {
                misc.error_context.append("Failed to write slice end token whitespace.", .{});
                return err;
            };
            writer.writeByte(']') catch |err| {
                misc.error_context.new("Failed to write slice end token.", .{});
                return err;
            };
        },
        .enum_array => |*array| {
            const indented_whitespace = whitespace.indented();
            writer.writeByte('{') catch |err| {
                misc.error_context.new("Failed to write enum array start token.", .{});
                return err;
            };
            indented_whitespace.write(writer) catch |err| {
                misc.error_context.append("Failed to write first entry whitespace.", .{});
                return err;
            };
            for (array.entries, 0..) |*entry, index| {
                errdefer misc.error_context.append("Failed to write enum array entry: {s}", .{entry.name});
                std.json.Stringify.encodeJsonString(entry.name, .{}, writer) catch |err| {
                    misc.error_context.new("Failed to write entry key.", .{});
                    return err;
                };
                writer.writeByte(':') catch |err| {
                    misc.error_context.new("Failed to write key value separator.", .{});
                    return err;
                };
                indented_whitespace.writeSpace(writer) catch |err| {
                    misc.error_context.append("Failed to write entry value whitespace.", .{});
                    return err;
                };
                const entry_pointer = offsetConstPointer(value_pointer, entry.offset);
                writeValue(writer, array.value, entry_pointer, &indented_whitespace) catch |err| {
                    misc.error_context.append("Failed to write entry value.", .{});
                    return err;
                };
                if (index < array.entries.len - 1) {
                    writer.writeByte(',') catch |err| {
                        misc.error_context.new("Failed to write next entry separator.", .{});
                        return err;
                    };
                    indented_whitespace.write(writer) catch |err| {
                        misc.error_context.append("Failed to write next entry whitespace.", .{});
                        return err;
                    };
                }
            }
            whitespace.write(writer) catch |err| {
                misc.error_context.append("Failed to write enum array end token whitespace.", .{});
                return err;
            };
            writer.writeByte('}') catch |err| {
                misc.error_context.new("Failed to write enum array end token.", .{});
                return err;
            };
        },
        .custom => |ops| ops.write(writer, value_pointer, whitespace) catch |err| {
            misc.error_context.append("Failed to write custom value.", .{});
            return err;
        },
    }
}

fn writeRootSchema(
    writer: *std.Io.Writer,
    info: *const TypeInfo,
    whitespace: *const JsonWhitespace,
    options: *const JsonSchemaOptions,
) anyerror!void {
    var definitions = SchemaDefinitions{};
    const definitions_pointer = switch (options.default_values) {
        .include => null,
        .exclude => switch (options.required_fields) {
            .without_default => null,
            .all => block: {
                definitions.collect(info);
                definitions.assignNumbers();
                break :block &definitions;
            },
        },
    };
    const root_definitions = if (definitions_pointer) |pointer| block: {
        break :block if (pointer.isEmpty()) null else pointer;
    } else null;
    return writeSchemaObject(writer, info, whitespace, null, false, options, definitions_pointer, root_definitions);
}

fn writeSchema(
    writer: *std.Io.Writer,
    info: *const TypeInfo,
    whitespace: *const JsonWhitespace,
    default_pointer: ?*const anyopaque,
    is_default_annotated: bool,
    options: *const JsonSchemaOptions,
    definitions: ?*const SchemaDefinitions,
) anyerror!void {
    if (definitions) |all_definitions| {
        if (all_definitions.find(info)) |definition| {
            return writeSchemaReference(writer, whitespace, definition);
        }
    }
    return writeSchemaObject(writer, info, whitespace, default_pointer, is_default_annotated, options, definitions, null);
}

fn writeSchemaObject(
    writer: *std.Io.Writer,
    info: *const TypeInfo,
    whitespace: *const JsonWhitespace,
    default_pointer: ?*const anyopaque,
    is_default_annotated: bool,
    options: *const JsonSchemaOptions,
    definitions: ?*const SchemaDefinitions,
    root_definitions: ?*const SchemaDefinitions,
) anyerror!void {
    const annotated_default_pointer = switch (options.default_values) {
        .include => if (is_default_annotated) default_pointer else null,
        .exclude => null,
    };
    if (info.kind == .custom) {
        const ops = info.kind.custom;
        const pointer = annotated_default_pointer orelse {
            return ops.writeSchema(writer, whitespace, options) catch |err| {
                misc.error_context.append("Failed to write custom schema.", .{});
                return err;
            };
        };
        var object = SchemaContainer.beginObject(writer, whitespace) catch |err| {
            misc.error_context.append("Failed to begin schema object.", .{});
            return err;
        };
        object.key("allOf") catch |err| {
            misc.error_context.append("Failed to write all of keyword.", .{});
            return err;
        };
        var array = SchemaContainer.beginArray(writer, &object.inner_whitespace) catch |err| {
            misc.error_context.append("Failed to begin all of array.", .{});
            return err;
        };
        array.next() catch |err| {
            misc.error_context.append("Failed to write custom schema separator.", .{});
            return err;
        };
        ops.writeSchema(writer, &array.inner_whitespace, options) catch |err| {
            misc.error_context.append("Failed to write custom schema.", .{});
            return err;
        };
        array.end() catch |err| {
            misc.error_context.append("Failed to end all of array.", .{});
            return err;
        };
        writeSchemaDefault(&object, info, pointer) catch |err| {
            misc.error_context.append("Failed to write custom schema default.", .{});
            return err;
        };
        object.end() catch |err| {
            misc.error_context.append("Failed to end schema object.", .{});
            return err;
        };
        return;
    }
    var object = SchemaContainer.beginObject(writer, whitespace) catch |err| {
        misc.error_context.append("Failed to begin schema object.", .{});
        return err;
    };
    writeSchemaKeywords(&object, info, default_pointer, options, definitions) catch |err| {
        misc.error_context.append("Failed to write schema keywords.", .{});
        return err;
    };
    if (annotated_default_pointer) |pointer| {
        writeSchemaDefault(&object, info, pointer) catch |err| {
            misc.error_context.append("Failed to write schema default.", .{});
            return err;
        };
    }
    if (root_definitions) |all_definitions| {
        writeSchemaDefinitions(&object, all_definitions, options) catch |err| {
            misc.error_context.append("Failed to write schema definitions.", .{});
            return err;
        };
    }
    object.end() catch |err| {
        misc.error_context.append("Failed to end schema object.", .{});
        return err;
    };
}

fn writeSchemaReference(
    writer: *std.Io.Writer,
    whitespace: *const JsonWhitespace,
    definition: *const SchemaDefinitions.Entry,
) anyerror!void {
    errdefer misc.error_context.append("Failed to write schema reference.", .{});
    var buffer: [max_schema_definition_name_len + 16]u8 = undefined;
    const reference = std.fmt.bufPrint(&buffer, "\"#/$defs/{f}\"", .{definition}) catch |err| {
        misc.error_context.new("Schema definition name is too long: {s}", .{definition.info.schema_name});
        return err;
    };
    var object = try SchemaContainer.beginObject(writer, whitespace);
    try object.rawKeyword("$ref", reference);
    try object.end();
}

fn writeSchemaDefinitions(
    object: *SchemaContainer,
    definitions: *const SchemaDefinitions,
    options: *const JsonSchemaOptions,
) anyerror!void {
    object.key("$defs") catch |err| {
        misc.error_context.append("Failed to write definitions key.", .{});
        return err;
    };
    var definitions_object = SchemaContainer.beginObject(object.writer, &object.inner_whitespace) catch |err| {
        misc.error_context.append("Failed to begin definitions object.", .{});
        return err;
    };
    for (definitions.entries.asSlice()) |*definition| {
        if (!definition.isDefined()) {
            continue;
        }
        errdefer misc.error_context.append("Failed to write schema definition: {s}", .{definition.info.schema_name});
        var buffer: [max_schema_definition_name_len + 8]u8 = undefined;
        const name = std.fmt.bufPrint(&buffer, "{f}", .{definition}) catch |err| {
            misc.error_context.new("Schema definition name is too long: {s}", .{definition.info.schema_name});
            return err;
        };
        try definitions_object.key(name);
        try writeSchemaObject(
            object.writer,
            definition.info,
            &definitions_object.inner_whitespace,
            null,
            false,
            options,
            definitions,
            null,
        );
    }
    definitions_object.end() catch |err| {
        misc.error_context.append("Failed to end definitions object.", .{});
        return err;
    };
}

const max_schema_definitions = 256;
const max_schema_definition_name_len = 128;

const SchemaDefinitions = struct {
    entries: misc.BoundedArray(max_schema_definitions, Entry, undefined, false) = .empty,

    const Self = @This();
    const Entry = struct {
        info: *const TypeInfo,
        count: usize,
        number: usize,

        fn isDefined(self: *const Entry) bool {
            return self.count > 1;
        }

        pub fn format(self: *const Entry, writer: *std.Io.Writer) std.Io.Writer.Error!void {
            try writer.writeAll(self.info.schema_name);
            if (self.number != 0) {
                try writer.print("{}", .{self.number});
            }
        }
    };

    fn collect(self: *Self, info: *const TypeInfo) void {
        if (isDefinable(info)) {
            for (self.entries.asSlice()) |*entry| {
                if (entry.info == info) {
                    entry.count += 1;
                    return;
                }
            }
            self.entries.append(.{ .info = info, .count = 1, .number = 0 }) catch {};
        }
        switch (info.kind) {
            .void, .primitive_value, .@"enum", .@"packed", .custom => {},
            .optional => |*optional| self.collect(optional.payload),
            .array => |*array| self.collect(array.element),
            .tuple => |*tuple| for (tuple.fields) |*field| self.collect(field.info),
            .@"struct" => |*@"struct"| for (@"struct".fields) |*field| self.collect(field.info),
            .@"union" => |*@"union"| for (@"union".variants) |variant| self.collect(variant),
            .bounded_array => |*array| if (!array.is_string) self.collect(array.element),
            .slice => |*slice| if (!slice.is_string) self.collect(slice.element),
            .enum_array => |*array| for (array.entries) |_| self.collect(array.value),
        }
    }

    fn assignNumbers(self: *Self) void {
        const entries = self.entries.asSlice();
        for (entries, 0..) |*entry, index| {
            if (!entry.isDefined()) {
                continue;
            }
            var same_name_count: usize = 0;
            for (entries[0..index]) |*previous| {
                if (previous.isDefined() and std.mem.eql(u8, previous.info.schema_name, entry.info.schema_name)) {
                    same_name_count += 1;
                }
            }
            entry.number = if (same_name_count == 0) 0 else same_name_count + 1;
        }
    }

    fn find(self: *const Self, info: *const TypeInfo) ?*const Entry {
        for (self.entries.asSlice()) |*entry| {
            if (entry.info == info) {
                return if (entry.isDefined()) entry else null;
            }
        }
        return null;
    }

    fn isEmpty(self: *const Self) bool {
        for (self.entries.asSlice()) |*entry| {
            if (entry.isDefined()) {
                return false;
            }
        }
        return true;
    }

    fn isDefinable(info: *const TypeInfo) bool {
        return switch (info.kind) {
            .void => false,
            .primitive_value => |ops| ops.schema != .boolean,
            else => true,
        };
    }
};

fn writeSchemaDefault(object: *SchemaContainer, info: *const TypeInfo, default_pointer: *const anyopaque) anyerror!void {
    object.key("default") catch |err| {
        misc.error_context.append("Failed to write default keyword.", .{});
        return err;
    };
    writeValue(object.writer, info, default_pointer, &object.inner_whitespace) catch |err| {
        misc.error_context.append("Failed to write default value.", .{});
        return err;
    };
}

fn writeSchemaKeywords(
    object: *SchemaContainer,
    info: *const TypeInfo,
    default_pointer: ?*const anyopaque,
    options: *const JsonSchemaOptions,
    definitions: ?*const SchemaDefinitions,
) anyerror!void {
    const writer = object.writer;
    const inner_whitespace = &object.inner_whitespace;
    switch (info.kind) {
        .void => object.stringKeyword("type", "object") catch |err| {
            misc.error_context.append("Failed to write void schema.", .{});
            return err;
        },
        .primitive_value => |ops| switch (ops.schema) {
            .boolean => object.stringKeyword("type", "boolean") catch |err| {
                misc.error_context.append("Failed to write boolean schema.", .{});
                return err;
            },
            .integer => |*integer| {
                errdefer misc.error_context.append("Failed to write integer schema.", .{});
                try object.stringKeyword("type", "integer");
                try object.rawKeyword("minimum", integer.minimum);
                try object.rawKeyword("maximum", integer.maximum);
            },
            .number => {
                errdefer misc.error_context.append("Failed to write number schema.", .{});
                try object.key("anyOf");
                var any_of = try SchemaContainer.beginArray(writer, inner_whitespace);
                try any_of.next();
                var number = try SchemaContainer.beginObject(writer, &any_of.inner_whitespace);
                try number.stringKeyword("type", "number");
                try number.end();
                try any_of.next();
                var non_finite = try SchemaContainer.beginObject(writer, &any_of.inner_whitespace);
                try non_finite.stringsKeyword("enum", &.{ "NaN", "Infinity", "-Infinity" });
                try non_finite.end();
                try any_of.end();
            },
        },
        .@"enum" => |*@"enum"| object.stringsKeyword("enum", @"enum".names) catch |err| {
            misc.error_context.append("Failed to write enum schema.", .{});
            return err;
        },
        .optional => |*optional| {
            const default_payload_pointer = if (default_pointer) |pointer| block: {
                if (!optional.ops.isSome(pointer)) {
                    break :block null;
                }
                break :block optional.ops.getPayload(@constCast(pointer));
            } else null;
            errdefer misc.error_context.append("Failed to write optional schema.", .{});
            try object.key("anyOf");
            var any_of = try SchemaContainer.beginArray(writer, inner_whitespace);
            try any_of.next();
            writeSchema(writer, optional.payload, &any_of.inner_whitespace, default_payload_pointer, false, options, definitions) catch |err| {
                misc.error_context.append("Failed to write optional's payload schema.", .{});
                return err;
            };
            try any_of.next();
            var null_schema = try SchemaContainer.beginObject(writer, &any_of.inner_whitespace);
            try null_schema.stringKeyword("type", "null");
            try null_schema.end();
            try any_of.end();
        },
        .array => |*array| {
            errdefer misc.error_context.append("Failed to write array schema.", .{});
            try object.stringKeyword("type", "array");
            try object.key("items");
            writeSchema(writer, array.element, inner_whitespace, null, false, options, definitions) catch |err| {
                misc.error_context.append("Failed to write array element schema.", .{});
                return err;
            };
            try object.integerKeyword("minItems", array.len);
            try object.integerKeyword("maxItems", array.len);
        },
        .tuple => |*tuple| {
            errdefer misc.error_context.append("Failed to write tuple schema.", .{});
            try object.stringKeyword("type", "array");
            if (tuple.fields.len > 0) {
                try object.key("prefixItems");
                var prefix_items = try SchemaContainer.beginArray(writer, inner_whitespace);
                for (tuple.fields, 0..) |*field, index| {
                    errdefer misc.error_context.append("Failed to write tuple field schema at index: {}", .{index});
                    try prefix_items.next();
                    const default_field_pointer = if (default_pointer) |pointer| offsetConstPointer(pointer, field.offset) else null;
                    try writeSchema(writer, field.info, &prefix_items.inner_whitespace, default_field_pointer, false, options, definitions);
                }
                try prefix_items.end();
            }
            try object.integerKeyword("minItems", tuple.fields.len);
            try object.integerKeyword("maxItems", tuple.fields.len);
        },
        .@"struct" => |*@"struct"| {
            errdefer misc.error_context.append("Failed to write struct schema.", .{});
            try object.stringKeyword("type", "object");
            try object.key("properties");
            var properties = try SchemaContainer.beginObject(writer, inner_whitespace);
            for (@"struct".fields) |*field| {
                errdefer misc.error_context.append("Failed to write struct field schema: {s}", .{field.name});
                try properties.key(field.name);
                const default_field_pointer = if (default_pointer) |pointer| block: {
                    break :block offsetConstPointer(pointer, field.offset);
                } else field.default_value;
                const is_default_annotated = default_pointer == null;
                try writeSchema(
                    writer,
                    field.info,
                    &properties.inner_whitespace,
                    default_field_pointer,
                    is_default_annotated,
                    options,
                    definitions,
                );
            }
            try properties.end();
            switch (options.required_fields) {
                .without_default => if (default_pointer != null) return,
                .all => {},
            }
            var required: ?SchemaContainer = null;
            for (@"struct".fields) |*field| {
                const is_required = switch (options.required_fields) {
                    .without_default => field.default_value == null,
                    .all => true,
                };
                if (!is_required) {
                    continue;
                }
                if (required == null) {
                    try object.key("required");
                    required = try SchemaContainer.beginArray(writer, inner_whitespace);
                }
                try required.?.next();
                std.json.Stringify.encodeJsonString(field.name, .{}, writer) catch |err| {
                    misc.error_context.new("Failed to write required field name: {s}", .{field.name});
                    return err;
                };
            }
            if (required) |*array| {
                try array.end();
            }
        },
        .@"union" => |*@"union"| {
            errdefer misc.error_context.append("Failed to write union schema.", .{});
            const default_field_index = if (default_pointer) |pointer| @"union".ops.getActiveFieldIndex(pointer) else null;
            try object.key("anyOf");
            var any_of = try SchemaContainer.beginArray(writer, inner_whitespace);
            for (@"union".names, @"union".variants, 0..) |name, variant, index| {
                errdefer misc.error_context.append("Failed to write union variant schema: {s}", .{name});
                try any_of.next();
                var variant_object = try SchemaContainer.beginObject(writer, &any_of.inner_whitespace);
                try variant_object.stringKeyword("type", "object");
                try variant_object.key("properties");
                var properties = try SchemaContainer.beginObject(writer, &variant_object.inner_whitespace);
                try properties.key(name);
                const default_payload_pointer = if (default_field_index == index) block: {
                    break :block @"union".ops.getFieldPointer(@constCast(default_pointer.?), index);
                } else null;
                try writeSchema(writer, variant, &properties.inner_whitespace, default_payload_pointer, false, options, definitions);
                try properties.end();
                try variant_object.stringsKeyword("required", &.{name});
                try variant_object.rawKeyword("additionalProperties", "false");
                try variant_object.end();
            }
            try any_of.end();
        },
        .@"packed" => |ops| ops.writeSchemaKeywords(object, default_pointer, options, definitions) catch |err| {
            misc.error_context.append("Failed to write packed schema keywords.", .{});
            return err;
        },
        .bounded_array => |*array| {
            errdefer misc.error_context.append("Failed to write bounded array schema.", .{});
            if (array.is_string) {
                try object.stringKeyword("type", "string");
                try object.integerKeyword("maxLength", array.max_len);
                return;
            }
            try object.stringKeyword("type", "array");
            try object.key("items");
            writeSchema(writer, array.element, inner_whitespace, null, false, options, definitions) catch |err| {
                misc.error_context.append("Failed to write bounded array element schema.", .{});
                return err;
            };
            try object.integerKeyword("maxItems", array.max_len);
        },
        .slice => |*slice| {
            errdefer misc.error_context.append("Failed to write slice schema.", .{});
            if (slice.is_string) {
                try object.stringKeyword("type", "string");
                return;
            }
            try object.stringKeyword("type", "array");
            try object.key("items");
            writeSchema(writer, slice.element, inner_whitespace, null, false, options, definitions) catch |err| {
                misc.error_context.append("Failed to write slice element schema.", .{});
                return err;
            };
        },
        .enum_array => |*array| {
            errdefer misc.error_context.append("Failed to write enum array schema.", .{});
            try object.stringKeyword("type", "object");
            try object.key("properties");
            var properties = try SchemaContainer.beginObject(writer, inner_whitespace);
            for (array.entries) |*entry| {
                errdefer misc.error_context.append("Failed to write enum array entry schema: {s}", .{entry.name});
                try properties.key(entry.name);
                const default_entry_pointer = if (default_pointer) |pointer| offsetConstPointer(pointer, entry.offset) else null;
                try writeSchema(writer, array.value, &properties.inner_whitespace, default_entry_pointer, false, options, definitions);
            }
            try properties.end();
            switch (options.required_fields) {
                .without_default => if (default_pointer != null) return,
                .all => {},
            }
            if (array.entries.len == 0) {
                return;
            }
            try object.key("required");
            var required = try SchemaContainer.beginArray(writer, inner_whitespace);
            for (array.entries) |*entry| {
                try required.next();
                std.json.Stringify.encodeJsonString(entry.name, .{}, writer) catch |err| {
                    misc.error_context.new("Failed to write required entry name: {s}", .{entry.name});
                    return err;
                };
            }
            try required.end();
        },
        .custom => unreachable,
    }
}

const SchemaContainer = struct {
    writer: *std.Io.Writer,
    whitespace: *const JsonWhitespace,
    inner_whitespace: JsonWhitespace,
    end_token: u8,
    is_empty: bool,

    const Self = @This();

    fn beginObject(writer: *std.Io.Writer, whitespace: *const JsonWhitespace) !Self {
        return begin(writer, whitespace, '{', '}');
    }

    fn beginArray(writer: *std.Io.Writer, whitespace: *const JsonWhitespace) !Self {
        return begin(writer, whitespace, '[', ']');
    }

    fn begin(writer: *std.Io.Writer, whitespace: *const JsonWhitespace, begin_token: u8, end_token: u8) !Self {
        writer.writeByte(begin_token) catch |err| {
            misc.error_context.new("Failed to write begin token.", .{});
            return err;
        };
        return .{
            .writer = writer,
            .whitespace = whitespace,
            .inner_whitespace = whitespace.indented(),
            .end_token = end_token,
            .is_empty = true,
        };
    }

    fn next(self: *Self) !void {
        if (!self.is_empty) {
            self.writer.writeByte(',') catch |err| {
                misc.error_context.new("Failed to write separator.", .{});
                return err;
            };
        }
        self.inner_whitespace.write(self.writer) catch |err| {
            misc.error_context.append("Failed to write separator whitespace.", .{});
            return err;
        };
        self.is_empty = false;
    }

    fn key(self: *Self, name: []const u8) !void {
        self.next() catch |err| {
            misc.error_context.append("Failed to write key separator.", .{});
            return err;
        };
        std.json.Stringify.encodeJsonString(name, .{}, self.writer) catch |err| {
            misc.error_context.new("Failed to write key: {s}", .{name});
            return err;
        };
        self.writer.writeByte(':') catch |err| {
            misc.error_context.new("Failed to write key value separator.", .{});
            return err;
        };
        self.inner_whitespace.writeSpace(self.writer) catch |err| {
            misc.error_context.append("Failed to write key value whitespace.", .{});
            return err;
        };
    }

    fn rawKeyword(self: *Self, name: []const u8, raw_value: []const u8) !void {
        self.key(name) catch |err| {
            misc.error_context.append("Failed to write keyword name.", .{});
            return err;
        };
        self.writer.writeAll(raw_value) catch |err| {
            misc.error_context.new("Failed to write keyword value: {s}", .{raw_value});
            return err;
        };
    }

    fn integerKeyword(self: *Self, name: []const u8, value: usize) !void {
        self.key(name) catch |err| {
            misc.error_context.append("Failed to write keyword name.", .{});
            return err;
        };
        self.writer.print("{}", .{value}) catch |err| {
            misc.error_context.new("Failed to write keyword value: {}", .{value});
            return err;
        };
    }

    fn stringKeyword(self: *Self, name: []const u8, value: []const u8) !void {
        self.key(name) catch |err| {
            misc.error_context.append("Failed to write keyword name.", .{});
            return err;
        };
        std.json.Stringify.encodeJsonString(value, .{}, self.writer) catch |err| {
            misc.error_context.new("Failed to write keyword value: {s}", .{value});
            return err;
        };
    }

    fn stringsKeyword(self: *Self, name: []const u8, values: []const [:0]const u8) !void {
        self.key(name) catch |err| {
            misc.error_context.append("Failed to write keyword name.", .{});
            return err;
        };
        var array = beginArray(self.writer, &self.inner_whitespace) catch |err| {
            misc.error_context.append("Failed to begin keyword array.", .{});
            return err;
        };
        for (values) |value| {
            array.next() catch |err| {
                misc.error_context.append("Failed to write keyword array separator.", .{});
                return err;
            };
            std.json.Stringify.encodeJsonString(value, .{}, self.writer) catch |err| {
                misc.error_context.new("Failed to write keyword array value: {s}", .{value});
                return err;
            };
        }
        array.end() catch |err| {
            misc.error_context.append("Failed to end keyword array.", .{});
            return err;
        };
    }

    fn end(self: *const Self) !void {
        if (!self.is_empty) {
            self.whitespace.write(self.writer) catch |err| {
                misc.error_context.append("Failed to write end token whitespace.", .{});
                return err;
            };
        }
        self.writer.writeByte(self.end_token) catch |err| {
            misc.error_context.new("Failed to write end token.", .{});
            return err;
        };
    }
};

fn readValue(
    reader: *std.json.Reader,
    allocator: std.mem.Allocator,
    info: *const TypeInfo,
    value_pointer: *anyopaque,
    default_pointer: ?*const anyopaque,
    options: *const JsonReadOptions,
) anyerror!void {
    const start_height = reader.stackHeight();
    readValueWithoutFallback(reader, allocator, info, value_pointer, default_pointer, options) catch |err| {
        const read_err = switch (err) {
            error.OutOfMemory => error.ValueTooLong,
            else => err,
        };
        recoverFromReadError(reader, read_err, start_height, default_pointer != null, options) catch |recover_err| {
            misc.error_context.append("Failed to recover from read error.", .{});
            return switch (recover_err) {
                error.OutOfMemory => error.ValueTooLong,
                else => recover_err,
            };
        };
        copyBytes(value_pointer, default_pointer.?, info.size);
    };
    if (info.sanitize) |sanitize| {
        sanitize(value_pointer);
    }
}

fn recoverFromReadError(
    reader: *std.json.Reader,
    err: anyerror,
    start_height: usize,
    has_default: bool,
    options: *const JsonReadOptions,
) !void {
    switch (options.invalid_value) {
        .use_default => {},
        .fail => return err,
    }
    if (reader.stackHeight() != start_height) {
        reader.skipUntilStackHeight(start_height) catch |skip_err| {
            misc.error_context.new("Failed to skip the invalid value.", .{});
            return skip_err;
        };
    }
    if (has_default) {
        misc.error_context.append("Falling back to default value.", .{});
        if (!builtin.is_test) {
            misc.error_context.logWarning(err);
        }
    } else {
        misc.error_context.append("No default value to fall back to.", .{});
        return err;
    }
}

fn readValueWithoutFallback(
    reader: *std.json.Reader,
    allocator: std.mem.Allocator,
    info: *const TypeInfo,
    value_pointer: *anyopaque,
    default_pointer: ?*const anyopaque,
    options: *const JsonReadOptions,
) anyerror!void {
    switch (info.kind) {
        .slice => unreachable,
        .void => readVoid(reader) catch |err| {
            misc.error_context.append("Failed to read void.", .{});
            return err;
        },
        .primitive_value => |ops| ops.read(reader, allocator, value_pointer) catch |err| {
            misc.error_context.append("Failed to read primitive value.", .{});
            return err;
        },
        .@"enum" => |*@"enum"| {
            const index = readEnumIndex(reader, allocator, @"enum".names, @"enum".aliases) catch |err| {
                misc.error_context.append("Failed to read enum value.", .{});
                return err;
            };
            @"enum".ops.setIndex(value_pointer, index);
        },
        .optional => |*optional| {
            const ops = optional.ops;
            const token_type = reader.peekNextTokenType() catch |err| {
                misc.error_context.new("Failed to peek optional token type.", .{});
                return err;
            };
            if (token_type == .null) {
                _ = reader.next() catch |err| {
                    misc.error_context.new("Failed to read null token.", .{});
                    return err;
                };
                ops.setNull(value_pointer);
                return;
            }
            const default_payload_pointer = if (default_pointer) |pointer| block: {
                if (!ops.isSome(pointer)) {
                    break :block null;
                }
                break :block ops.getPayload(@constCast(pointer));
            } else null;
            ops.setSome(value_pointer);
            const payload_pointer = ops.getPayload(value_pointer);
            readValue(reader, allocator, optional.payload, payload_pointer, default_payload_pointer, options) catch |err| {
                misc.error_context.append("Failed to read optional's payload.", .{});
                return err;
            };
        },
        .array => |*array| {
            const begin_token = reader.next() catch |err| {
                misc.error_context.new("Failed to read array begin token.", .{});
                return err;
            };
            if (begin_token != .array_begin) {
                misc.error_context.new("Expected array begin token but got: {s}", .{@tagName(begin_token)});
                return error.UnexpectedToken;
            }
            if (default_pointer) |pointer| {
                copyBytes(value_pointer, pointer, info.size);
            }
            var index: usize = 0;
            while (true) {
                errdefer misc.error_context.append("Failed to read array element at index: {}", .{index});
                const token_type = reader.peekNextTokenType() catch |err| {
                    misc.error_context.new("Failed to peek element token type.", .{});
                    return err;
                };
                if (token_type == .array_end) {
                    break;
                }
                if (index < array.len) {
                    const offset = index * array.element.size;
                    const default_element_pointer = if (default_pointer) |pointer| block: {
                        break :block offsetConstPointer(pointer, offset);
                    } else null;
                    const element_pointer = offsetPointer(value_pointer, offset);
                    readValue(reader, allocator, array.element, element_pointer, default_element_pointer, options) catch |err| {
                        misc.error_context.append("Failed to read element value.", .{});
                        return err;
                    };
                } else {
                    switch (options.too_long) {
                        .truncate => {},
                        .fail => {
                            misc.error_context.new("JSON array is longer than the expected length: {}", .{array.len});
                            return error.TooLong;
                        },
                    }
                    reader.skipValue() catch |err| {
                        misc.error_context.new("Failed to skip element value.", .{});
                        return err;
                    };
                }
                index += 1;
            }
            _ = reader.next() catch |err| {
                misc.error_context.new("Failed to read array end token.", .{});
                return err;
            };
            if (index < array.len and (default_pointer == null or options.too_short == .fail)) {
                misc.error_context.new("JSON array ended early with length: {}", .{index});
                return error.EarlyEnd;
            }
            if (array.element.sanitize) |sanitize| {
                for (@min(index, array.len)..array.len) |default_index| {
                    sanitize(offsetPointer(value_pointer, default_index * array.element.size));
                }
            }
        },
        .tuple => |*tuple| {
            const begin_token = reader.next() catch |err| {
                misc.error_context.new("Failed to read tuple begin token.", .{});
                return err;
            };
            if (begin_token != .array_begin) {
                misc.error_context.new("Expected array begin token but got: {s}", .{@tagName(begin_token)});
                return error.UnexpectedToken;
            }
            if (default_pointer) |pointer| {
                copyBytes(value_pointer, pointer, info.size);
            }
            var index: usize = 0;
            for (tuple.fields) |*field| {
                errdefer misc.error_context.append("Failed to read tuple field: {}", .{index});
                const token_type = reader.peekNextTokenType() catch |err| {
                    misc.error_context.new("Failed to peek field token type.", .{});
                    return err;
                };
                if (token_type == .array_end) {
                    break;
                }
                const default_field_pointer = if (default_pointer) |pointer| block: {
                    break :block offsetConstPointer(pointer, field.offset);
                } else null;
                const field_pointer = offsetPointer(value_pointer, field.offset);
                readValue(reader, allocator, field.info, field_pointer, default_field_pointer, options) catch |err| {
                    misc.error_context.append("Failed to read field value.", .{});
                    return err;
                };
                index += 1;
            }
            while (true) {
                errdefer misc.error_context.append("Failed to skip tuple field: {}", .{index});
                const token_type = reader.peekNextTokenType() catch |err| {
                    misc.error_context.new("Failed to peek field token type.", .{});
                    return err;
                };
                if (token_type == .array_end) {
                    break;
                }
                switch (options.too_long) {
                    .truncate => {},
                    .fail => {
                        misc.error_context.new("JSON array is longer than the expected length: {}", .{tuple.fields.len});
                        return error.TooLong;
                    },
                }
                reader.skipValue() catch |err| {
                    misc.error_context.new("Failed to skip field value.", .{});
                    return err;
                };
                index += 1;
            }
            _ = reader.next() catch |err| {
                misc.error_context.new("Failed to read tuple end token.", .{});
                return err;
            };
            if (index < tuple.fields.len and (default_pointer == null or options.too_short == .fail)) {
                misc.error_context.new("JSON array ended early with length: {}", .{index});
                return error.EarlyEnd;
            }
            for (tuple.fields[@min(index, tuple.fields.len)..]) |*field| {
                if (field.info.sanitize) |sanitize| {
                    sanitize(offsetPointer(value_pointer, field.offset));
                }
            }
        },
        .@"struct" => |*@"struct"| {
            const begin_token = reader.next() catch |err| {
                misc.error_context.new("Failed to read struct begin token.", .{});
                return err;
            };
            if (begin_token != .object_begin) {
                misc.error_context.new("Expected object begin token but got: {s}", .{@tagName(begin_token)});
                return error.UnexpectedToken;
            }
            if (default_pointer) |pointer| {
                copyBytes(value_pointer, pointer, info.size);
            }
            var found_fields_buffer: [max_object_fields]bool = undefined;
            const found_fields = found_fields_buffer[0..@"struct".fields.len];
            @memset(found_fields, false);
            while (true) {
                const token = reader.nextAllocMax(allocator, .alloc_always, buffer_size) catch |err| {
                    misc.error_context.new("Failed to read next struct field token.", .{});
                    return err;
                };
                var is_token_freed = false;
                defer if (!is_token_freed) {
                    freeIfAllocated(allocator, token);
                    is_token_freed = true;
                };
                const key = switch (token) {
                    .allocated_string => |string| string,
                    .object_end => break,
                    else => {
                        misc.error_context.new("Expected string or object end token but got: {s}", .{@tagName(token)});
                        return error.UnexpectedToken;
                    },
                };
                var field_found = false;
                for (@"struct".fields, found_fields) |*field, *found| {
                    if (isNameOrAlias(key, field.name, field.aliases)) {
                        if (!is_token_freed) { // Field name is not needed while parsing the field value.
                            freeIfAllocated(allocator, token);
                            is_token_freed = true;
                        }
                        const default_field_pointer = if (default_pointer) |pointer| block: {
                            break :block offsetConstPointer(pointer, field.offset);
                        } else field.default_value;
                        const field_pointer = offsetPointer(value_pointer, field.offset);
                        readValue(reader, allocator, field.info, field_pointer, default_field_pointer, options) catch |err| {
                            misc.error_context.append("Failed to read field value: {s}", .{field.name});
                            return err;
                        };
                        field_found = true;
                        found.* = true;
                        break;
                    }
                }
                if (!field_found) {
                    reader.skipValue() catch |err| {
                        misc.error_context.new("Failed to skip field value: {s}", .{key});
                        return err;
                    };
                }
            }
            for (@"struct".fields, found_fields) |*field, found| {
                if (!found) {
                    const default_field_pointer = if (default_pointer) |pointer| block: {
                        break :block offsetConstPointer(pointer, field.offset);
                    } else field.default_value;
                    const pointer = default_field_pointer orelse {
                        misc.error_context.new("Failed to find struct field inside JSON object: {s}", .{field.name});
                        return error.FieldNotFound;
                    };
                    const field_pointer = offsetPointer(value_pointer, field.offset);
                    copyBytes(field_pointer, pointer, field.info.size);
                    if (field.info.sanitize) |sanitize| {
                        sanitize(field_pointer);
                    }
                }
            }
        },
        .@"union" => |*@"union"| {
            const ops = @"union".ops;
            const begin_token = reader.next() catch |err| {
                misc.error_context.new("Failed to read union begin token.", .{});
                return err;
            };
            if (begin_token != .object_begin) {
                misc.error_context.new("Expected object begin token but got: {s}", .{@tagName(begin_token)});
                return error.UnexpectedToken;
            }
            const field_index = readEnumIndex(reader, allocator, @"union".names, @"union".aliases) catch |err| {
                misc.error_context.append("Failed to read union's tag. ({s})", .{@"union".tag_type_name});
                return err;
            };
            ops.setActiveField(value_pointer, field_index);
            const default_field_index = if (default_pointer) |pointer| ops.getActiveFieldIndex(pointer) else null;
            const default_payload_pointer = if (default_field_index == field_index) block: {
                break :block ops.getFieldPointer(@constCast(default_pointer.?), field_index);
            } else null;
            const payload_pointer = ops.getFieldPointer(value_pointer, field_index);
            const variant = @"union".variants[field_index];
            readValue(reader, allocator, variant, payload_pointer, default_payload_pointer, options) catch |err| {
                misc.error_context.append("Failed to read union's payload.", .{});
                return err;
            };
            const end_token = reader.next() catch |err| {
                misc.error_context.new("Failed to read union end token.", .{});
                return err;
            };
            if (end_token != .object_end) {
                misc.error_context.new("Expected object end token but got: {s}", .{@tagName(end_token)});
                return error.UnexpectedToken;
            }
        },
        .@"packed" => |ops| ops.read(reader, allocator, value_pointer, default_pointer, options) catch |err| {
            misc.error_context.append("Failed to read packed value.", .{});
            return err;
        },
        .bounded_array => |*array| {
            const ops = array.ops;
            if (array.is_string) {
                const token = reader.nextAllocMax(allocator, .alloc_always, buffer_size) catch |err| {
                    misc.error_context.new("Failed to read bounded string token.", .{});
                    return err;
                };
                defer freeIfAllocated(allocator, token);
                const string = switch (token) {
                    .allocated_string => |string| string,
                    else => {
                        misc.error_context.new("Expected a string token but got: {s}", .{@tagName(token)});
                        return error.UnexpectedToken;
                    },
                };
                if (string.len > array.max_len) {
                    switch (options.too_long) {
                        .truncate => {},
                        .fail => {
                            misc.error_context.new("JSON string is longer than the maximum length: {}", .{array.max_len});
                            return error.TooLong;
                        },
                    }
                }
                ops.setStringTrimmed(value_pointer, string);
                return;
            }
            const begin_token = reader.next() catch |err| {
                misc.error_context.new("Failed to read bounded array begin token.", .{});
                return err;
            };
            if (begin_token != .array_begin) {
                misc.error_context.new("Expected array begin token but got: {s}", .{@tagName(begin_token)});
                return error.UnexpectedToken;
            }
            const default_len = if (default_pointer) |pointer| ops.getLen(pointer) else 0;
            const buffer_pointer = offsetPointer(value_pointer, array.buffer_offset);
            ops.setEmpty(value_pointer);
            var len: usize = 0;
            var index: usize = 0;
            while (true) {
                errdefer misc.error_context.append("Failed to read bounded array element at index: {}", .{index});
                const token_type = reader.peekNextTokenType() catch |err| {
                    misc.error_context.new("Failed to peek element token type.", .{});
                    return err;
                };
                if (token_type == .array_end) {
                    break;
                }
                if (len < array.max_len) {
                    const offset = len * array.element.size;
                    const default_element_pointer = if (index < default_len) block: {
                        const default_buffer_pointer = offsetConstPointer(default_pointer.?, array.buffer_offset);
                        break :block offsetConstPointer(default_buffer_pointer, index * array.element.size);
                    } else null;
                    const element_pointer = offsetPointer(buffer_pointer, offset);
                    readValue(reader, allocator, array.element, element_pointer, default_element_pointer, options) catch |err| {
                        misc.error_context.append("Failed to read element value.", .{});
                        return err;
                    };
                    len += 1;
                    ops.setLen(value_pointer, len);
                } else {
                    switch (options.too_long) {
                        .truncate => {},
                        .fail => {
                            misc.error_context.new("JSON array is longer than the maximum length: {}", .{array.max_len});
                            return error.TooLong;
                        },
                    }
                    reader.skipValue() catch |err| {
                        misc.error_context.new("Failed to skip element value.", .{});
                        return err;
                    };
                }
                index += 1;
            }
            _ = reader.next() catch |err| {
                misc.error_context.new("Failed to read bounded array end token.", .{});
                return err;
            };
        },
        .enum_array => |*array| {
            const begin_token = reader.next() catch |err| {
                misc.error_context.new("Failed to read enum array begin token.", .{});
                return err;
            };
            if (begin_token != .object_begin) {
                misc.error_context.new("Expected object begin token but got: {s}", .{@tagName(begin_token)});
                return error.UnexpectedToken;
            }
            if (default_pointer) |pointer| {
                copyBytes(value_pointer, pointer, info.size);
            }
            var found_keys_buffer: [max_object_fields]bool = undefined;
            const found_keys = found_keys_buffer[0..array.entries.len];
            @memset(found_keys, false);
            while (true) {
                const token = reader.nextAllocMax(allocator, .alloc_always, buffer_size) catch |err| {
                    misc.error_context.new("Failed to read next enum array entry token.", .{});
                    return err;
                };
                var is_token_freed = false;
                defer if (!is_token_freed) {
                    freeIfAllocated(allocator, token);
                    is_token_freed = true;
                };
                const key_name = switch (token) {
                    .allocated_string => |string| string,
                    .object_end => break,
                    else => {
                        misc.error_context.new("Expected string or object end token but got: {s}", .{@tagName(token)});
                        return error.UnexpectedToken;
                    },
                };
                var key_found = false;
                for (array.entries, found_keys) |*entry, *found| {
                    if (isNameOrAlias(key_name, entry.name, entry.aliases)) {
                        errdefer misc.error_context.append("Failed to read enum array entry: {s}", .{entry.name});
                        if (!is_token_freed) { // Key name is not needed while parsing the value.
                            freeIfAllocated(allocator, token);
                            is_token_freed = true;
                        }
                        const default_entry_pointer = if (default_pointer) |pointer| block: {
                            break :block offsetConstPointer(pointer, entry.offset);
                        } else null;
                        const entry_pointer = offsetPointer(value_pointer, entry.offset);
                        readValue(reader, allocator, array.value, entry_pointer, default_entry_pointer, options) catch |err| {
                            misc.error_context.append("Failed to read entry value.", .{});
                            return err;
                        };
                        key_found = true;
                        found.* = true;
                        break;
                    }
                }
                if (!key_found) {
                    reader.skipValue() catch |err| {
                        misc.error_context.new("Failed to skip enum array entry value: {s}", .{key_name});
                        return err;
                    };
                }
            }
            for (array.entries, found_keys) |*entry, found| {
                if (!found) {
                    if (default_pointer == null) {
                        misc.error_context.new("Failed to find enum array entry inside JSON object: {s}", .{entry.name});
                        return error.EntryNotFound;
                    }
                    if (array.value.sanitize) |sanitize| {
                        sanitize(offsetPointer(value_pointer, entry.offset));
                    }
                }
            }
        },
        .custom => |ops| ops.read(reader, allocator, value_pointer, default_pointer, options) catch |err| {
            misc.error_context.append("Failed to read custom value.", .{});
            return err;
        },
    }
}

fn readEnumIndex(
    reader: *std.json.Reader,
    allocator: std.mem.Allocator,
    names: []const [:0]const u8,
    aliases: []const []const [:0]const u8,
) !usize {
    const token = reader.nextAllocMax(allocator, .alloc_always, buffer_size) catch |err| {
        misc.error_context.new("Failed to read enum value token.", .{});
        return err;
    };
    defer freeIfAllocated(allocator, token);
    const string = switch (token) {
        .allocated_string => |string| string,
        else => {
            misc.error_context.new("Expected a string token but got: {s}", .{@tagName(token)});
            return error.UnexpectedToken;
        },
    };
    for (names, aliases, 0..) |name, name_aliases, index| {
        if (isNameOrAlias(string, name, name_aliases)) {
            return index;
        }
    }
    misc.error_context.new("Invalid enum value: {s}", .{string});
    return error.InvalidEnumValue;
}

fn isNameOrAlias(string: []const u8, name: []const u8, aliases: []const [:0]const u8) bool {
    if (std.mem.eql(u8, name, string)) {
        return true;
    }
    for (aliases) |alias| {
        if (std.mem.eql(u8, alias, string)) {
            return true;
        }
    }
    return false;
}

fn getAllFieldAliases(Type: type) []const []const [:0]const u8 {
    comptime {
        const field_names = std.meta.fieldNames(Type);
        var aliases: [field_names.len][]const [:0]const u8 = undefined;
        for (field_names, &aliases) |field_name, *field_aliases| {
            field_aliases.* = misc.getFieldAliases(Type, field_name);
        }
        const final_aliases = aliases;
        return &final_aliases;
    }
}

fn copyBytes(destination: *anyopaque, source: *const anyopaque, size: usize) void {
    const destination_bytes: [*]u8 = @ptrCast(destination);
    const source_bytes: [*]const u8 = @ptrCast(source);
    @memcpy(destination_bytes[0..size], source_bytes[0..size]);
}

fn offsetPointer(pointer: *anyopaque, offset: usize) *anyopaque {
    const bytes: [*]u8 = @ptrCast(pointer);
    return @ptrCast(bytes + offset);
}

fn offsetConstPointer(pointer: *const anyopaque, offset: usize) *const anyopaque {
    const bytes: [*]const u8 = @ptrCast(pointer);
    return @ptrCast(bytes + offset);
}

fn writeVoid(writer: *std.Io.Writer) !void {
    writer.writeAll("{}") catch |err| {
        misc.error_context.new("Failed to write void value.", .{});
        return err;
    };
}

fn readVoid(reader: *std.json.Reader) !void {
    const token_type = reader.peekNextTokenType() catch |err| {
        misc.error_context.new("Failed to peek void token type.", .{});
        return err;
    };
    if (token_type != .object_begin) {
        misc.error_context.new("Expected object begin token but got: {s}", .{@tagName(token_type)});
        return error.UnexpectedToken;
    }
    reader.skipValue() catch |err| {
        misc.error_context.new("Failed to skip void value.", .{});
        return err;
    };
}

fn writeBool(writer: *std.Io.Writer, value: bool) !void {
    const string = if (value) "true" else "false";
    writer.writeAll(string) catch |err| {
        misc.error_context.new("Failed to write boolean value: {s}", .{string});
        return err;
    };
}

fn readBool(reader: *std.json.Reader) !bool {
    const token = reader.next() catch |err| {
        misc.error_context.new("Failed to read boolean value token.", .{});
        return err;
    };
    switch (token) {
        .false => return false,
        .true => return true,
        else => {
            misc.error_context.new("Expected true or false token but got: {s}", .{@tagName(token)});
            return error.UnexpectedToken;
        },
    }
}

fn writeInt(writer: *std.Io.Writer, value: anytype) !void {
    writer.print("{}", .{value}) catch |err| {
        misc.error_context.new("Failed to write int value: {}", .{value});
        return err;
    };
}

fn readInt(Type: type, reader: *std.json.Reader, allocator: std.mem.Allocator) !Type {
    const token = reader.nextAllocMax(allocator, .alloc_always, buffer_size) catch |err| {
        misc.error_context.new("Failed to read int value token.", .{});
        return err;
    };
    defer freeIfAllocated(allocator, token);
    const string = switch (token) {
        .allocated_number => |string| string,
        else => {
            misc.error_context.new("Expected a number token but got: {s}", .{@tagName(token)});
            return error.UnexpectedToken;
        },
    };
    return std.fmt.parseInt(Type, string, 10) catch |err| {
        misc.error_context.new("Failed to parse string as integer: {s}", .{string});
        return err;
    };
}

fn writeFloat(writer: *std.Io.Writer, value: anytype) !void {
    if (std.math.isNan(value)) {
        writer.writeAll("\"NaN\"") catch |err| {
            misc.error_context.new("Failed to write NaN float value.", .{});
            return err;
        };
        return;
    }
    if (std.math.isPositiveInf(value)) {
        writer.writeAll("\"Infinity\"") catch |err| {
            misc.error_context.new("Failed to write positive infinity float value.", .{});
            return err;
        };
        return;
    }
    if (std.math.isNegativeInf(value)) {
        writer.writeAll("\"-Infinity\"") catch |err| {
            misc.error_context.new("Failed to write negative infinity float value.", .{});
            return err;
        };
        return;
    }
    writer.print("{}", .{value}) catch |err| {
        misc.error_context.new("Failed to write float value: {}", .{value});
        return err;
    };
}

fn readFloat(Type: type, reader: *std.json.Reader, allocator: std.mem.Allocator) !Type {
    const token = reader.nextAllocMax(allocator, .alloc_always, buffer_size) catch |err| {
        misc.error_context.new("Failed to read float value token.", .{});
        return err;
    };
    defer freeIfAllocated(allocator, token);
    const string = switch (token) {
        .allocated_number, .allocated_string => |string| string,
        else => {
            misc.error_context.new("Expected a number or string token but got: {s}", .{@tagName(token)});
            return error.UnexpectedToken;
        },
    };
    const value = std.fmt.parseFloat(Type, string) catch |err| {
        misc.error_context.new("Failed to parse string as float: {s}", .{string});
        return err;
    };
    switch (token) {
        .allocated_number => if (!std.math.isFinite(value)) {
            misc.error_context.new("Number is outside of the range of {s}: {s}", .{ @typeName(Type), string });
            return error.Overflow;
        },
        .allocated_string => if (std.math.isFinite(value)) {
            misc.error_context.new("Expected a NaN or infinity string but got: {s}", .{string});
            return error.InvalidFloatString;
        },
        else => unreachable,
    }
    return value;
}

fn freeIfAllocated(allocator: std.mem.Allocator, token: std.json.Token) void {
    switch (token) {
        .allocated_number, .allocated_string => |slice| {
            allocator.free(slice);
        },
        else => {},
    }
}

// Reading a slice would need memory that outlives the read, which reading never allocates.
fn assertReadable(comptime Type: type) void {
    if (containsSlice(Type)) {
        @compileError("Values that contain slices can only be written to JSON: " ++ @typeName(Type));
    }
}

fn containsSlice(comptime Type: type) bool {
    if (hasCustomJson(Type)) {
        return false;
    }
    if (isBoundedArray(Type) or isBoundedString(Type)) {
        return containsSlice(Type.Child);
    }
    if (isEnumArray(Type)) {
        return containsSlice(Type.Value);
    }
    return switch (@typeInfo(Type)) {
        .pointer => true,
        .optional => |*optional| containsSlice(optional.child),
        .array => |*array| containsSlice(array.child),
        .@"struct" => |*@"struct"| for (@"struct".field_types) |Field| {
            if (containsSlice(Field)) {
                break true;
            }
        } else false,
        .@"union" => |*@"union"| for (@"union".field_types) |Field| {
            if (containsSlice(Field)) {
                break true;
            }
        } else false,
        else => false,
    };
}

inline fn hasCustomJson(Type: type) bool {
    comptime {
        switch (@typeInfo(Type)) {
            .@"struct", .@"enum", .@"union" => {},
            else => return false,
        }
        const has_write = @hasDecl(Type, "writeJson");
        const has_read = @hasDecl(Type, "readJson");
        const has_schema = @hasDecl(Type, "writeJsonSchema");
        if (has_write != has_read or has_write != has_schema) {
            @compileError(@typeName(Type) ++ " must declare all of writeJson, readJson and writeJsonSchema or none of them.");
        }
        return has_write;
    }
}

inline fn isBoundedArray(Type: type) bool {
    comptime return hasTag(Type, misc.bounded_array_tag);
}

inline fn isBoundedString(Type: type) bool {
    comptime return hasTag(Type, misc.bounded_string_tag);
}

inline fn isEnumArray(Type: type) bool {
    comptime {
        const info = @typeInfo(Type);
        if (info != .@"struct") return false;
        if (!@hasDecl(Type, "Indexer")) return false;
        if (!@hasDecl(Type, "Key")) return false;
        if (!@hasDecl(Type, "Value")) return false;
        if (!@hasDecl(Type, "len")) return false;
        return true;
    }
}

inline fn hasTag(Type: type, comptime tag: type) bool {
    comptime {
        const info = @typeInfo(Type);
        if (info != .@"struct" and info != .@"enum" and info != .@"union") return false;
        if (!@hasDecl(Type, "tag")) return false;
        if (@TypeOf(Type.tag) != type) return false;
        return Type.tag == tag;
    }
}

const TypeInfo = struct {
    size: usize,
    sanitize: ?*const fn (value_pointer: *anyopaque) void,
    kind: Kind,
    schema_name: []const u8,

    pub const Kind = union(enum) {
        void: void,
        primitive_value: *const PrimitiveValueOps,
        @"enum": Enum,
        optional: Optional,
        array: Array,
        tuple: Tuple,
        @"struct": Struct,
        @"union": Union,
        @"packed": *const PackedOps,
        bounded_array: BoundedArray,
        slice: Slice,
        enum_array: EnumArray,
        custom: *const CustomOps,
    };
    pub const Enum = struct {
        names: []const [:0]const u8,
        aliases: []const []const [:0]const u8,
        ops: *const EnumOps,
    };
    pub const Optional = struct {
        payload: *const TypeInfo,
        ops: *const OptionalOps,
    };
    pub const Array = struct {
        len: usize,
        element: *const TypeInfo,
    };
    pub const Slice = struct {
        is_string: bool,
        element: *const TypeInfo,
        ops: *const SliceOps,
    };
    pub const Tuple = struct {
        fields: []const TupleField,
    };
    pub const TupleField = struct {
        offset: usize,
        info: *const TypeInfo,
    };
    pub const Struct = struct {
        fields: []const StructField,
    };
    pub const StructField = struct {
        name: [:0]const u8,
        aliases: []const [:0]const u8,
        offset: usize,
        default_value: ?*const anyopaque,
        info: *const TypeInfo,
    };
    pub const Union = struct {
        tag_type_name: [:0]const u8,
        names: []const [:0]const u8,
        aliases: []const []const [:0]const u8,
        variants: []const *const TypeInfo,
        ops: *const UnionOps,
    };
    pub const BoundedArray = struct {
        max_len: usize,
        buffer_offset: usize,
        is_string: bool,
        element: *const TypeInfo,
        ops: *const BoundedArrayOps,
    };
    pub const EnumArray = struct {
        entries: []const EnumArrayEntry,
        value: *const TypeInfo,
    };
    pub const EnumArrayEntry = struct {
        name: [:0]const u8,
        aliases: []const [:0]const u8,
        offset: usize,
    };

    pub inline fn fromType(Type: type) *const TypeInfo {
        return comptime &Of(Type, Type).info;
    }

    pub inline fn fromTypeWithAliases(Type: type, AliasSource: type) *const TypeInfo {
        return comptime &Of(Type, AliasSource).info;
    }

    fn Of(Type: type, AliasSource: type) type {
        return struct {
            const info = build(Type, AliasSource);
        };
    }

    fn build(Type: type, AliasSource: type) TypeInfo {
        if (hasCustomJson(Type)) {
            return .{
                .size = @sizeOf(Type),
                .schema_name = schemaName(Type),
                .sanitize = misc.getTypeErasedSanitize(Type),
                .kind = .{ .custom = CustomOps.fromType(Type) },
            };
        }
        if (isBoundedArray(Type) or isBoundedString(Type)) {
            return .{
                .size = @sizeOf(Type),
                .schema_name = schemaName(Type),
                .sanitize = misc.getTypeErasedSanitize(Type),
                .kind = .{ .bounded_array = .{
                    .max_len = Type.max_len,
                    .buffer_offset = @offsetOf(Type, "buffer"),
                    .is_string = isBoundedString(Type),
                    .element = fromType(Type.Child),
                    .ops = BoundedArrayOps.fromType(Type),
                } },
            };
        }
        if (isEnumArray(Type)) {
            const key_names = @typeInfo(Type.Key).@"enum".field_names;
            if (key_names.len > max_object_fields) {
                @compileError("Enum array " ++ @typeName(Type) ++ " has too many keys.");
            }
            var entries: [key_names.len]TypeInfo.EnumArrayEntry = undefined;
            for (key_names, &entries) |key_name, *entry| {
                const index = Type.Indexer.indexOf(@field(Type.Key, key_name));
                entry.* = .{
                    .name = key_name,
                    .aliases = misc.getFieldAliases(Type.Key, key_name),
                    .offset = @offsetOf(Type, "values") + (index * @sizeOf(Type.Value)),
                };
            }
            const final_entries = entries;
            return .{
                .size = @sizeOf(Type),
                .schema_name = schemaName(Type),
                .sanitize = misc.getTypeErasedSanitize(Type),
                .kind = .{ .enum_array = .{
                    .entries = &final_entries,
                    .value = fromType(Type.Value),
                } },
            };
        }
        switch (@typeInfo(Type)) {
            .void => return .{ .size = 0, .sanitize = null, .kind = .void, .schema_name = schemaName(Type) },
            .bool, .int, .float => return .{
                .size = @sizeOf(Type),
                .schema_name = schemaName(Type),
                .sanitize = misc.getTypeErasedSanitize(Type),
                .kind = .{ .primitive_value = PrimitiveValueOps.fromType(Type) },
            },
            .@"enum" => |*info| {
                switch (info.mode) {
                    .exhaustive => {},
                    .nonexhaustive => @compileError(
                        "Enum " ++ @typeName(Type) ++ " is nonexhaustive and therefore not supported.",
                    ),
                }
                return .{
                    .size = @sizeOf(Type),
                    .schema_name = schemaName(Type),
                    .sanitize = misc.getTypeErasedSanitize(Type),
                    .kind = .{ .@"enum" = .{
                        .names = info.field_names,
                        .aliases = getAllFieldAliases(Type),
                        .ops = EnumOps.fromType(Type),
                    } },
                };
            },
            .optional => |*info| return .{
                .size = @sizeOf(Type),
                .schema_name = schemaName(Type),
                .sanitize = misc.getTypeErasedSanitize(Type),
                .kind = .{ .optional = .{
                    .payload = fromType(info.child),
                    .ops = OptionalOps.fromType(Type),
                } },
            },
            .array => |*info| return .{
                .size = @sizeOf(Type),
                .schema_name = schemaName(Type),
                .sanitize = misc.getTypeErasedSanitize(Type),
                .kind = .{ .array = .{
                    .len = info.len,
                    .element = fromType(info.child),
                } },
            },
            .pointer => |*info| switch (info.size) {
                .slice => return .{
                    .size = @sizeOf(Type),
                    .schema_name = schemaName(Type),
                    .sanitize = null,
                    .kind = .{ .slice = .{
                        .is_string = info.child == u8,
                        .element = fromType(info.child),
                        .ops = SliceOps.fromType(Type),
                    } },
                },
                else => @compileError("Unsupported pointer type: " ++ @typeName(Type)),
            },
            .@"struct" => |*info| {
                if (info.layout == .@"packed") {
                    return .{
                        .size = @sizeOf(Type),
                        .schema_name = schemaName(Type),
                        .sanitize = misc.getTypeErasedSanitize(Type),
                        .kind = .{ .@"packed" = PackedOps.fromType(Type) },
                    };
                }
                if (info.is_tuple) {
                    var fields: [info.field_names.len]TypeInfo.TupleField = undefined;
                    for (info.field_names, info.field_types, &fields) |field_name, Field, *field| {
                        field.* = .{ .offset = @offsetOf(Type, field_name), .info = fromType(Field) };
                    }
                    const final_fields = fields;
                    return .{
                        .size = @sizeOf(Type),
                        .schema_name = schemaName(Type),
                        .sanitize = misc.getTypeErasedSanitize(Type),
                        .kind = .{ .tuple = .{ .fields = &final_fields } },
                    };
                }
                if (info.field_names.len > max_object_fields) {
                    @compileError("Struct " ++ @typeName(Type) ++ " has too many fields.");
                }
                var fields: [info.field_names.len]TypeInfo.StructField = undefined;
                for (info.field_names, info.field_types, info.field_attrs, &fields) |field_name, Field, attr, *field| {
                    field.* = .{
                        .name = field_name,
                        .aliases = misc.getFieldAliases(AliasSource, field_name),
                        .offset = @offsetOf(Type, field_name),
                        .default_value = attr.default_value_ptr,
                        .info = fromType(Field),
                    };
                }
                const final_fields = fields;
                return .{
                    .size = @sizeOf(Type),
                    .schema_name = schemaName(Type),
                    .sanitize = misc.getTypeErasedSanitize(Type),
                    .kind = .{ .@"struct" = .{ .fields = &final_fields } },
                };
            },
            .@"union" => |*info| {
                const Tag = info.tag_type orelse {
                    @compileError("Union " ++ @typeName(Type) ++ " is not tagged and therefore not serializable.");
                };
                var variants: [info.field_types.len]*const TypeInfo = undefined;
                for (info.field_types, &variants) |Payload, *variant| {
                    variant.* = fromType(Payload);
                }
                const final_variants = variants;
                return .{
                    .size = @sizeOf(Type),
                    .schema_name = schemaName(Type),
                    .sanitize = misc.getTypeErasedSanitize(Type),
                    .kind = .{ .@"union" = .{
                        .tag_type_name = @typeName(Tag),
                        .names = info.field_names,
                        .aliases = getAllFieldAliases(Type),
                        .variants = &final_variants,
                        .ops = UnionOps.fromType(Type),
                    } },
                };
            },
            else => @compileError("Unsupported type: " ++ @typeName(Type)),
        }
    }

    fn schemaName(Type: type) []const u8 {
        comptime {
            return switch (@typeInfo(Type)) {
                .optional => |*optional| "Optional_" ++ schemaName(optional.child),
                .array => |*array| std.fmt.comptimePrint("Array_{}_", .{array.len}) ++ schemaName(array.child),
                .pointer => |*pointer| "Slice_" ++ schemaName(pointer.child),
                else => shortenTypeName(@typeName(Type)),
            };
        }
    }

    fn shortenTypeName(comptime full_name: []const u8) []const u8 {
        comptime {
            var result: []const u8 = "";
            var part: []const u8 = "";
            var path_start: usize = 0;
            for (full_name) |character| {
                if (std.ascii.isAlphanumeric(character) or character == '_') {
                    part = part ++ .{character};
                    continue;
                }
                if (character == '.') {
                    result = result[0..path_start];
                    part = "";
                    continue;
                }
                if (part.len > 0) {
                    result = result ++ (if (result.len > 0) "_" else "") ++ part;
                    part = "";
                }
                if (character == '(' or character == ',' or character == ')') {
                    path_start = result.len;
                }
            }
            if (part.len > 0) {
                result = result ++ (if (result.len > 0) "_" else "") ++ part;
            }
            return result[0..@min(result.len, max_schema_definition_name_len)];
        }
    }
};

const PrimitiveValueOps = struct {
    write: *const fn (writer: *std.Io.Writer, value_pointer: *const anyopaque) anyerror!void,
    read: *const fn (reader: *std.json.Reader, allocator: std.mem.Allocator, value_pointer: *anyopaque) anyerror!void,
    schema: Schema,

    pub const Schema = union(enum) {
        boolean: void,
        integer: Integer,
        number: void,
    };
    pub const Integer = struct {
        minimum: [:0]const u8,
        maximum: [:0]const u8,
    };

    pub fn fromType(Type: type) *const PrimitiveValueOps {
        const Impl = struct {
            fn write(writer: *std.Io.Writer, value_pointer: *const anyopaque) anyerror!void {
                const typed_value_pointer: *const Type = @ptrCast(@alignCast(value_pointer));
                const result = switch (@typeInfo(Type)) {
                    .bool => writeBool(writer, typed_value_pointer.*),
                    .int => writeInt(writer, typed_value_pointer.*),
                    .float => writeFloat(writer, typed_value_pointer.*),
                    else => @compileError("Unsupported type: " ++ @typeName(Type)),
                };
                result catch |err| {
                    misc.error_context.append("Failed to write {s} value.", .{@typeName(Type)});
                    return err;
                };
            }
            fn read(reader: *std.json.Reader, allocator: std.mem.Allocator, value_pointer: *anyopaque) anyerror!void {
                const typed_value_pointer: *Type = @ptrCast(@alignCast(value_pointer));
                const result = switch (@typeInfo(Type)) {
                    .bool => readBool(reader),
                    .int => readInt(Type, reader, allocator),
                    .float => readFloat(Type, reader, allocator),
                    else => @compileError("Unsupported type: " ++ @typeName(Type)),
                };
                typed_value_pointer.* = result catch |err| {
                    misc.error_context.append("Failed to read {s} value.", .{@typeName(Type)});
                    return err;
                };
            }
        };
        const schema: Schema = switch (@typeInfo(Type)) {
            .bool => .boolean,
            .int => .{ .integer = .{
                .minimum = std.fmt.comptimePrint("{}", .{std.math.minInt(Type)}),
                .maximum = std.fmt.comptimePrint("{}", .{std.math.maxInt(Type)}),
            } },
            .float => .number,
            else => @compileError("Unsupported type: " ++ @typeName(Type)),
        };
        return &.{ .write = Impl.write, .read = Impl.read, .schema = schema };
    }
};

const EnumOps = struct {
    getIndex: *const fn (enum_pointer: *const anyopaque) usize,
    setIndex: *const fn (enum_pointer: *anyopaque, index: usize) void,

    pub fn fromType(Enum: type) *const EnumOps {
        const Impl = struct {
            fn getIndex(enum_pointer: *const anyopaque) usize {
                const typed_enum_pointer: *const Enum = @ptrCast(@alignCast(enum_pointer));
                for (std.enums.values(Enum), 0..) |value, index| {
                    if (value == typed_enum_pointer.*) {
                        return index;
                    }
                }
                unreachable;
            }
            fn setIndex(enum_pointer: *anyopaque, index: usize) void {
                const typed_enum_pointer: *Enum = @ptrCast(@alignCast(enum_pointer));
                typed_enum_pointer.* = std.enums.values(Enum)[index];
            }
        };
        return &.{ .getIndex = Impl.getIndex, .setIndex = Impl.setIndex };
    }
};

const OptionalOps = struct {
    isSome: *const fn (optional_pointer: *const anyopaque) bool,
    getPayload: *const fn (optional_pointer: *anyopaque) *anyopaque,
    setNull: *const fn (optional_pointer: *anyopaque) void,
    setSome: *const fn (optional_pointer: *anyopaque) void,

    pub fn fromType(Optional: type) *const OptionalOps {
        const Payload = @typeInfo(Optional).optional.child;
        const Impl = struct {
            fn isSome(optional_pointer: *const anyopaque) bool {
                const typed_optional_pointer: *const Optional = @ptrCast(@alignCast(optional_pointer));
                return typed_optional_pointer.* != null;
            }
            fn getPayload(optional_pointer: *anyopaque) *anyopaque {
                if (@sizeOf(Payload) == 0) {
                    return optional_pointer;
                }
                const typed_optional_pointer: *Optional = @ptrCast(@alignCast(optional_pointer));
                return @ptrCast(&typed_optional_pointer.*.?);
            }
            fn setNull(optional_pointer: *anyopaque) void {
                const typed_optional_pointer: *Optional = @ptrCast(@alignCast(optional_pointer));
                typed_optional_pointer.* = null;
            }
            fn setSome(optional_pointer: *anyopaque) void {
                const typed_optional_pointer: *Optional = @ptrCast(@alignCast(optional_pointer));
                typed_optional_pointer.* = @as(Payload, undefined);
            }
        };
        return &.{
            .isSome = Impl.isSome,
            .getPayload = Impl.getPayload,
            .setNull = Impl.setNull,
            .setSome = Impl.setSome,
        };
    }
};

const UnionOps = struct {
    getActiveFieldIndex: *const fn (union_pointer: *const anyopaque) usize,
    getFieldPointer: *const fn (union_pointer: *anyopaque, field_index: usize) *anyopaque,
    setActiveField: *const fn (union_pointer: *anyopaque, field_index: usize) void,

    pub fn fromType(Union: type) *const UnionOps {
        const info = &@typeInfo(Union).@"union";
        const Tag = info.tag_type.?;
        const Impl = struct {
            fn getActiveFieldIndex(union_pointer: *const anyopaque) usize {
                const typed_union_pointer: *const Union = @ptrCast(@alignCast(union_pointer));
                const active_tag = std.meta.activeTag(typed_union_pointer.*);
                inline for (info.field_names, 0..) |field_name, field_index| {
                    if (@field(Tag, field_name) == active_tag) {
                        return field_index;
                    }
                }
                unreachable;
            }
            fn getFieldPointer(union_pointer: *anyopaque, field_index: usize) *anyopaque {
                const typed_union_pointer: *Union = @ptrCast(@alignCast(union_pointer));
                inline for (info.field_names, info.field_types, 0..) |field_name, Payload, index| {
                    if (index == field_index) {
                        if (@sizeOf(Payload) == 0) {
                            return union_pointer;
                        }
                        return @ptrCast(&@field(typed_union_pointer, field_name));
                    }
                }
                unreachable;
            }
            fn setActiveField(union_pointer: *anyopaque, field_index: usize) void {
                const typed_union_pointer: *Union = @ptrCast(@alignCast(union_pointer));
                inline for (info.field_names, 0..) |field_name, index| {
                    if (index == field_index) {
                        typed_union_pointer.* = @unionInit(Union, field_name, undefined);
                        return;
                    }
                }
                unreachable;
            }
        };
        return &.{
            .getActiveFieldIndex = Impl.getActiveFieldIndex,
            .getFieldPointer = Impl.getFieldPointer,
            .setActiveField = Impl.setActiveField,
        };
    }
};

const SliceOps = struct {
    getItems: *const fn (slice_pointer: *const anyopaque) Items,

    const Items = struct {
        pointer: *const anyopaque,
        len: usize,
    };

    pub fn fromType(Slice: type) *const SliceOps {
        const Impl = struct {
            fn getItems(slice_pointer: *const anyopaque) Items {
                const typed_slice_pointer: *const Slice = @ptrCast(@alignCast(slice_pointer));
                return .{ .pointer = @ptrCast(typed_slice_pointer.ptr), .len = typed_slice_pointer.len };
            }
        };
        return &.{ .getItems = Impl.getItems };
    }
};

const BoundedArrayOps = struct {
    getLen: *const fn (array_pointer: *const anyopaque) usize,
    setLen: *const fn (array_pointer: *anyopaque, len: usize) void,
    setEmpty: *const fn (array_pointer: *anyopaque) void,
    setStringTrimmed: *const fn (array_pointer: *anyopaque, string: []const u8) void,

    pub fn fromType(Array: type) *const BoundedArrayOps {
        const Impl = struct {
            fn getLen(array_pointer: *const anyopaque) usize {
                const typed_array_pointer: *const Array = @ptrCast(@alignCast(array_pointer));
                return typed_array_pointer.len;
            }
            fn setLen(array_pointer: *anyopaque, len: usize) void {
                const typed_array_pointer: *Array = @ptrCast(@alignCast(array_pointer));
                typed_array_pointer.len = @intCast(len);
            }
            fn setEmpty(array_pointer: *anyopaque) void {
                const typed_array_pointer: *Array = @ptrCast(@alignCast(array_pointer));
                typed_array_pointer.* = .empty;
            }
            fn setStringTrimmed(array_pointer: *anyopaque, string: []const u8) void {
                if (!isBoundedString(Array)) {
                    unreachable;
                }
                const typed_array_pointer: *Array = @ptrCast(@alignCast(array_pointer));
                typed_array_pointer.* = .fromSliceTrimmed(string);
            }
        };
        return &.{
            .getLen = Impl.getLen,
            .setLen = Impl.setLen,
            .setEmpty = Impl.setEmpty,
            .setStringTrimmed = Impl.setStringTrimmed,
        };
    }
};

const PackedOps = struct {
    write: *const fn (
        writer: *std.Io.Writer,
        value_pointer: *const anyopaque,
        whitespace: *const JsonWhitespace,
    ) anyerror!void,
    read: *const fn (
        reader: *std.json.Reader,
        allocator: std.mem.Allocator,
        value_pointer: *anyopaque,
        default_pointer: ?*const anyopaque,
        options: *const JsonReadOptions,
    ) anyerror!void,
    writeSchemaKeywords: *const fn (
        object: *SchemaContainer,
        default_pointer: ?*const anyopaque,
        options: *const JsonSchemaOptions,
        definitions: ?*const SchemaDefinitions,
    ) anyerror!void,

    pub fn fromType(Packed: type) *const PackedOps {
        const info = &@typeInfo(Packed).@"struct";
        const Unpacked = @Struct(.auto, null, info.field_names, info.field_types, info.field_attrs);
        const Impl = struct {
            fn unpack(packed_pointer: *const Packed) Unpacked {
                var unpacked: Unpacked = undefined;
                inline for (info.field_names) |field_name| {
                    @field(unpacked, field_name) = @field(packed_pointer, field_name);
                }
                return unpacked;
            }
            fn pack(unpacked_pointer: *const Unpacked) Packed {
                var packed_value: Packed = undefined;
                inline for (info.field_names) |field_name| {
                    @field(packed_value, field_name) = @field(unpacked_pointer, field_name);
                }
                return packed_value;
            }
            fn write(
                writer: *std.Io.Writer,
                value_pointer: *const anyopaque,
                whitespace: *const JsonWhitespace,
            ) anyerror!void {
                const unpacked = unpack(@ptrCast(@alignCast(value_pointer)));
                writeValue(writer, TypeInfo.fromTypeWithAliases(Unpacked, Packed), &unpacked, whitespace) catch |err| {
                    misc.error_context.append("Failed to write unpacked value.", .{});
                    return err;
                };
            }
            fn read(
                reader: *std.json.Reader,
                allocator: std.mem.Allocator,
                value_pointer: *anyopaque,
                default_pointer: ?*const anyopaque,
                options: *const JsonReadOptions,
            ) anyerror!void {
                var unpacked: Unpacked = undefined;
                const default_unpacked = if (default_pointer) |pointer| unpack(@ptrCast(@alignCast(pointer))) else null;
                const default_unpacked_pointer = if (default_unpacked) |*value| value else null;
                const unpacked_info = TypeInfo.fromTypeWithAliases(Unpacked, Packed);
                readValue(reader, allocator, unpacked_info, &unpacked, default_unpacked_pointer, options) catch |err| {
                    misc.error_context.append("Failed to read unpacked value.", .{});
                    return err;
                };
                const typed_value_pointer: *Packed = @ptrCast(@alignCast(value_pointer));
                typed_value_pointer.* = pack(&unpacked);
            }
            fn writeUnpackedSchemaKeywords(
                object: *SchemaContainer,
                default_pointer: ?*const anyopaque,
                options: *const JsonSchemaOptions,
                definitions: ?*const SchemaDefinitions,
            ) anyerror!void {
                const default_unpacked = if (default_pointer) |pointer| unpack(@ptrCast(@alignCast(pointer))) else null;
                const default_unpacked_pointer = if (default_unpacked) |*value| value else null;
                const unpacked_info = TypeInfo.fromTypeWithAliases(Unpacked, Packed);
                writeSchemaKeywords(object, unpacked_info, default_unpacked_pointer, options, definitions) catch |err| {
                    misc.error_context.append("Failed to write unpacked schema keywords.", .{});
                    return err;
                };
            }
        };
        return &.{ .write = Impl.write, .read = Impl.read, .writeSchemaKeywords = Impl.writeUnpackedSchemaKeywords };
    }
};

const CustomOps = struct {
    write: *const fn (
        writer: *std.Io.Writer,
        value_pointer: *const anyopaque,
        whitespace: *const JsonWhitespace,
    ) anyerror!void,
    read: *const fn (
        reader: *std.json.Reader,
        allocator: std.mem.Allocator,
        value_pointer: *anyopaque,
        default_pointer: ?*const anyopaque,
        options: *const JsonReadOptions,
    ) anyerror!void,
    writeSchema: *const fn (
        writer: *std.Io.Writer,
        whitespace: *const JsonWhitespace,
        options: *const JsonSchemaOptions,
    ) anyerror!void,

    pub fn fromType(Type: type) *const CustomOps {
        const Impl = struct {
            fn write(
                writer: *std.Io.Writer,
                value_pointer: *const anyopaque,
                whitespace: *const JsonWhitespace,
            ) anyerror!void {
                const typed_value_pointer: *const Type = @ptrCast(@alignCast(value_pointer));
                typed_value_pointer.writeJson(writer, whitespace) catch |err| {
                    misc.error_context.append("Failed to write {s} using writeJson.", .{@typeName(Type)});
                    return err;
                };
            }
            fn read(
                reader: *std.json.Reader,
                allocator: std.mem.Allocator,
                value_pointer: *anyopaque,
                default_pointer: ?*const anyopaque,
                options: *const JsonReadOptions,
            ) anyerror!void {
                const typed_value_pointer: *Type = @ptrCast(@alignCast(value_pointer));
                const typed_default_pointer: ?*const Type = @ptrCast(@alignCast(default_pointer));
                typed_value_pointer.readJson(reader, allocator, typed_default_pointer, options) catch |err| {
                    misc.error_context.append("Failed to read {s} using readJson.", .{@typeName(Type)});
                    return err;
                };
            }
            fn writeSchema(
                writer: *std.Io.Writer,
                whitespace: *const JsonWhitespace,
                options: *const JsonSchemaOptions,
            ) anyerror!void {
                Type.writeJsonSchema(writer, whitespace, options) catch |err| {
                    misc.error_context.append("Failed to write {s} schema using writeJsonSchema.", .{@typeName(Type)});
                    return err;
                };
            }
        };
        return &.{ .write = Impl.write, .read = Impl.read, .writeSchema = Impl.writeSchema };
    }
};

const testing = std.testing;
const math = @import("../math/root.zig");

test "readJsonValue should read the same value that writeJsonValue wrote" {
    const Custom = enum(i32) {
        a = 1,
        b = 2,
        pub fn writeJson(self: *const @This(), writer: *std.Io.Writer, whitespace: *const JsonWhitespace) !void {
            const value = @backingInt(self.*);
            try writeJsonValueInner(i32, &value, writer, whitespace, null);
        }
        pub fn writeJsonSchema(_: *std.Io.Writer, _: *const JsonWhitespace, _: *const JsonSchemaOptions) !void {
            unreachable;
        }
        pub fn readJson(
            self: *@This(),
            reader: *std.json.Reader,
            allocator: std.mem.Allocator,
            _: ?*const @This(),
            options: *const JsonReadOptions,
        ) !void {
            var value: i32 = undefined;
            try readJsonValueInner(i32, reader, allocator, &value, null, options);
            self.* = switch (value) {
                1 => .a,
                2 => .b,
                else => return error.InvalidValue,
            };
        }
    };
    const Value = struct {
        void: void = {},
        bool: bool = false,
        u8: u8 = 0,
        u16: u16 = 0,
        u32: u32 = 0,
        u64: u64 = 0,
        i8: i8 = 0,
        i16: i16 = 0,
        i32: i32 = 0,
        i64: i64 = 0,
        f32: f32 = 0,
        f64: f64 = 0,
        optional_1: ?i32 = 0,
        optional_2: ?f32 = 0,
        @"enum": enum { a, b } = .a,
        @"struct": struct { a: f32 = 0, b: f32 = 0 } = .{},
        packed_struct: packed struct { a: u18 = 0, b: u14 = 0 } = .{},
        tuple: struct { f32, f32 } = .{ 0, 0 },
        array: [2]f32 = .{ 0, 0 },
        tagged_union: union(enum) { i: i32, f: f32 } = .{ .i = 0 },
        array_of_struct: [2]struct { a: f32 = 0, b: f32 = 0 } = .{ .{}, .{} },
        struct_of_array: struct { a: [2]f32 = .{ 0, 0 }, b: [2]f32 = .{ 0, 0 } } = .{},
        bounded_array: misc.BoundedArray(4, f32, 0, false) = .empty,
        bounded_string: misc.BoundedString(4) = .empty,
        enum_array: std.EnumArray(enum { a, b }, f32) = .initFill(0),
        vector: math.Vec2 = .zero,
        matrix: math.Mat2 = .zero,
        @"\"escape\"": enum { @"\"", @"\"\"" } = .@"\"",
        custom: Custom = .a,
    };
    const write_value = Value{
        .void = {},
        .bool = false,
        .u8 = 1,
        .u16 = 2,
        .u32 = 3,
        .u64 = 4,
        .i8 = -1,
        .i16 = -2,
        .i32 = -3,
        .i64 = -4,
        .f32 = 0.1,
        .f64 = 0.2,
        .optional_1 = null,
        .optional_2 = 0.3,
        .@"enum" = .b,
        .@"struct" = .{ .a = 1, .b = 2 },
        .packed_struct = .{ .a = 3, .b = 4 },
        .tuple = .{ 5, 6 },
        .array = .{ 7, 8 },
        .tagged_union = .{ .i = 9 },
        .array_of_struct = .{ .{ .a = 10, .b = 11 }, .{ .a = 12, .b = 13 } },
        .struct_of_array = .{ .a = .{ 14, 15 }, .b = .{ 16, 17 } },
        .bounded_array = .fromArray(.{ 18, 19 }),
        .bounded_string = .fromArray("123".*),
        .enum_array = .init(.{ .a = 20, .b = 21 }),
        .vector = .fromArray(.{ 22, 23 }),
        .matrix = .fromArray(.{ .{ 24, 25 }, .{ 26, 27 } }),
        .@"\"escape\"" = .@"\"\"",
        .custom = .b,
    };
    var buffer: [1024]u8 = undefined;
    var writer = std.Io.Writer.fixed(&buffer);
    try writeJsonValue(Value, &write_value, &writer, &.none, null);
    var reader = std.Io.Reader.fixed(buffer[0..writer.end]);
    const read_value = try readJsonValue(Value, &reader, &.{}, &.strict);
    try testing.expectEqual(write_value, read_value);
}

test "readLargeJsonArray should read the same value that writeLargeJsonArray wrote" {
    const Element = struct {
        void: void = {},
        bool: bool = false,
        u8: u8 = 0,
        u16: u16 = 0,
        u32: u32 = 0,
        u64: u64 = 0,
        i8: i8 = 0,
        i16: i16 = 0,
        i32: i32 = 0,
        i64: i64 = 0,
        f32: f32 = 0,
        f64: f64 = 0,
        optional: ?i32 = 0,
        @"enum": enum { a, b } = .a,
        @"struct": struct { a: f32 = 0, b: f32 = 0 } = .{},
        packed_struct: packed struct { a: u18 = 0, b: u14 = 0 } = .{},
        tuple: struct { f32, f32 } = .{ 0, 0 },
        array: [2]f32 = .{ 0, 0 },
        tagged_union: union(enum) { i: i32, f: f32 } = .{ .i = 0 },
        array_of_struct: [2]struct { a: f32 = 0, b: f32 = 0 } = .{ .{}, .{} },
        struct_of_array: struct { a: [2]f32 = .{ 0, 0 }, b: [2]f32 = .{ 0, 0 } } = .{},
        bounded_array: misc.BoundedArray(4, f32, 0, false) = .empty,
        bounded_string: misc.BoundedString(4) = .empty,
        enum_array: std.EnumArray(enum { a, b }, f32) = .initFill(0),
        vector: math.Vec2 = .zero,
        matrix: math.Mat2 = .zero,
        @"\"escape\"": enum { @"\"", @"\"\"" } = .@"\"",
    };
    const array = [2]Element{
        .{
            .void = {},
            .bool = false,
            .u8 = 1,
            .u16 = 2,
            .u32 = 3,
            .u64 = 4,
            .i8 = -1,
            .i16 = -2,
            .i32 = -3,
            .i64 = -4,
            .f32 = 0.1,
            .f64 = 0.2,
            .optional = null,
            .@"enum" = .a,
            .@"struct" = .{ .a = 1, .b = 2 },
            .packed_struct = .{ .a = 3, .b = 4 },
            .tuple = .{ 5, 6 },
            .array = .{ 7, 8 },
            .tagged_union = .{ .i = 9 },
            .array_of_struct = .{ .{ .a = 10, .b = 11 }, .{ .a = 12, .b = 13 } },
            .struct_of_array = .{ .a = .{ 14, 15 }, .b = .{ 16, 17 } },
            .bounded_array = .fromArray(.{ 18, 19 }),
            .bounded_string = .fromArray("123".*),
            .enum_array = .init(.{ .a = 20, .b = 21 }),
            .vector = .fromArray(.{ 22, 23 }),
            .matrix = .fromArray(.{ .{ 24, 25 }, .{ 26, 27 } }),
            .@"\"escape\"" = .@"\"",
        },
        .{
            .void = {},
            .bool = false,
            .u8 = 4,
            .u16 = 3,
            .u32 = 2,
            .u64 = 1,
            .i8 = -4,
            .i16 = -3,
            .i32 = -2,
            .i64 = -1,
            .f32 = 0.2,
            .f64 = 0.1,
            .optional = 1,
            .@"enum" = .b,
            .@"struct" = .{ .a = 27, .b = 26 },
            .packed_struct = .{ .a = 25, .b = 24 },
            .tuple = .{ 23, 22 },
            .array = .{ 21, 20 },
            .tagged_union = .{ .i = 19 },
            .array_of_struct = .{ .{ .a = 18, .b = 17 }, .{ .a = 16, .b = 15 } },
            .struct_of_array = .{ .a = .{ 14, 13 }, .b = .{ 12, 11 } },
            .bounded_array = .fromArray(.{ 10, 9 }),
            .bounded_string = .fromArray("321".*),
            .enum_array = .init(.{ .a = 8, .b = 7 }),
            .vector = .fromArray(.{ 6, 5 }),
            .matrix = .fromArray(.{ .{ 4, 3 }, .{ 2, 1 } }),
            .@"\"escape\"" = .@"\"\"",
        },
    };
    var buffer: [1024]u8 = undefined;
    var writer = std.Io.Writer.fixed(&buffer);
    try writeLargeJsonArray(Element, &array, &writer, null);
    var reader = std.Io.Reader.fixed(buffer[0..writer.end]);
    var list = try readLargeJsonArray(Element, testing.allocator, &reader, &.{}, &.strict);
    defer list.deinit(testing.allocator);
    try testing.expectEqualSlices(Element, &array, list.items);
}

test "readJsonValueInner should read the same value that writeJsonValueInner wrote" {
    const Value = struct { a: f32, b: ?i32 };
    const value = Value{ .a = 1, .b = null };
    var buffer: [1024]u8 = undefined;
    var writer = std.Io.Writer.fixed(&buffer);
    try writer.writeAll("{\"value\":");
    try writeJsonValueInner(Value, &value, &writer, &.none, null);
    try writer.writeAll(",\"after\":1}");
    var reader = std.Io.Reader.fixed(buffer[0..writer.end]);
    var json_reader = std.json.Reader.init(testing.allocator, &reader);
    defer json_reader.deinit();
    try testing.expectEqual(std.json.Token.object_begin, try json_reader.next());
    try testing.expectEqualStrings("value", (try json_reader.next()).string);
    var read_value: Value = undefined;
    try readJsonValueInner(Value, &json_reader, testing.allocator, &read_value, null, &.strict);
    try testing.expectEqual(value, read_value);
    try testing.expectEqualStrings("after", (try json_reader.next()).string);
}

test "readLargeJsonArrayInner should read the same value that writeLargeJsonArrayInner wrote" {
    const Element = struct { a: f32, b: ?i32 };
    const array = [2]Element{ .{ .a = 1, .b = 2 }, .{ .a = 3, .b = null } };
    var buffer: [1024]u8 = undefined;
    var writer = std.Io.Writer.fixed(&buffer);
    try writer.writeAll("{\"array\":");
    try writeLargeJsonArrayInner(Element, &array, &writer, null);
    try writer.writeAll(",\"after\":1}");
    var reader = std.Io.Reader.fixed(buffer[0..writer.end]);
    var json_reader = std.json.Reader.init(testing.allocator, &reader);
    defer json_reader.deinit();
    try testing.expectEqual(std.json.Token.object_begin, try json_reader.next());
    try testing.expectEqualStrings("array", (try json_reader.next()).string);
    var list = try readLargeJsonArrayInner(Element, testing.allocator, &json_reader, testing.allocator, null, &.strict);
    defer list.deinit(testing.allocator);
    try testing.expectEqualSlices(Element, &array, list.items);
    try testing.expectEqualStrings("after", (try json_reader.next()).string);
}

test "seekJsonField should position reader at the field value when field exists" {
    var reader = std.Io.Reader.fixed(
        \\{"a": 1, "b": {"c": 2}, "\u0064": [3, 4], "e": 5}
    );
    var json_reader = std.json.Reader.init(testing.allocator, &reader);
    defer json_reader.deinit();
    try seekJsonField(&json_reader, testing.allocator, "d");
    var value: [2]i32 = undefined;
    try readJsonValueInner([2]i32, &json_reader, testing.allocator, &value, null, &.strict);
    try testing.expectEqual([2]i32{ 3, 4 }, value);
}

test "seekJsonField should position reader at the first field value when field name repeats" {
    var reader = std.Io.Reader.fixed(
        \\{"a": 1, "a": 2}
    );
    var json_reader = std.json.Reader.init(testing.allocator, &reader);
    defer json_reader.deinit();
    try seekJsonField(&json_reader, testing.allocator, "a");
    var value: i32 = undefined;
    try readJsonValueInner(i32, &json_reader, testing.allocator, &value, null, &.strict);
    try testing.expectEqual(1, value);
}

test "seekJsonField should error on field that does not exist" {
    var reader = std.Io.Reader.fixed(
        \\{"a": 1, "b": {"c": 2}}
    );
    var json_reader = std.json.Reader.init(testing.allocator, &reader);
    defer json_reader.deinit();
    try testing.expectError(error.FieldNotFound, seekJsonField(&json_reader, testing.allocator, "c"));
}

test "seekJsonField should error on value that is not an object" {
    var reader = std.Io.Reader.fixed(
        \\["a", 1]
    );
    var json_reader = std.json.Reader.init(testing.allocator, &reader);
    defer json_reader.deinit();
    try testing.expectError(error.UnexpectedToken, seekJsonField(&json_reader, testing.allocator, "a"));
}

test "JsonStringWriter should escape written bytes as JSON string characters" {
    var des_buffer: [64]u8 = undefined;
    var des_writer = std.Io.Writer.fixed(&des_buffer);
    var string_buffer: [64]u8 = undefined;
    var string_writer = JsonStringWriter.fromWriter(&des_writer, &string_buffer);
    var writer = string_writer.writer();
    try writer.writeAll("a\"b\\c\nd\tč");
    try writer.flush();
    try testing.expectEqualStrings("a\\\"b\\\\c\\nd\\tč", des_writer.buffered());
}

test "JsonStringWriter should escape written bytes when writes do not fit into buffer" {
    var des_buffer: [64]u8 = undefined;
    var des_writer = std.Io.Writer.fixed(&des_buffer);
    var string_writer = JsonStringWriter.fromWriter(&des_writer, &.{});
    var writer = string_writer.writer();
    try writer.writeAll("a\"");
    try writer.writeAll("č"[0..1]);
    try writer.writeAll("č"[1..2]);
    try writer.splatByteAll('\\', 3);
    try writer.flush();
    try testing.expectEqualStrings("a\\\"č\\\\\\\\\\\\", des_writer.buffered());
}

test "JsonStringWriter should write JSON value as a string that reads back as the same JSON" {
    const Value = struct { a: misc.BoundedString(16), b: [2]f32 };
    const value = Value{ .a = .fromArray("\"x\" č".*), .b = .{ 1, 2 } };
    const whitespace = JsonWhitespace{ .new_line = .{} };

    var json_buffer: [256]u8 = undefined;
    var json_writer = std.Io.Writer.fixed(&json_buffer);
    try writeJsonValue(Value, &value, &json_writer, &whitespace, null);

    var string_buffer: [256]u8 = undefined;
    var des_writer = std.Io.Writer.fixed(&string_buffer);
    try des_writer.writeByte('"');
    var escape_buffer: [4]u8 = undefined;
    var string_writer = JsonStringWriter.fromWriter(&des_writer, &escape_buffer);
    var writer = string_writer.writer();
    try writeJsonValue(Value, &value, &writer, &whitespace, null);
    try writer.flush();
    try des_writer.writeByte('"');

    const parsed = try std.json.parseFromSlice([]const u8, testing.allocator, des_writer.buffered(), .{});
    defer parsed.deinit();
    try testing.expectEqualStrings(json_writer.buffered(), parsed.value);
}

test "readJsonValueInner should error on value that does not fit into scratch allocator" {
    var reader = std.Io.Reader.fixed(
        \\"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
    );
    var json_reader = std.json.Reader.init(testing.allocator, &reader);
    defer json_reader.deinit();
    var scratch_buffer: [16]u8 = undefined;
    var scratch_allocator = std.heap.FixedBufferAllocator.init(&scratch_buffer);
    var value: misc.BoundedString(64) = undefined;
    try testing.expectError(
        error.ValueTooLong,
        readJsonValueInner(misc.BoundedString(64), &json_reader, scratch_allocator.allocator(), &value, null, &.strict),
    );
}

test "readJsonValueInner should error on value that does not fit into reader allocator" {
    var json = std.ArrayList(u8).empty;
    defer json.deinit(testing.allocator);
    try json.appendSlice(testing.allocator, "{\"a\":");
    try json.appendNTimes(testing.allocator, '[', 1000);
    try json.appendNTimes(testing.allocator, ']', 1000);
    try json.append(testing.allocator, '}');
    var reader = std.Io.Reader.fixed(json.items);
    var reader_buffer: [16]u8 = undefined;
    var reader_allocator = std.heap.FixedBufferAllocator.init(&reader_buffer);
    var json_reader = std.json.Reader.init(reader_allocator.allocator(), &reader);
    defer json_reader.deinit();
    const Value = struct {};
    var value: Value = undefined;
    try testing.expectError(
        error.ValueTooLong,
        readJsonValueInner(Value, &json_reader, testing.allocator, &value, null, &.strict),
    );
}

test "readLargeJsonArrayInner should error on element that does not fit into scratch allocator" {
    var reader = std.Io.Reader.fixed(
        \\["aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"]
    );
    var json_reader = std.json.Reader.init(testing.allocator, &reader);
    defer json_reader.deinit();
    var scratch_buffer: [16]u8 = undefined;
    var scratch_allocator = std.heap.FixedBufferAllocator.init(&scratch_buffer);
    try testing.expectError(
        error.ValueTooLong,
        readLargeJsonArrayInner(
            misc.BoundedString(64),
            testing.allocator,
            &json_reader,
            scratch_allocator.allocator(),
            null,
            &.strict,
        ),
    );
}

test "readLargeJsonArrayInner should error on out of memory when allocator fails" {
    var reader = std.Io.Reader.fixed("[1, 2]");
    var json_reader = std.json.Reader.init(testing.allocator, &reader);
    defer json_reader.deinit();
    var failing_allocator = testing.FailingAllocator.init(testing.allocator, .{ .fail_index = 0 });
    try testing.expectError(
        error.OutOfMemory,
        readLargeJsonArrayInner(f32, failing_allocator.allocator(), &json_reader, testing.allocator, null, &.strict),
    );
}

test "seekJsonField should error on field name that does not fit into scratch allocator" {
    var reader = std.Io.Reader.fixed(
        \\{"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa": 1, "b": 2}
    );
    var json_reader = std.json.Reader.init(testing.allocator, &reader);
    defer json_reader.deinit();
    var scratch_buffer: [16]u8 = undefined;
    var scratch_allocator = std.heap.FixedBufferAllocator.init(&scratch_buffer);
    try testing.expectError(error.ValueTooLong, seekJsonField(&json_reader, scratch_allocator.allocator(), "b"));
}

test "writeJsonSchema should write schema of every kind of value" {
    const Value = struct {
        void: void,
        bool: bool,
        u8: u8,
        u16: u16,
        u32: u32,
        u64: u64,
        i8: i8,
        i16: i16,
        i32: i32,
        i64: i64,
        f32: f32,
        f64: f64,
        optional: ?bool,
        @"enum": enum { a, b },
        @"struct": struct { a: bool, b: bool },
        packed_struct: packed struct { a: u18, b: u14 },
        tuple: struct { bool, bool },
        array: [2]bool,
        tagged_union: union(enum) { a: bool, b: bool },
        array_of_struct: [2]struct { a: bool, b: bool },
        struct_of_array: struct { a: [2]bool, b: [2]bool },
        bounded_array: misc.BoundedArray(4, bool, false, false),
        bounded_string: misc.BoundedString(4),
        slice: []const bool,
        string_slice: []const u8,
        enum_array: std.EnumArray(enum { a, b }, bool),
        vector: math.Vec2,
        matrix: math.Mat2,
        @"\"escape\"": enum { @"\"", @"\"\"" },
    };
    var buffer: [16384]u8 = undefined;
    var writer = std.Io.Writer.fixed(&buffer);
    try writeJsonSchema(Value, &writer, &.{ .new_line = .{} }, &.input);
    try testing.expectEqualStrings(
        \\{
        \\  "type": "object",
        \\  "properties": {
        \\    "void": {
        \\      "type": "object"
        \\    },
        \\    "bool": {
        \\      "type": "boolean"
        \\    },
        \\    "u8": {
        \\      "type": "integer",
        \\      "minimum": 0,
        \\      "maximum": 255
        \\    },
        \\    "u16": {
        \\      "type": "integer",
        \\      "minimum": 0,
        \\      "maximum": 65535
        \\    },
        \\    "u32": {
        \\      "type": "integer",
        \\      "minimum": 0,
        \\      "maximum": 4294967295
        \\    },
        \\    "u64": {
        \\      "type": "integer",
        \\      "minimum": 0,
        \\      "maximum": 18446744073709551615
        \\    },
        \\    "i8": {
        \\      "type": "integer",
        \\      "minimum": -128,
        \\      "maximum": 127
        \\    },
        \\    "i16": {
        \\      "type": "integer",
        \\      "minimum": -32768,
        \\      "maximum": 32767
        \\    },
        \\    "i32": {
        \\      "type": "integer",
        \\      "minimum": -2147483648,
        \\      "maximum": 2147483647
        \\    },
        \\    "i64": {
        \\      "type": "integer",
        \\      "minimum": -9223372036854775808,
        \\      "maximum": 9223372036854775807
        \\    },
        \\    "f32": {
        \\      "anyOf": [
        \\        {
        \\          "type": "number"
        \\        },
        \\        {
        \\          "enum": [
        \\            "NaN",
        \\            "Infinity",
        \\            "-Infinity"
        \\          ]
        \\        }
        \\      ]
        \\    },
        \\    "f64": {
        \\      "anyOf": [
        \\        {
        \\          "type": "number"
        \\        },
        \\        {
        \\          "enum": [
        \\            "NaN",
        \\            "Infinity",
        \\            "-Infinity"
        \\          ]
        \\        }
        \\      ]
        \\    },
        \\    "optional": {
        \\      "anyOf": [
        \\        {
        \\          "type": "boolean"
        \\        },
        \\        {
        \\          "type": "null"
        \\        }
        \\      ]
        \\    },
        \\    "enum": {
        \\      "enum": [
        \\        "a",
        \\        "b"
        \\      ]
        \\    },
        \\    "struct": {
        \\      "type": "object",
        \\      "properties": {
        \\        "a": {
        \\          "type": "boolean"
        \\        },
        \\        "b": {
        \\          "type": "boolean"
        \\        }
        \\      },
        \\      "required": [
        \\        "a",
        \\        "b"
        \\      ]
        \\    },
        \\    "packed_struct": {
        \\      "type": "object",
        \\      "properties": {
        \\        "a": {
        \\          "type": "integer",
        \\          "minimum": 0,
        \\          "maximum": 262143
        \\        },
        \\        "b": {
        \\          "type": "integer",
        \\          "minimum": 0,
        \\          "maximum": 16383
        \\        }
        \\      },
        \\      "required": [
        \\        "a",
        \\        "b"
        \\      ]
        \\    },
        \\    "tuple": {
        \\      "type": "array",
        \\      "prefixItems": [
        \\        {
        \\          "type": "boolean"
        \\        },
        \\        {
        \\          "type": "boolean"
        \\        }
        \\      ],
        \\      "minItems": 2,
        \\      "maxItems": 2
        \\    },
        \\    "array": {
        \\      "type": "array",
        \\      "items": {
        \\        "type": "boolean"
        \\      },
        \\      "minItems": 2,
        \\      "maxItems": 2
        \\    },
        \\    "tagged_union": {
        \\      "anyOf": [
        \\        {
        \\          "type": "object",
        \\          "properties": {
        \\            "a": {
        \\              "type": "boolean"
        \\            }
        \\          },
        \\          "required": [
        \\            "a"
        \\          ],
        \\          "additionalProperties": false
        \\        },
        \\        {
        \\          "type": "object",
        \\          "properties": {
        \\            "b": {
        \\              "type": "boolean"
        \\            }
        \\          },
        \\          "required": [
        \\            "b"
        \\          ],
        \\          "additionalProperties": false
        \\        }
        \\      ]
        \\    },
        \\    "array_of_struct": {
        \\      "type": "array",
        \\      "items": {
        \\        "type": "object",
        \\        "properties": {
        \\          "a": {
        \\            "type": "boolean"
        \\          },
        \\          "b": {
        \\            "type": "boolean"
        \\          }
        \\        },
        \\        "required": [
        \\          "a",
        \\          "b"
        \\        ]
        \\      },
        \\      "minItems": 2,
        \\      "maxItems": 2
        \\    },
        \\    "struct_of_array": {
        \\      "type": "object",
        \\      "properties": {
        \\        "a": {
        \\          "type": "array",
        \\          "items": {
        \\            "type": "boolean"
        \\          },
        \\          "minItems": 2,
        \\          "maxItems": 2
        \\        },
        \\        "b": {
        \\          "type": "array",
        \\          "items": {
        \\            "type": "boolean"
        \\          },
        \\          "minItems": 2,
        \\          "maxItems": 2
        \\        }
        \\      },
        \\      "required": [
        \\        "a",
        \\        "b"
        \\      ]
        \\    },
        \\    "bounded_array": {
        \\      "type": "array",
        \\      "items": {
        \\        "type": "boolean"
        \\      },
        \\      "maxItems": 4
        \\    },
        \\    "bounded_string": {
        \\      "type": "string",
        \\      "maxLength": 4
        \\    },
        \\    "slice": {
        \\      "type": "array",
        \\      "items": {
        \\        "type": "boolean"
        \\      }
        \\    },
        \\    "string_slice": {
        \\      "type": "string"
        \\    },
        \\    "enum_array": {
        \\      "type": "object",
        \\      "properties": {
        \\        "a": {
        \\          "type": "boolean"
        \\        },
        \\        "b": {
        \\          "type": "boolean"
        \\        }
        \\      },
        \\      "required": [
        \\        "a",
        \\        "b"
        \\      ]
        \\    },
        \\    "vector": {
        \\      "type": "array",
        \\      "items": {
        \\        "anyOf": [
        \\          {
        \\            "type": "number"
        \\          },
        \\          {
        \\            "enum": [
        \\              "NaN",
        \\              "Infinity",
        \\              "-Infinity"
        \\            ]
        \\          }
        \\        ]
        \\      },
        \\      "minItems": 2,
        \\      "maxItems": 2
        \\    },
        \\    "matrix": {
        \\      "type": "array",
        \\      "items": {
        \\        "anyOf": [
        \\          {
        \\            "type": "number"
        \\          },
        \\          {
        \\            "enum": [
        \\              "NaN",
        \\              "Infinity",
        \\              "-Infinity"
        \\            ]
        \\          }
        \\        ]
        \\      },
        \\      "minItems": 4,
        \\      "maxItems": 4
        \\    },
        \\    "\"escape\"": {
        \\      "enum": [
        \\        "\"",
        \\        "\"\""
        \\      ]
        \\    }
        \\  },
        \\  "required": [
        \\    "void",
        \\    "bool",
        \\    "u8",
        \\    "u16",
        \\    "u32",
        \\    "u64",
        \\    "i8",
        \\    "i16",
        \\    "i32",
        \\    "i64",
        \\    "f32",
        \\    "f64",
        \\    "optional",
        \\    "enum",
        \\    "struct",
        \\    "packed_struct",
        \\    "tuple",
        \\    "array",
        \\    "tagged_union",
        \\    "array_of_struct",
        \\    "struct_of_array",
        \\    "bounded_array",
        \\    "bounded_string",
        \\    "slice",
        \\    "string_slice",
        \\    "enum_array",
        \\    "vector",
        \\    "matrix",
        \\    "\"escape\""
        \\  ]
        \\}
    , writer.buffered());
}

test "writeJsonSchema should write default values when default_values is include" {
    const options = JsonSchemaOptions{
        .default_values = .include,
        .required_fields = .all,
    };
    const Value = struct { a: bool, b: u8 = 5, inner: struct { x: bool } = .{ .x = true } };
    var buffer: [512]u8 = undefined;
    var writer = std.Io.Writer.fixed(&buffer);
    try writeJsonSchema(Value, &writer, &.{ .new_line = .{} }, &options);
    try testing.expectEqualStrings(
        \\{
        \\  "type": "object",
        \\  "properties": {
        \\    "a": {
        \\      "type": "boolean"
        \\    },
        \\    "b": {
        \\      "type": "integer",
        \\      "minimum": 0,
        \\      "maximum": 255,
        \\      "default": 5
        \\    },
        \\    "inner": {
        \\      "type": "object",
        \\      "properties": {
        \\        "x": {
        \\          "type": "boolean"
        \\        }
        \\      },
        \\      "required": [
        \\        "x"
        \\      ],
        \\      "default": {
        \\        "x": true
        \\      }
        \\    }
        \\  },
        \\  "required": [
        \\    "a",
        \\    "b",
        \\    "inner"
        \\  ]
        \\}
    , writer.buffered());
}

test "writeJsonSchema should not write default values when default_values is exclude" {
    const options = JsonSchemaOptions{
        .default_values = .exclude,
        .required_fields = .all,
    };
    const Value = struct { a: bool, b: u8 = 5, inner: struct { x: bool } = .{ .x = true } };
    var buffer: [512]u8 = undefined;
    var writer = std.Io.Writer.fixed(&buffer);
    try writeJsonSchema(Value, &writer, &.{ .new_line = .{} }, &options);
    try testing.expectEqualStrings(
        \\{
        \\  "type": "object",
        \\  "properties": {
        \\    "a": {
        \\      "type": "boolean"
        \\    },
        \\    "b": {
        \\      "type": "integer",
        \\      "minimum": 0,
        \\      "maximum": 255
        \\    },
        \\    "inner": {
        \\      "type": "object",
        \\      "properties": {
        \\        "x": {
        \\          "type": "boolean"
        \\        }
        \\      },
        \\      "required": [
        \\        "x"
        \\      ]
        \\    }
        \\  },
        \\  "required": [
        \\    "a",
        \\    "b",
        \\    "inner"
        \\  ]
        \\}
    , writer.buffered());
}

test "writeJsonSchema should require only values without default when required_fields is without_default" {
    const options = JsonSchemaOptions{
        .default_values = .exclude,
        .required_fields = .without_default,
    };
    const Value = struct { a: bool, b: u8 = 5, inner: struct { x: bool } = .{ .x = true } };
    var buffer: [512]u8 = undefined;
    var writer = std.Io.Writer.fixed(&buffer);
    try writeJsonSchema(Value, &writer, &.{ .new_line = .{} }, &options);
    try testing.expectEqualStrings(
        \\{
        \\  "type": "object",
        \\  "properties": {
        \\    "a": {
        \\      "type": "boolean"
        \\    },
        \\    "b": {
        \\      "type": "integer",
        \\      "minimum": 0,
        \\      "maximum": 255
        \\    },
        \\    "inner": {
        \\      "type": "object",
        \\      "properties": {
        \\        "x": {
        \\          "type": "boolean"
        \\        }
        \\      }
        \\    }
        \\  },
        \\  "required": [
        \\    "a"
        \\  ]
        \\}
    , writer.buffered());
}

test "writeJsonSchema should require all values when required_fields is all" {
    const options = JsonSchemaOptions{
        .default_values = .exclude,
        .required_fields = .all,
    };
    const Value = struct { a: bool, b: u8 = 5, inner: struct { x: bool } = .{ .x = true } };
    var buffer: [512]u8 = undefined;
    var writer = std.Io.Writer.fixed(&buffer);
    try writeJsonSchema(Value, &writer, &.{ .new_line = .{} }, &options);
    try testing.expectEqualStrings(
        \\{
        \\  "type": "object",
        \\  "properties": {
        \\    "a": {
        \\      "type": "boolean"
        \\    },
        \\    "b": {
        \\      "type": "integer",
        \\      "minimum": 0,
        \\      "maximum": 255
        \\    },
        \\    "inner": {
        \\      "type": "object",
        \\      "properties": {
        \\        "x": {
        \\          "type": "boolean"
        \\        }
        \\      },
        \\      "required": [
        \\        "x"
        \\      ]
        \\    }
        \\  },
        \\  "required": [
        \\    "a",
        \\    "b",
        \\    "inner"
        \\  ]
        \\}
    , writer.buffered());
}

test "writeJsonSchema should not require values that are filled from enclosing default when required_fields is without_default" {
    const Inner = struct { x: bool, y: u8 };
    const Union = union(enum) { a: Inner, b: Inner };
    const Value = struct {
        @"struct": Inner = .{ .x = true, .y = 1 },
        optional: ?Inner = .{ .x = true, .y = 2 },
        @"union": Union = .{ .a = .{ .x = true, .y = 3 } },
    };
    var buffer: [4096]u8 = undefined;
    var writer = std.Io.Writer.fixed(&buffer);
    try writeJsonSchema(Value, &writer, &.{ .new_line = .{} }, &.input);
    try testing.expectEqualStrings(
        \\{
        \\  "type": "object",
        \\  "properties": {
        \\    "struct": {
        \\      "type": "object",
        \\      "properties": {
        \\        "x": {
        \\          "type": "boolean"
        \\        },
        \\        "y": {
        \\          "type": "integer",
        \\          "minimum": 0,
        \\          "maximum": 255
        \\        }
        \\      },
        \\      "default": {
        \\        "x": true,
        \\        "y": 1
        \\      }
        \\    },
        \\    "optional": {
        \\      "anyOf": [
        \\        {
        \\          "type": "object",
        \\          "properties": {
        \\            "x": {
        \\              "type": "boolean"
        \\            },
        \\            "y": {
        \\              "type": "integer",
        \\              "minimum": 0,
        \\              "maximum": 255
        \\            }
        \\          }
        \\        },
        \\        {
        \\          "type": "null"
        \\        }
        \\      ],
        \\      "default": {
        \\        "x": true,
        \\        "y": 2
        \\      }
        \\    },
        \\    "union": {
        \\      "anyOf": [
        \\        {
        \\          "type": "object",
        \\          "properties": {
        \\            "a": {
        \\              "type": "object",
        \\              "properties": {
        \\                "x": {
        \\                  "type": "boolean"
        \\                },
        \\                "y": {
        \\                  "type": "integer",
        \\                  "minimum": 0,
        \\                  "maximum": 255
        \\                }
        \\              }
        \\            }
        \\          },
        \\          "required": [
        \\            "a"
        \\          ],
        \\          "additionalProperties": false
        \\        },
        \\        {
        \\          "type": "object",
        \\          "properties": {
        \\            "b": {
        \\              "type": "object",
        \\              "properties": {
        \\                "x": {
        \\                  "type": "boolean"
        \\                },
        \\                "y": {
        \\                  "type": "integer",
        \\                  "minimum": 0,
        \\                  "maximum": 255
        \\                }
        \\              },
        \\              "required": [
        \\                "x",
        \\                "y"
        \\              ]
        \\            }
        \\          },
        \\          "required": [
        \\            "b"
        \\          ],
        \\          "additionalProperties": false
        \\        }
        \\      ],
        \\      "default": { "a": {
        \\        "x": true,
        \\        "y": 3
        \\      } }
        \\    }
        \\  }
        \\}
    , writer.buffered());
}

test "writeJsonSchema should use writeJsonSchema when the type declares it" {
    const Custom = enum {
        x,
        pub fn writeJson(_: *const @This(), writer: *std.Io.Writer, _: *const JsonWhitespace) !void {
            try writer.writeAll("\"custom x\"");
        }
        pub fn writeJsonSchema(writer: *std.Io.Writer, _: *const JsonWhitespace, _: *const JsonSchemaOptions) !void {
            try writer.writeAll("{\"type\":\"string\"}");
        }
        pub fn readJson(
            _: *@This(),
            _: *std.json.Reader,
            _: std.mem.Allocator,
            _: ?*const @This(),
            _: *const JsonReadOptions,
        ) !void {
            unreachable;
        }
    };
    const Value = struct { a: Custom, b: Custom = .x };
    var buffer: [512]u8 = undefined;
    var writer = std.Io.Writer.fixed(&buffer);
    try writeJsonSchema(Value, &writer, &.none, &.input);
    try testing.expectEqualStrings(
        \\{"type":"object","properties":{"a":{"type":"string"},"b":{"allOf":[{"type":"string"}],"default":"custom x"}},"required":["a"]}
    , writer.buffered());
}

test "writeJsonSchema should write names and not aliases" {
    const Enum = enum {
        x,
        pub const field_aliases: misc.FieldAliases(@This()) = .{ .x = &.{"old_x"} };
    };
    const Union = union(enum) {
        x: bool,
        pub const field_aliases: misc.FieldAliases(@This()) = .{ .x = &.{"old_x"} };
    };
    const Value = struct {
        a: Enum,
        b: Union,
        pub const field_aliases: misc.FieldAliases(@This()) = .{ .a = &.{"old_a"}, .b = &.{"old_b"} };
    };
    var buffer: [512]u8 = undefined;
    var writer = std.Io.Writer.fixed(&buffer);
    try writeJsonSchema(Value, &writer, &.{ .new_line = .{} }, &.input);
    try testing.expectEqualStrings(
        \\{
        \\  "type": "object",
        \\  "properties": {
        \\    "a": {
        \\      "enum": [
        \\        "x"
        \\      ]
        \\    },
        \\    "b": {
        \\      "anyOf": [
        \\        {
        \\          "type": "object",
        \\          "properties": {
        \\            "x": {
        \\              "type": "boolean"
        \\            }
        \\          },
        \\          "required": [
        \\            "x"
        \\          ],
        \\          "additionalProperties": false
        \\        }
        \\      ]
        \\    }
        \\  },
        \\  "required": [
        \\    "a",
        \\    "b"
        \\  ]
        \\}
    , writer.buffered());
}

test "readJsonValue should ignore JSON object fields and entries that are not expected" {
    const Value = struct {
        a: f32,
        d: struct { d1: f32 },
        e: std.EnumArray(enum { e1, e2 }, f32),
    };
    var reader = std.Io.Reader.fixed(
        \\{
        \\  "a": 1,
        \\  "b": 2,
        \\  "c": { "c1": 3 },
        \\  "d": { "d1": 4, "d2": 5 },
        \\  "e": { "e1": 6, "e2": 7, "e3": 8 }
        \\}
    );
    const value = try readJsonValue(Value, &reader, null, &.strict);
    try testing.expectEqual(Value{
        .a = 1,
        .d = .{ .d1 = 4 },
        .e = .init(.{ .e1 = 6, .e2 = 7 }),
    }, value);
}

test "readJsonValue should truncate JSON array or string that is longer than expected when too_long is truncate" {
    const options = JsonReadOptions{
        .invalid_value = .fail,
        .too_short = .fail,
        .too_long = .truncate,
        .end_of_document = .require,
    };
    const Value = struct {
        a: [2]f32,
        b: struct { f32, f32 },
        c: misc.BoundedArray(2, f32, 0, false),
        d: misc.BoundedString(2),
    };
    var reader = std.Io.Reader.fixed(
        \\{
        \\  "a": [1, 2, 3],
        \\  "b": [4, 5, 6],
        \\  "c": [7, 8, 9],
        \\  "d": "abc"
        \\}
    );
    const value = try readJsonValue(Value, &reader, null, &options);
    try testing.expectEqual(Value{
        .a = .{ 1, 2 },
        .b = .{ 4, 5 },
        .c = .fromArray(.{ 7, 8 }),
        .d = .fromArray("ab".*),
    }, value);
}

test "readJsonValue should error on JSON array or string that is longer than expected when too_long is fail" {
    const options = JsonReadOptions{
        .invalid_value = .fail,
        .too_short = .fail,
        .too_long = .fail,
        .end_of_document = .require,
    };
    var reader_1 = std.Io.Reader.fixed("[1, 2, 3]");
    try testing.expectError(error.TooLong, readJsonValue([2]f32, &reader_1, null, &options));
    var reader_2 = std.Io.Reader.fixed("[1, 2, 3]");
    try testing.expectError(error.TooLong, readJsonValue(struct { f32, f32 }, &reader_2, null, &options));
    var reader_3 = std.Io.Reader.fixed("[1, 2, 3]");
    const Array = misc.BoundedArray(2, f32, 0, false);
    try testing.expectError(error.TooLong, readJsonValue(Array, &reader_3, null, &options));
    var reader_4 = std.Io.Reader.fixed("\"abc\"");
    const String = misc.BoundedString(2);
    try testing.expectError(error.TooLong, readJsonValue(String, &reader_4, null, &options));
}

test "readJsonValue should succeed on JSON array or string that fits exactly when too_long is fail" {
    const options = JsonReadOptions{
        .invalid_value = .fail,
        .too_short = .fail,
        .too_long = .fail,
        .end_of_document = .require,
    };
    const Value = struct {
        a: [2]f32,
        b: struct { f32, f32 },
        c: misc.BoundedArray(2, f32, 0, false),
        d: misc.BoundedString(2),
    };
    var reader = std.Io.Reader.fixed(
        \\{ "a": [1, 2], "b": [3, 4], "c": [5, 6], "d": "ab" }
    );
    try testing.expectEqual(Value{
        .a = .{ 1, 2 },
        .b = .{ 3, 4 },
        .c = .fromArray(.{ 5, 6 }),
        .d = .fromArray("ab".*),
    }, try readJsonValue(Value, &reader, null, &options));
}

test "readJsonValue should ignore content after root value when end_of_document is ignore" {
    const options = JsonReadOptions{
        .invalid_value = .fail,
        .too_short = .fail,
        .too_long = .fail,
        .end_of_document = .ignore,
    };
    const Value = struct { a: f32 };
    var reader_1 = std.Io.Reader.fixed("{ \"a\": 1 } { \"a\": 2 }");
    try testing.expectEqual(Value{ .a = 1 }, try readJsonValue(Value, &reader_1, null, &options));
    var reader_2 = std.Io.Reader.fixed("{ \"a\": 1 } invalid");
    try testing.expectEqual(Value{ .a = 1 }, try readJsonValue(Value, &reader_2, null, &options));
}

test "readJsonValue should error on content after root value when end_of_document is require" {
    const options = JsonReadOptions{
        .invalid_value = .fail,
        .too_short = .fail,
        .too_long = .fail,
        .end_of_document = .require,
    };
    const Value = struct { a: f32 };
    var reader_1 = std.Io.Reader.fixed("{ \"a\": 1 } { \"a\": 2 }");
    try testing.expectError(error.SyntaxError, readJsonValue(Value, &reader_1, null, &options));
    var reader_2 = std.Io.Reader.fixed("{ \"a\": 1 } invalid");
    try testing.expectError(error.SyntaxError, readJsonValue(Value, &reader_2, null, &options));
}

test "readJsonValue should succeed on whitespace after root value when end_of_document is require" {
    const options = JsonReadOptions{
        .invalid_value = .fail,
        .too_short = .fail,
        .too_long = .fail,
        .end_of_document = .require,
    };
    const Value = struct { a: f32 };
    var reader = std.Io.Reader.fixed("{ \"a\": 1 } \n\t ");
    try testing.expectEqual(Value{ .a = 1 }, try readJsonValue(Value, &reader, null, &options));
}

test "readLargeJsonArray should ignore content after the array when end_of_document is ignore" {
    const options = JsonReadOptions{
        .invalid_value = .fail,
        .too_short = .fail,
        .too_long = .fail,
        .end_of_document = .ignore,
    };
    var reader = std.Io.Reader.fixed("[1, 2] [3]");
    var list = try readLargeJsonArray(f32, testing.allocator, &reader, null, &options);
    defer list.deinit(testing.allocator);
    try testing.expectEqualSlices(f32, &.{ 1, 2 }, list.items);
}

test "readLargeJsonArray should error on content after the array when end_of_document is require" {
    const options = JsonReadOptions{
        .invalid_value = .fail,
        .too_short = .fail,
        .too_long = .fail,
        .end_of_document = .require,
    };
    var reader = std.Io.Reader.fixed("[1, 2] [3]");
    try testing.expectError(error.SyntaxError, readLargeJsonArray(f32, testing.allocator, &reader, null, &options));
}

test "readJsonValue should use default value for missing value when default exists" {
    const Value = struct {
        a: f32 = -1,
        b: f32 = -2,
        c: struct { c1: f32 = -3, c2: f32 = -4 } = .{ .c1 = -5, .c2 = -6 },
        d: struct { d1: f32 = -7, d2: f32 = -8 } = .{ .d1 = -9, .d2 = -10 },
        e: ?struct { e1: f32 = -11, e2: f32 = -12 } = .{ .e1 = -13, .e2 = -14 },
        f: ?struct { f1: f32 = -15, f2: f32 = -16 } = null,
        g: std.EnumArray(enum { g1, g2 }, f32) = .init(.{ .g1 = -17, .g2 = -18 }),
    };
    var reader = std.Io.Reader.fixed(
        \\{
        \\  "a": 1,
        \\  "d": { "d1": 2 },
        \\  "e": { "e1": 3 },
        \\  "f": { "f1": 4 },
        \\  "g": { "g1": 5 }
        \\}
    );
    const value = try readJsonValue(Value, &reader, &.{}, &.strict);
    try testing.expectEqual(Value{
        .a = 1,
        .b = -2,
        .c = .{ .c1 = -5, .c2 = -6 },
        .d = .{ .d1 = 2, .d2 = -10 },
        .e = .{ .e1 = 3, .e2 = -14 },
        .f = .{ .f1 = 4, .f2 = -16 },
        .g = .init(.{ .g1 = 5, .g2 = -18 }),
    }, value);
}

test "readJsonValue should use default value for invalid value when default exists and invalid_value is use_default" {
    const options = JsonReadOptions{
        .invalid_value = .use_default,
        .too_short = .fail,
        .too_long = .fail,
        .end_of_document = .require,
    };
    const Value = struct {
        a: f32 = -1,
        b: f32 = -2,
        c: struct { c1: f32 = -3, c2: f32 = -4 } = .{ .c1 = -5, .c2 = -6 },
        d: struct { d1: f32 = -7, d2: f32 = -8 } = .{ .d1 = -9, .d2 = -10 },
        e: [3]f32 = .{ -11, -12, -13 },
        f: struct { f32, f32, f32 } = .{ -14, -15, -16 },
        g: ?struct { g1: f32 = -17, g2: f32 = -18 } = .{ .g1 = -19, .g2 = -20 },
        h: ?struct { h1: f32 = -21, h2: f32 = -22 } = null,
        i: misc.BoundedArray(4, f32, 0, false) = .fromArray(.{ -23, -24 }),
        j: misc.BoundedString(4) = .fromArray("ab".*),
        k: std.EnumArray(enum { k1, k2 }, f32) = .init(.{ .k1 = -25, .k2 = -26 }),
        l: std.EnumArray(enum { l1, l2 }, f32) = .init(.{ .l1 = -27, .l2 = -28 }),
        m: u8 = 1,
        n: u8 = 2,
        o: f32 = -29,
        p: f64 = -30,
        q: f32 = -31,
        r: union(enum) { r1: u8, r2: u8 } = .{ .r2 = 3 },
    };
    var reader = std.Io.Reader.fixed(
        \\{
        \\  "a": 1,
        \\  "b": [false, false, false],
        \\  "c": false,
        \\  "d": { "d1": 2, "d2": false },
        \\  "e": [3, false, 4],
        \\  "f": [5, false, 6],
        \\  "g": { "g1": 7, "g2": false },
        \\  "h": { "h1": 8, "h2": false },
        \\  "i": [9, false, 10],
        \\  "j": false,
        \\  "k": { "k1": 11, "k2": false },
        \\  "l": false,
        \\  "m": 256,
        \\  "n": -1,
        \\  "o": 1e39,
        \\  "p": -1e309,
        \\  "q": "1.5",
        \\  "r": { "r3": 4 }
        \\}
    );
    const value = try readJsonValue(Value, &reader, &.{}, &options);
    try testing.expectEqual(Value{
        .a = 1,
        .b = -2,
        .c = .{ .c1 = -5, .c2 = -6 },
        .d = .{ .d1 = 2, .d2 = -10 },
        .e = .{ 3, -12, 4 },
        .f = .{ 5, -15, 6 },
        .g = .{ .g1 = 7, .g2 = -20 },
        .h = .{ .h1 = 8, .h2 = -22 },
        .i = .fromArray(.{ 9, -24, 10 }),
        .j = .fromArray("ab".*),
        .k = .init(.{ .k1 = 11, .k2 = -26 }),
        .l = .init(.{ .l1 = -27, .l2 = -28 }),
        .m = 1,
        .n = 2,
        .o = -29,
        .p = -30,
        .q = -31,
        .r = .{ .r2 = 3 },
    }, value);
}

test "readJsonValue should error on invalid value when default exists and invalid_value is fail" {
    const options = JsonReadOptions{
        .invalid_value = .fail,
        .too_short = .fail,
        .too_long = .fail,
        .end_of_document = .require,
    };
    var reader_1 = std.Io.Reader.fixed("{ \"a\": false }");
    try testing.expectError(error.UnexpectedToken, readJsonValue(struct { a: f32 = -1 }, &reader_1, null, &options));
    var reader_2 = std.Io.Reader.fixed("{ \"a\": false }");
    try testing.expectError(error.UnexpectedToken, readJsonValue(struct { a: f32 }, &reader_2, &.{ .a = -1 }, &options));
    var reader_3 = std.Io.Reader.fixed("{ \"a\": 256 }");
    try testing.expectError(error.Overflow, readJsonValue(struct { a: u8 = 1 }, &reader_3, null, &options));
    var reader_4 = std.Io.Reader.fixed("{ \"a\": -1 }");
    try testing.expectError(error.Overflow, readJsonValue(struct { a: u8 = 1 }, &reader_4, null, &options));
    var reader_5 = std.Io.Reader.fixed("{ \"a\": { \"c\": 1 } }");
    const Union = union(enum) { b: u8 };
    try testing.expectError(
        error.InvalidEnumValue,
        readJsonValue(struct { a: Union = .{ .b = 1 } }, &reader_5, null, &options),
    );
    var reader_6 = std.Io.Reader.fixed("{ \"a\": 1e39 }");
    try testing.expectError(error.Overflow, readJsonValue(struct { a: f32 = -1 }, &reader_6, null, &options));
    var reader_7 = std.Io.Reader.fixed("{ \"a\": -1e309 }");
    try testing.expectError(error.Overflow, readJsonValue(struct { a: f64 = -1 }, &reader_7, null, &options));
    var reader_8 = std.Io.Reader.fixed("{ \"a\": \"1.5\" }");
    try testing.expectError(error.InvalidFloatString, readJsonValue(struct { a: f32 = -1 }, &reader_8, null, &options));
}

test "readJsonValue should use default value for JSON array that is shorter than expected when default exists and too_short is use_default" {
    const options = JsonReadOptions{
        .invalid_value = .fail,
        .too_short = .use_default,
        .too_long = .fail,
        .end_of_document = .require,
    };
    const Value = struct {
        a: [3]f32 = .{ -1, -2, -3 },
        b: struct { f32, f32, f32 } = .{ -4, -5, -6 },
    };
    var reader = std.Io.Reader.fixed("{ \"a\": [1, 2], \"b\": [3, 4] }");
    try testing.expectEqual(
        Value{ .a = .{ 1, 2, -3 }, .b = .{ 3, 4, -6 } },
        try readJsonValue(Value, &reader, null, &options),
    );
}

test "readJsonValue should error on JSON array that is shorter than expected when default exists and too_short is fail" {
    const options = JsonReadOptions{
        .invalid_value = .fail,
        .too_short = .fail,
        .too_long = .fail,
        .end_of_document = .require,
    };
    var reader_1 = std.Io.Reader.fixed("{ \"a\": [1, 2] }");
    const Array = struct { a: [3]f32 = .{ -1, -2, -3 } };
    try testing.expectError(error.EarlyEnd, readJsonValue(Array, &reader_1, null, &options));
    var reader_2 = std.Io.Reader.fixed("{ \"a\": [1, 2] }");
    const Tuple = struct { a: struct { f32, f32, f32 } = .{ -1, -2, -3 } };
    try testing.expectError(error.EarlyEnd, readJsonValue(Tuple, &reader_2, null, &options));
}

test "readJsonValue should resolve mixed field order in JSON objects" {
    const Value = struct {
        a: struct { a1: f32, a2: f32 },
        b: struct { b1: f32, b2: f32 },
        c: std.EnumArray(enum { c1, c2 }, f32),
        d: std.EnumArray(enum { d1, d2 }, f32),
    };
    var reader = std.Io.Reader.fixed(
        \\{
        \\  "a": { "a1": 1, "a2": 2 },
        \\  "d": { "d2": 8, "d1": 7 },
        \\  "c": { "c1": 5, "c2": 6 },
        \\  "b": { "b2": 4, "b1": 3 }
        \\}
    );
    const value = try readJsonValue(Value, &reader, null, &.strict);
    try testing.expectEqual(Value{
        .a = .{ .a1 = 1, .a2 = 2 },
        .b = .{ .b1 = 3, .b2 = 4 },
        .c = .init(.{ .c1 = 5, .c2 = 6 }),
        .d = .init(.{ .d1 = 7, .d2 = 8 }),
    }, value);
}

test "readJsonValue should fail when struct field is missing and default does not exist" {
    var reader = std.Io.Reader.fixed("{ \"a\": 1 }");
    try testing.expectError(error.FieldNotFound, readJsonValue(struct { a: f32, b: f32 }, &reader, null, &.strict));
}

test "readJsonValue should fail when nested struct field is missing and default does not exist" {
    var reader = std.Io.Reader.fixed("{ \"a\": { \"a1\": 1 } }");
    const Value = struct { a: struct { a1: f32, a2: f32 } };
    try testing.expectError(error.FieldNotFound, readJsonValue(Value, &reader, null, &.strict));
}

test "readJsonValue should use struct field default value when field is missing and default does not exist" {
    var reader = std.Io.Reader.fixed("{ \"a\": 1 }");
    const Value = struct { a: f32, b: f32 = -1 };
    try testing.expectEqual(Value{ .a = 1, .b = -1 }, try readJsonValue(Value, &reader, null, &.strict));
}

test "readJsonValue should fail when JSON array is shorter than expected and default does not exist" {
    var reader = std.Io.Reader.fixed("[1, 2]");
    try testing.expectError(error.EarlyEnd, readJsonValue([3]f32, &reader, null, &.strict));
}

test "readJsonValue should fail when JSON tuple is shorter than expected and default does not exist" {
    var reader = std.Io.Reader.fixed("[1, 2]");
    try testing.expectError(error.EarlyEnd, readJsonValue(struct { f32, f32, f32 }, &reader, null, &.strict));
}

test "readJsonValue should fail when nested JSON array is shorter than expected and default does not exist" {
    var reader = std.Io.Reader.fixed("{ \"a\": [1, 2] }");
    try testing.expectError(error.EarlyEnd, readJsonValue(struct { a: [3]f32 }, &reader, null, &.strict));
}

test "readJsonValue should fail when nested JSON tuple is shorter than expected and default does not exist" {
    var reader = std.Io.Reader.fixed("{ \"a\": [1, 2] }");
    try testing.expectError(error.EarlyEnd, readJsonValue(struct { a: struct { f32, f32, f32 } }, &reader, null, &.strict));
}

test "readJsonValue should fail when optional payload's field is missing and default does not exist" {
    var reader = std.Io.Reader.fixed("{ \"a\": 1 }");
    try testing.expectError(error.FieldNotFound, readJsonValue(?struct { a: f32, b: f32 }, &reader, null, &.strict));
}

test "readJsonValue should fail when enum array entry is missing and default does not exist" {
    var reader = std.Io.Reader.fixed("{ \"a\": 1 }");
    try testing.expectError(error.EntryNotFound, readJsonValue(std.EnumArray(enum { a, b }, f32), &reader, null, &.strict));
}

test "readJsonValue should sanitize values of types that have a sanitize function" {
    const Sanitized = struct {
        value: u8,
        pub fn sanitize(self: *@This()) void {
            self.value = @min(self.value, 10);
        }
    };
    const Value = struct {
        a: Sanitized,
        b: [2]Sanitized,
        c: ?Sanitized,
        d: union(enum) { x: Sanitized, y: u8 },
        sanitized_a: u8 = 0,
        pub fn sanitize(self: *@This()) void {
            self.sanitized_a = self.a.value;
        }
    };
    var reader = std.Io.Reader.fixed(
        \\{
        \\  "a": { "value": 20 },
        \\  "b": [{ "value": 30 }, { "value": 5 }],
        \\  "c": { "value": 40 },
        \\  "d": { "x": { "value": 50 } }
        \\}
    );
    try testing.expectEqual(Value{
        .a = .{ .value = 10 },
        .b = .{ .{ .value = 10 }, .{ .value = 5 } },
        .c = .{ .value = 10 },
        .d = .{ .x = .{ .value = 10 } },
        .sanitized_a = 10,
    }, try readJsonValue(Value, &reader, null, &.strict));
}

test "readJsonValue should sanitize default values that are used as fallback when invalid_value is use_default" {
    const options = JsonReadOptions{
        .invalid_value = .use_default,
        .too_short = .use_default,
        .too_long = .truncate,
        .end_of_document = .require,
    };
    const Sanitized = struct {
        value: u8,
        pub fn sanitize(self: *@This()) void {
            self.value = @min(self.value, 10);
        }
    };
    const Value = struct {
        a: Sanitized = .{ .value = 50 },
        b: Sanitized = .{ .value = 60 },
    };
    var reader = std.Io.Reader.fixed("{ \"a\": { \"value\": \"invalid\" } }");
    try testing.expectEqual(
        Value{ .a = .{ .value = 10 }, .b = .{ .value = 10 } },
        try readJsonValue(Value, &reader, null, &options),
    );
}

test "readJsonValue should sanitize default values that are used for missing values" {
    const Sanitized = struct {
        value: u8,
        pub fn sanitize(self: *@This()) void {
            self.value = @min(self.value, 10);
        }
    };
    const Value = struct {
        a: Sanitized = .{ .value = 50 },
        b: struct { b1: Sanitized, b2: Sanitized } = .{ .b1 = .{ .value = 60 }, .b2 = .{ .value = 70 } },
        c: std.EnumArray(enum { c1, c2 }, Sanitized) = .init(.{ .c1 = .{ .value = 80 }, .c2 = .{ .value = 90 } }),
    };
    var reader = std.Io.Reader.fixed(
        \\{ "b": { "b1": { "value": 1 } }, "c": { "c1": { "value": 2 } } }
    );
    try testing.expectEqual(Value{
        .a = .{ .value = 10 },
        .b = .{ .b1 = .{ .value = 1 }, .b2 = .{ .value = 10 } },
        .c = .init(.{ .c1 = .{ .value = 2 }, .c2 = .{ .value = 10 } }),
    }, try readJsonValue(Value, &reader, &.{}, &.strict));
}

test "readJsonValue should sanitize default values that are used for missing array elements when too_short is use_default" {
    const options = JsonReadOptions{
        .invalid_value = .fail,
        .too_short = .use_default,
        .too_long = .fail,
        .end_of_document = .require,
    };
    const Sanitized = struct {
        value: u8,
        pub fn sanitize(self: *@This()) void {
            self.value = @min(self.value, 10);
        }
    };
    const Value = struct {
        a: [2]Sanitized = .{ .{ .value = 50 }, .{ .value = 60 } },
        b: struct { Sanitized, Sanitized } = .{ .{ .value = 70 }, .{ .value = 80 } },
    };
    var reader = std.Io.Reader.fixed(
        \\{ "a": [{ "value": 1 }], "b": [{ "value": 2 }] }
    );
    try testing.expectEqual(Value{
        .a = .{ .{ .value = 1 }, .{ .value = 10 } },
        .b = .{ .{ .value = 2 }, .{ .value = 10 } },
    }, try readJsonValue(Value, &reader, null, &options));
}

test "readJsonValue should read fields that were saved under an alias" {
    const Inner = struct {
        c: f32,
        pub const field_aliases: misc.FieldAliases(@This()) = .{ .c = &.{"old_c"} };
    };
    const Union = union(enum) {
        x: u8,
        y: u16,
        pub const field_aliases: misc.FieldAliases(@This()) = .{ .x = &.{"old_x"} };
    };
    const Packed = packed struct(u16) {
        x: u8,
        y: u8,
        pub const field_aliases: misc.FieldAliases(@This()) = .{ .x = &.{"old_x"} };
    };
    const Enum = enum {
        x,
        y,
        pub const field_aliases: misc.FieldAliases(@This()) = .{ .x = &.{"old_x"} };
    };
    const Value = struct {
        a: f32,
        b: f32,
        inner: [2]?Inner,
        @"union": Union,
        @"packed": Packed,
        @"enum": Enum,
        enum_array: std.EnumArray(Enum, f32),
        pub const field_aliases: misc.FieldAliases(@This()) = .{
            .a = &.{"old_a"},
            .b = &.{ "old_b", "older_b" },
        };
    };
    var reader = std.Io.Reader.fixed(
        \\{
        \\  "old_a": 1,
        \\  "older_b": 2,
        \\  "inner": [{ "old_c": 3 }, null],
        \\  "union": { "old_x": 4 },
        \\  "packed": { "old_x": 5, "y": 6 },
        \\  "enum": "old_x",
        \\  "enum_array": { "old_x": 7, "y": 8 }
        \\}
    );
    try testing.expectEqual(Value{
        .a = 1,
        .b = 2,
        .inner = .{ .{ .c = 3 }, null },
        .@"union" = .{ .x = 4 },
        .@"packed" = .{ .x = 5, .y = 6 },
        .@"enum" = .x,
        .enum_array = .init(.{ .x = 7, .y = 8 }),
    }, try readJsonValue(Value, &reader, null, &.strict));
}

test "readJsonValue should read values saved under the field name when the field has aliases" {
    const Enum = enum {
        x,
        pub const field_aliases: misc.FieldAliases(@This()) = .{ .x = &.{"old_x"} };
    };
    const Union = union(enum) {
        x: u8,
        pub const field_aliases: misc.FieldAliases(@This()) = .{ .x = &.{"old_x"} };
    };
    const Value = struct {
        a: f32,
        b: Enum,
        c: Union,
        pub const field_aliases: misc.FieldAliases(@This()) = .{
            .a = &.{"old_a"},
            .b = &.{"old_b"},
            .c = &.{"old_c"},
        };
    };
    var reader = std.Io.Reader.fixed(
        \\{ "a": 1, "b": "x", "c": { "x": 2 } }
    );
    try testing.expectEqual(
        Value{ .a = 1, .b = .x, .c = .{ .x = 2 } },
        try readJsonValue(Value, &reader, null, &.strict),
    );
}

test "writeJsonValue should not write new lines around union tag when whitespace is new line" {
    const Value = struct {
        a: union(enum) { x: u8, y: u8 },
        b: union(enum) { x: struct { c: u8, d: u8 }, y: u8 },
    };
    const value = Value{ .a = .{ .x = 1 }, .b = .{ .x = .{ .c = 2, .d = 3 } } };
    var buffer: [128]u8 = undefined;
    var writer = std.Io.Writer.fixed(&buffer);
    try writeJsonValue(Value, &value, &writer, &.{ .new_line = .{} }, null);
    try testing.expectEqualStrings(
        \\{
        \\  "a": { "x": 1 },
        \\  "b": { "x": {
        \\    "c": 2,
        \\    "d": 3
        \\  } }
        \\}
    , buffer[0..writer.end]);
}

test "writeJsonValue should write bounded strings and byte slices as JSON strings and other arrays and slices as JSON arrays" {
    const Value = struct {
        a: misc.BoundedString(4),
        b: misc.BoundedArray(4, u8, 0, true),
        c: []const u8,
        d: [:0]const u8,
        e: []const u16,
        f: []const []const u8,
        g: ?[]const u8,
        h: union(enum) { text: []const u8 },
        i: [2][]const u8,
        j: misc.BoundedArray(2, []const u8, "", false),
        k: std.EnumArray(enum { x, y }, []const u8),
        l: struct { []const u8, u8 },
    };
    const value = Value{
        .a = .fromArray("ab".*),
        .b = .fromArray("ab".*),
        .c = "cd",
        .d = "ef",
        .e = &.{ 97, 98 },
        .f = &.{ "gh", "ij" },
        .g = "kl",
        .h = .{ .text = "mn" },
        .i = .{ "op", "qr" },
        .j = .fromArray(.{"st"}),
        .k = .init(.{ .x = "uv", .y = "wx" }),
        .l = .{ "yz", 1 },
    };
    var buffer: [512]u8 = undefined;
    var writer = std.Io.Writer.fixed(&buffer);
    try writeJsonValue(Value, &value, &writer, &.{ .new_line = .{} }, null);
    try testing.expectEqualStrings(
        \\{
        \\  "a": "ab",
        \\  "b": [
        \\    97,
        \\    98
        \\  ],
        \\  "c": "cd",
        \\  "d": "ef",
        \\  "e": [
        \\    97,
        \\    98
        \\  ],
        \\  "f": [
        \\    "gh",
        \\    "ij"
        \\  ],
        \\  "g": "kl",
        \\  "h": { "text": "mn" },
        \\  "i": [
        \\    "op",
        \\    "qr"
        \\  ],
        \\  "j": [
        \\    "st"
        \\  ],
        \\  "k": {
        \\    "x": "uv",
        \\    "y": "wx"
        \\  },
        \\  "l": [
        \\    "yz",
        \\    1
        \\  ]
        \\}
    , writer.buffered());
}

test "write functions should write slices that are the value itself or the elements of a large array" {
    const value: []const u8 = "ab";
    const elements = [_][]const u8{ "cd", "ef" };
    var buffer: [64]u8 = undefined;
    var writer = std.Io.Writer.fixed(&buffer);
    try writeJsonValue([]const u8, &value, &writer, &.none, null);
    try writer.writeByte(' ');
    try writeJsonValueInner([]const u8, &value, &writer, &.none, null);
    try writer.writeByte(' ');
    try writeLargeJsonArray([]const u8, &elements, &writer, null);
    try writer.writeByte(' ');
    try writeLargeJsonArrayInner([]const u8, &elements, &writer, null);
    try testing.expectEqualStrings(
        \\"ab" "ab" [
        \\"cd",
        \\"ef"] [
        \\"cd",
        \\"ef"]
    , writer.buffered());
}

test "writeJsonValue should write field names and not aliases" {
    const Enum = enum {
        x,
        pub const field_aliases: misc.FieldAliases(@This()) = .{ .x = &.{"old_x"} };
    };
    const Union = union(enum) {
        x: u8,
        pub const field_aliases: misc.FieldAliases(@This()) = .{ .x = &.{"old_x"} };
    };
    const Packed = packed struct(u8) {
        x: u8,
        pub const field_aliases: misc.FieldAliases(@This()) = .{ .x = &.{"old_x"} };
    };
    const Value = struct {
        a: Enum,
        b: Union,
        c: Packed,
        pub const field_aliases: misc.FieldAliases(@This()) = .{
            .a = &.{"old_a"},
            .b = &.{"old_b"},
            .c = &.{"old_c"},
        };
    };
    const value = Value{ .a = .x, .b = .{ .x = 1 }, .c = .{ .x = 2 } };
    var buffer: [128]u8 = undefined;
    var writer = std.Io.Writer.fixed(&buffer);
    try writeJsonValue(Value, &value, &writer, &.none, null);
    try testing.expectEqualStrings(
        \\{"a":"x","b":{"x":1},"c":{"x":2}}
    , buffer[0..writer.end]);
}

test "writeJsonValue should write NaN and infinity as strings" {
    const Value = struct { a: f32, b: f64, c: f32, d: f64, e: f32 };
    const value = Value{
        .a = std.math.nan(f32),
        .b = -std.math.nan(f64),
        .c = std.math.inf(f32),
        .d = -std.math.inf(f64),
        .e = -0.0,
    };
    var buffer: [128]u8 = undefined;
    var writer = std.Io.Writer.fixed(&buffer);
    try writeJsonValue(Value, &value, &writer, &.none, null);
    try testing.expectEqualStrings(
        \\{"a":"NaN","b":"NaN","c":"Infinity","d":"-Infinity","e":-0}
    , buffer[0..writer.end]);
}

test "readJsonValue should read NaN and infinity from strings" {
    const Value = struct { a: f32, b: f64, c: f32, d: f64, e: f32, f: f64 };
    var reader = std.Io.Reader.fixed(
        \\{
        \\  "a": "NaN",
        \\  "b": "-nan",
        \\  "c": "Infinity",
        \\  "d": "inf",
        \\  "e": "-Infinity",
        \\  "f": "-inf"
        \\}
    );
    const value = try readJsonValue(Value, &reader, null, &.strict);
    try testing.expect(std.math.isNan(value.a));
    try testing.expect(std.math.isNan(value.b));
    try testing.expectEqual(std.math.inf(f32), value.c);
    try testing.expectEqual(std.math.inf(f64), value.d);
    try testing.expectEqual(-std.math.inf(f32), value.e);
    try testing.expectEqual(-std.math.inf(f64), value.f);
}

test "writeJsonValue should use writeJson when the type declares it" {
    const Custom = enum(i32) {
        a = 1,
        b = 2,
        pub fn writeJson(self: *const @This(), writer: *std.Io.Writer, whitespace: *const JsonWhitespace) !void {
            const value = @backingInt(self.*);
            try writeJsonValueInner(i32, &value, writer, whitespace, null);
        }
        pub fn writeJsonSchema(_: *std.Io.Writer, _: *const JsonWhitespace, _: *const JsonSchemaOptions) !void {
            unreachable;
        }
        pub fn readJson(
            _: *@This(),
            _: *std.json.Reader,
            _: std.mem.Allocator,
            _: ?*const @This(),
            _: *const JsonReadOptions,
        ) !void {
            unreachable;
        }
    };
    const Value = struct { first: Custom, second: Custom };
    const value = Value{ .first = .a, .second = .b };
    var buffer: [64]u8 = undefined;
    var writer = std.Io.Writer.fixed(&buffer);
    try writeJsonValue(Value, &value, &writer, &.none, null);
    try testing.expectEqualStrings("{\"first\":1,\"second\":2}", buffer[0..writer.end]);
}

test "readJsonValue should use readJson when the type declares it" {
    const Custom = enum(i32) {
        a = 1,
        b = 2,
        pub fn writeJson(_: *const @This(), _: *std.Io.Writer, _: *const JsonWhitespace) !void {
            unreachable;
        }
        pub fn writeJsonSchema(_: *std.Io.Writer, _: *const JsonWhitespace, _: *const JsonSchemaOptions) !void {
            unreachable;
        }
        pub fn readJson(
            self: *@This(),
            reader: *std.json.Reader,
            allocator: std.mem.Allocator,
            _: ?*const @This(),
            options: *const JsonReadOptions,
        ) !void {
            var value: i32 = undefined;
            try readJsonValueInner(i32, reader, allocator, &value, null, options);
            self.* = switch (value) {
                1 => .a,
                2 => .b,
                else => return error.InvalidValue,
            };
        }
    };
    const Value = struct { first: Custom, second: Custom };
    var reader = std.Io.Reader.fixed("{ \"first\": 1, \"second\": 2 }");
    try testing.expectEqual(Value{ .first = .a, .second = .b }, try readJsonValue(Value, &reader, null, &.strict));
}

test "writeJsonSchema should define types written in more than one place once when default values are excluded and all values are required" {
    const Point = struct { x: bool, y: bool };
    const Value = struct { a: Point, b: Point, c: bool };
    var buffer: [2048]u8 = undefined;
    var writer = std.Io.Writer.fixed(&buffer);
    try writeJsonSchema(Value, &writer, &.{ .new_line = .{} }, &.output);
    try testing.expectEqualStrings(
        \\{
        \\  "type": "object",
        \\  "properties": {
        \\    "a": {
        \\      "$ref": "#/$defs/Point"
        \\    },
        \\    "b": {
        \\      "$ref": "#/$defs/Point"
        \\    },
        \\    "c": {
        \\      "type": "boolean"
        \\    }
        \\  },
        \\  "required": [
        \\    "a",
        \\    "b",
        \\    "c"
        \\  ],
        \\  "$defs": {
        \\    "Point": {
        \\      "type": "object",
        \\      "properties": {
        \\        "x": {
        \\          "type": "boolean"
        \\        },
        \\        "y": {
        \\          "type": "boolean"
        \\        }
        \\      },
        \\      "required": [
        \\        "x",
        \\        "y"
        \\      ]
        \\    }
        \\  }
        \\}
    , writer.buffered());
}

test "writeJsonSchema should write types inline that are written in only one place of a definition" {
    const Point = struct { x: bool };
    const Inner = struct { point: Point, flag: bool };
    const Value = struct { first: Inner, second: Inner };
    var buffer: [2048]u8 = undefined;
    var writer = std.Io.Writer.fixed(&buffer);
    try writeJsonSchema(Value, &writer, &.{ .new_line = .{} }, &.output);
    try testing.expectEqualStrings(
        \\{
        \\  "type": "object",
        \\  "properties": {
        \\    "first": {
        \\      "$ref": "#/$defs/Inner"
        \\    },
        \\    "second": {
        \\      "$ref": "#/$defs/Inner"
        \\    }
        \\  },
        \\  "required": [
        \\    "first",
        \\    "second"
        \\  ],
        \\  "$defs": {
        \\    "Inner": {
        \\      "type": "object",
        \\      "properties": {
        \\        "point": {
        \\          "type": "object",
        \\          "properties": {
        \\            "x": {
        \\              "type": "boolean"
        \\            }
        \\          },
        \\          "required": [
        \\            "x"
        \\          ]
        \\        },
        \\        "flag": {
        \\          "type": "boolean"
        \\        }
        \\      },
        \\      "required": [
        \\        "point",
        \\        "flag"
        \\      ]
        \\    }
        \\  }
        \\}
    , writer.buffered());
}

test "writeJsonSchema should not define array elements since their schema is written in one place" {
    const Point = struct { x: bool };
    const Value = struct { points: [2]Point };
    var buffer: [2048]u8 = undefined;
    var writer = std.Io.Writer.fixed(&buffer);
    try writeJsonSchema(Value, &writer, &.{ .new_line = .{} }, &.output);
    try testing.expectEqualStrings(
        \\{
        \\  "type": "object",
        \\  "properties": {
        \\    "points": {
        \\      "type": "array",
        \\      "items": {
        \\        "type": "object",
        \\        "properties": {
        \\          "x": {
        \\            "type": "boolean"
        \\          }
        \\        },
        \\        "required": [
        \\          "x"
        \\        ]
        \\      },
        \\      "minItems": 2,
        \\      "maxItems": 2
        \\    }
        \\  },
        \\  "required": [
        \\    "points"
        \\  ]
        \\}
    , writer.buffered());
}

test "writeJsonSchema should number definitions of different types that have the same name" {
    const A = struct {
        const Point = struct { x: bool };
    };
    const B = struct {
        const Point = struct { y: bool };
    };
    const Value = struct { a: A.Point, b: A.Point, c: B.Point, d: B.Point };
    var buffer: [2048]u8 = undefined;
    var writer = std.Io.Writer.fixed(&buffer);
    try writeJsonSchema(Value, &writer, &.{ .new_line = .{} }, &.output);
    try testing.expectEqualStrings(
        \\{
        \\  "type": "object",
        \\  "properties": {
        \\    "a": {
        \\      "$ref": "#/$defs/Point"
        \\    },
        \\    "b": {
        \\      "$ref": "#/$defs/Point"
        \\    },
        \\    "c": {
        \\      "$ref": "#/$defs/Point2"
        \\    },
        \\    "d": {
        \\      "$ref": "#/$defs/Point2"
        \\    }
        \\  },
        \\  "required": [
        \\    "a",
        \\    "b",
        \\    "c",
        \\    "d"
        \\  ],
        \\  "$defs": {
        \\    "Point": {
        \\      "type": "object",
        \\      "properties": {
        \\        "x": {
        \\          "type": "boolean"
        \\        }
        \\      },
        \\      "required": [
        \\        "x"
        \\      ]
        \\    },
        \\    "Point2": {
        \\      "type": "object",
        \\      "properties": {
        \\        "y": {
        \\          "type": "boolean"
        \\        }
        \\      },
        \\      "required": [
        \\        "y"
        \\      ]
        \\    }
        \\  }
        \\}
    , writer.buffered());
}

test "writeJsonSchema should define repeated optionals, numbers and slices by their type names" {
    const Value = struct { a: ?u32, b: ?u32, c: f32, d: f32, e: []const u16, f: []const u16 };
    var buffer: [4096]u8 = undefined;
    var writer = std.Io.Writer.fixed(&buffer);
    try writeJsonSchema(Value, &writer, &.{ .new_line = .{} }, &.output);
    try testing.expectEqualStrings(
        \\{
        \\  "type": "object",
        \\  "properties": {
        \\    "a": {
        \\      "$ref": "#/$defs/Optional_u32"
        \\    },
        \\    "b": {
        \\      "$ref": "#/$defs/Optional_u32"
        \\    },
        \\    "c": {
        \\      "$ref": "#/$defs/f32"
        \\    },
        \\    "d": {
        \\      "$ref": "#/$defs/f32"
        \\    },
        \\    "e": {
        \\      "$ref": "#/$defs/Slice_u16"
        \\    },
        \\    "f": {
        \\      "$ref": "#/$defs/Slice_u16"
        \\    }
        \\  },
        \\  "required": [
        \\    "a",
        \\    "b",
        \\    "c",
        \\    "d",
        \\    "e",
        \\    "f"
        \\  ],
        \\  "$defs": {
        \\    "Optional_u32": {
        \\      "anyOf": [
        \\        {
        \\          "type": "integer",
        \\          "minimum": 0,
        \\          "maximum": 4294967295
        \\        },
        \\        {
        \\          "type": "null"
        \\        }
        \\      ]
        \\    },
        \\    "f32": {
        \\      "anyOf": [
        \\        {
        \\          "type": "number"
        \\        },
        \\        {
        \\          "enum": [
        \\            "NaN",
        \\            "Infinity",
        \\            "-Infinity"
        \\          ]
        \\        }
        \\      ]
        \\    },
        \\    "Slice_u16": {
        \\      "type": "array",
        \\      "items": {
        \\        "type": "integer",
        \\        "minimum": 0,
        \\        "maximum": 65535
        \\      }
        \\    }
        \\  }
        \\}
    , writer.buffered());
}

test "writeJsonSchema should not define types when the schema depends on default values" {
    const Point = struct { x: bool };
    const Value = struct { a: Point, b: Point };
    var buffer: [2048]u8 = undefined;
    var writer = std.Io.Writer.fixed(&buffer);
    try writeJsonSchema(Value, &writer, &.{ .new_line = .{} }, &.input);
    try testing.expectEqualStrings(
        \\{
        \\  "type": "object",
        \\  "properties": {
        \\    "a": {
        \\      "type": "object",
        \\      "properties": {
        \\        "x": {
        \\          "type": "boolean"
        \\        }
        \\      },
        \\      "required": [
        \\        "x"
        \\      ]
        \\    },
        \\    "b": {
        \\      "type": "object",
        \\      "properties": {
        \\        "x": {
        \\          "type": "boolean"
        \\        }
        \\      },
        \\      "required": [
        \\        "x"
        \\      ]
        \\    }
        \\  },
        \\  "required": [
        \\    "a",
        \\    "b"
        \\  ]
        \\}
    , writer.buffered());
}

test "writeJsonValue should write only the selected values in their original nesting" {
    const Inner = struct { x: u8 = 1, y: u8 = 2 };
    const Value = struct { a: u8 = 3, inner: Inner = .{}, b: bool = true };
    const selection = try JsonSelection.fromJsonPointers(Value, &.{ "/inner/x", "/b" });
    const value = Value{};
    var buffer: [1024]u8 = undefined;
    var writer = std.Io.Writer.fixed(&buffer);
    try writeJsonValue(Value, &value, &writer, &.{ .new_line = .{} }, &selection);
    try testing.expectEqualStrings(
        \\{
        \\  "inner": {
        \\    "x": 1
        \\  },
        \\  "b": true
        \\}
    , writer.buffered());
}

test "writeJsonValue should write the whole value when selected by an empty JSON pointer" {
    const Inner = struct { x: u8 = 1, y: u8 = 2 };
    const Value = struct { a: u8 = 3, inner: Inner = .{}, b: bool = true };
    const selection = try JsonSelection.fromJsonPointers(Value, &.{""});
    const value = Value{};
    var buffer: [1024]u8 = undefined;
    var writer = std.Io.Writer.fixed(&buffer);
    try writeJsonValue(Value, &value, &writer, &.{ .new_line = .{} }, &selection);
    try testing.expectEqualStrings(
        \\{
        \\  "a": 3,
        \\  "inner": {
        \\    "x": 1,
        \\    "y": 2
        \\  },
        \\  "b": true
        \\}
    , writer.buffered());
}

test "writeJsonValue should write unselected array elements as empty objects" {
    const Point = struct { x: u8, y: u8 };
    const Value = struct { points: [3]Point = .{ .{ .x = 1, .y = 2 }, .{ .x = 3, .y = 4 }, .{ .x = 5, .y = 6 } } };
    const selection = try JsonSelection.fromJsonPointers(Value, &.{"/points/1/y"});
    const value = Value{};
    var buffer: [1024]u8 = undefined;
    var writer = std.Io.Writer.fixed(&buffer);
    try writeJsonValue(Value, &value, &writer, &.{ .new_line = .{} }, &selection);
    try testing.expectEqualStrings(
        \\{
        \\  "points": [
        \\    {},
        \\    {
        \\      "y": 4
        \\    },
        \\    {}
        \\  ]
        \\}
    , writer.buffered());
}

test "writeJsonValue should apply wildcard to every array element together with selections of single elements" {
    const Point = struct { x: u8, y: u8 };
    const Value = struct { points: [3]Point = .{ .{ .x = 1, .y = 2 }, .{ .x = 3, .y = 4 }, .{ .x = 5, .y = 6 } } };
    const selection = try JsonSelection.fromJsonPointers(Value, &.{ "/points/*/x", "/points/0/y" });
    const value = Value{};
    var buffer: [1024]u8 = undefined;
    var writer = std.Io.Writer.fixed(&buffer);
    try writeJsonValue(Value, &value, &writer, &.{ .new_line = .{} }, &selection);
    try testing.expectEqualStrings(
        \\{
        \\  "points": [
        \\    {
        \\      "x": 1,
        \\      "y": 2
        \\    },
        \\    {
        \\      "x": 3
        \\    },
        \\    {
        \\      "x": 5
        \\    }
        \\  ]
        \\}
    , writer.buffered());
}

test "writeJsonValue should write unselected elements of arrays of plain values as empty objects" {
    const Value = struct { values: [3]f32 = .{ 1, 2, 3 }, other: bool = true };
    const selection = try JsonSelection.fromJsonPointers(Value, &.{"/values/1"});
    const value = Value{};
    var buffer: [1024]u8 = undefined;
    var writer = std.Io.Writer.fixed(&buffer);
    try writeJsonValue(Value, &value, &writer, &.{ .new_line = .{} }, &selection);
    try testing.expectEqualStrings(
        \\{
        \\  "values": [
        \\    {},
        \\    2,
        \\    {}
        \\  ]
        \\}
    , writer.buffered());
}

test "writeJsonValue should select enum array entries by key and by wildcard" {
    const Point = struct { x: u8, y: u8 };
    const Key = enum { left, right };
    const Value = struct {
        points: std.EnumArray(Key, Point) = .init(.{ .left = .{ .x = 1, .y = 2 }, .right = .{ .x = 3, .y = 4 } }),
    };
    const selection = try JsonSelection.fromJsonPointers(Value, &.{ "/points/right/x", "/points/*/y" });
    const value = Value{};
    var buffer: [1024]u8 = undefined;
    var writer = std.Io.Writer.fixed(&buffer);
    try writeJsonValue(Value, &value, &writer, &.{ .new_line = .{} }, &selection);
    try testing.expectEqualStrings(
        \\{
        \\  "points": {
        \\    "left": {
        \\      "y": 2
        \\    },
        \\    "right": {
        \\      "x": 3,
        \\      "y": 4
        \\    }
        \\  }
        \\}
    , writer.buffered());
}

test "writeJsonValue should write null optionals and select inside optionals that have a value" {
    const Point = struct { x: u8, y: u8 };
    const Value = struct { some: ?Point = .{ .x = 1, .y = 2 }, none: ?Point = null };
    const selection = try JsonSelection.fromJsonPointers(Value, &.{ "/some/x", "/none/x" });
    const value = Value{};
    var buffer: [1024]u8 = undefined;
    var writer = std.Io.Writer.fixed(&buffer);
    try writeJsonValue(Value, &value, &writer, &.{ .new_line = .{} }, &selection);
    try testing.expectEqualStrings(
        \\{
        \\  "some": {
        \\    "x": 1
        \\  },
        \\  "none": null
        \\}
    , writer.buffered());
}

test "writeJsonValue should only write the elements that bounded arrays and slices contain" {
    const Point = struct { x: u8, y: u8 };
    const Points = misc.BoundedArray(4, Point, .{ .x = 0, .y = 0 }, false);
    const Value = struct {
        points: Points = .fromArray(.{ Point{ .x = 1, .y = 2 }, Point{ .x = 3, .y = 4 } }),
        slice: []const Point = &.{ .{ .x = 5, .y = 6 }, .{ .x = 7, .y = 8 } },
    };
    const selection = try JsonSelection.fromJsonPointers(Value, &.{ "/points/3/x", "/points/0/x", "/slice/3/x", "/slice/0/x" });
    const value = Value{};
    var buffer: [1024]u8 = undefined;
    var writer = std.Io.Writer.fixed(&buffer);
    try writeJsonValue(Value, &value, &writer, &.{ .new_line = .{} }, &selection);
    try testing.expectEqualStrings(
        \\{
        \\  "points": [
        \\    {
        \\      "x": 1
        \\    },
        \\    {}
        \\  ],
        \\  "slice": [
        \\    {
        \\      "x": 5
        \\    },
        \\    {}
        \\  ]
        \\}
    , writer.buffered());
}

test "writeJsonValue should write an empty object for a union whose active variant is not selected" {
    const Point = struct { x: u8, y: u8 };
    const Variant = union(enum) { a: Point, b: Point };
    const Value = struct { first: Variant = .{ .a = .{ .x = 1, .y = 2 } }, second: Variant = .{ .b = .{ .x = 3, .y = 4 } } };
    const selection = try JsonSelection.fromJsonPointers(Value, &.{ "/first/a/x", "/second/a/x" });
    const value = Value{};
    var buffer: [1024]u8 = undefined;
    var writer = std.Io.Writer.fixed(&buffer);
    try writeJsonValue(Value, &value, &writer, &.{ .new_line = .{} }, &selection);
    try testing.expectEqualStrings(
        \\{
        \\  "first": { "a": {
        \\    "x": 1
        \\  } },
        \\  "second": {}
        \\}
    , writer.buffered());
}

test "writeJsonValue should unescape JSON pointer tokens" {
    const Value = struct { @"a/b": u8 = 1, @"c~d": u8 = 2, e: u8 = 3 };
    const selection = try JsonSelection.fromJsonPointers(Value, &.{ "/a~1b", "/c~0d" });
    const value = Value{};
    var buffer: [1024]u8 = undefined;
    var writer = std.Io.Writer.fixed(&buffer);
    try writeJsonValue(Value, &value, &writer, &.{ .new_line = .{} }, &selection);
    try testing.expectEqualStrings(
        \\{
        \\  "a/b": 1,
        \\  "c~d": 2
        \\}
    , writer.buffered());
}

test "JsonSelection.fromJsonPointers should fail with known field names when a field is unknown" {
    const Point = struct { x: u8, y: u8 };
    const Value = struct { a: u8, point: Point, points: [3]Point };
    defer misc.error_context.clear();
    try testing.expectError(error.UnknownField, JsonSelection.fromJsonPointers(Value, &.{"/point/z"}));
    const message = try testing.allocator.print("{f}", .{misc.error_context});
    defer testing.allocator.free(message);
    try testing.expectEqualStrings(
        \\1) Failed to select JSON pointer: /point/z
        \\2) Failed to resolve JSON pointer token: z
        \\3) Unknown field "z". Known fields: x, y
        \\
    , message);
}

test "JsonSelection.fromJsonPointers should fail when a wildcard selects struct fields" {
    const Point = struct { x: u8, y: u8 };
    const Value = struct { a: u8, point: Point, points: [3]Point };
    defer misc.error_context.clear();
    try testing.expectError(error.WildcardNotAllowed, JsonSelection.fromJsonPointers(Value, &.{"/point/*"}));
    const message = try testing.allocator.print("{f}", .{misc.error_context});
    defer testing.allocator.free(message);
    try testing.expectEqualStrings(
        \\1) Failed to select JSON pointer: /point/*
        \\2) Failed to resolve JSON pointer token: *
        \\3) Wildcard can only select array elements and enum array keys.
        \\
    , message);
}

test "JsonSelection.fromJsonPointers should fail when an array index is out of range" {
    const Point = struct { x: u8, y: u8 };
    const Value = struct { a: u8, point: Point, points: [3]Point };
    defer misc.error_context.clear();
    try testing.expectError(error.IndexOutOfRange, JsonSelection.fromJsonPointers(Value, &.{"/points/3/x"}));
    const message = try testing.allocator.print("{f}", .{misc.error_context});
    defer testing.allocator.free(message);
    try testing.expectEqualStrings(
        \\1) Failed to select JSON pointer: /points/3/x
        \\2) Failed to resolve JSON pointer token: 3
        \\3) Index 3 is out of range. The array has 3 elements.
        \\
    , message);
}

test "JsonSelection.fromJsonPointers should fail when an array index is not a number" {
    const Point = struct { x: u8, y: u8 };
    const Value = struct { a: u8, point: Point, points: [3]Point };
    defer misc.error_context.clear();
    try testing.expectError(error.InvalidArrayIndex, JsonSelection.fromJsonPointers(Value, &.{"/points/01/x"}));
    const message = try testing.allocator.print("{f}", .{misc.error_context});
    defer testing.allocator.free(message);
    try testing.expectEqualStrings(
        \\1) Failed to select JSON pointer: /points/01/x
        \\2) Failed to resolve JSON pointer token: 01
        \\3) Failed to parse array index.
        \\4) Expected an array index or "*" but got: "01"
        \\
    , message);
}

test "JsonSelection.fromJsonPointers should fail when selecting a part of a plain value" {
    const Point = struct { x: u8, y: u8 };
    const Value = struct { a: u8, point: Point, points: [3]Point };
    defer misc.error_context.clear();
    try testing.expectError(error.NotSelectable, JsonSelection.fromJsonPointers(Value, &.{"/a/b"}));
    const message = try testing.allocator.print("{f}", .{misc.error_context});
    defer testing.allocator.free(message);
    try testing.expectEqualStrings(
        \\1) Failed to select JSON pointer: /a/b
        \\2) Failed to resolve JSON pointer token: b
        \\3) Can not select a part of a value that has no selectable parts: "b"
        \\
    , message);
}

test "JsonSelection.fromJsonPointers should fail when JSON pointer does not start with a slash" {
    const Point = struct { x: u8, y: u8 };
    const Value = struct { a: u8, point: Point, points: [3]Point };
    defer misc.error_context.clear();
    try testing.expectError(error.InvalidJsonPointer, JsonSelection.fromJsonPointers(Value, &.{"a"}));
    const message = try testing.allocator.print("{f}", .{misc.error_context});
    defer testing.allocator.free(message);
    try testing.expectEqualStrings(
        \\1) Failed to select JSON pointer: a
        \\2) JSON pointer must be empty or start with "/".
        \\
    , message);
}

test "JsonSelection.fromJsonPointers should fail on invalid escape sequences" {
    const Point = struct { x: u8, y: u8 };
    const Value = struct { a: u8, point: Point, points: [3]Point };
    defer misc.error_context.clear();
    try testing.expectError(error.InvalidJsonPointer, JsonSelection.fromJsonPointers(Value, &.{"/a~2"}));
    const message = try testing.allocator.print("{f}", .{misc.error_context});
    defer testing.allocator.free(message);
    try testing.expectEqualStrings(
        \\1) Failed to select JSON pointer: /a~2
        \\2) Failed to read JSON pointer token: a~2
        \\3) Invalid escape sequence in JSON pointer token: a~2
        \\
    , message);
}

test "writeLargeJsonArray should write only the selected values of every element" {
    const Point = struct { x: u8, y: u8 };
    const points = [_]Point{ .{ .x = 1, .y = 2 }, .{ .x = 3, .y = 4 } };
    const selection = try JsonSelection.fromJsonPointers(Point, &.{"/x"});
    var buffer: [256]u8 = undefined;
    var writer = std.Io.Writer.fixed(&buffer);
    try writeLargeJsonArray(Point, &points, &writer, &selection);
    try testing.expectEqualStrings(
        \\[
        \\{"x":1},
        \\{"x":3}]
    , writer.buffered());
}
