//! Testing utilities

pub fn expectEqualNodes(expected: *const Node, actual: *const Node) !void {
    try std.testing.expectEqual(expected.tag, actual.tag);
    if (expected.id != actual.id) {
        std.testing.failPrint("expected {f}, found {f}", .{
            expected.fmtUniqueName(), actual.fmtUniqueName(),
        });
        return error.TestExpectedEqual;
    }
}

pub const TestParseOptions = struct {
    peephole: bool = false,
};

pub fn testParse(source: [:0]const u8, expected: [:0]const u8, options: TestParseOptions) !void {
    const saved_disable_peephole = Node.disable_peephole;
    if (!options.peephole) {
        Node.disable_peephole = true;
    }
    defer Node.disable_peephole = saved_disable_peephole;

    var arena: std.heap.ArenaAllocator = .init(std.testing.allocator);
    defer arena.deinit();
    var parser: son.Parser = try .init(arena.allocator(), source);
    try std.testing.expectFmt(expected, "{f}", .{try parser.parse()});
}

pub fn testSyntaxError(source: [:0]const u8) !void {
    var arena: std.heap.ArenaAllocator = .init(std.testing.allocator);
    defer arena.deinit();
    var parser: Parser = try .init(arena.allocator(), source);
    const ret = parser.parse() catch |err| switch (err) {
        error.Parse => return,
        else => |e| return e,
    };
    std.testing.failPrint("expected a parse error, found {any}", .{ret});
    return error.TestExpectedError;
}

const son = @import("../root.zig");
const Parser = son.Parser;
const Node = son.Node;

const std = @import("std");
