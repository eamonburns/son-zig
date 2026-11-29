test "Add Peephole" {
    var arena: std.heap.ArenaAllocator = .init(std.testing.allocator);
    defer arena.deinit();
    var parser: Parser = try .init(arena.allocator(), "return 1+2;");
    try std.testing.expectFmt("return 3;", "{f}", .{try parser.parse()});
}

test "Sub Peephole" {
    var arena: std.heap.ArenaAllocator = .init(std.testing.allocator);
    defer arena.deinit();
    var parser: Parser = try .init(arena.allocator(), "return 1-2;");
    try std.testing.expectFmt("return -1;", "{f}", .{try parser.parse()});
}

test "Mul Peephole" {
    var arena: std.heap.ArenaAllocator = .init(std.testing.allocator);
    defer arena.deinit();
    var parser: Parser = try .init(arena.allocator(), "return 2*3;");
    try std.testing.expectFmt("return 6;", "{f}", .{try parser.parse()});
}

test "Div Peephole" {
    var arena: std.heap.ArenaAllocator = .init(std.testing.allocator);
    defer arena.deinit();
    var parser: Parser = try .init(arena.allocator(), "return 6/3;");
    try std.testing.expectFmt("return 2;", "{f}", .{try parser.parse()});
}

test "Minus Peephole" {
    var arena: std.heap.ArenaAllocator = .init(std.testing.allocator);
    defer arena.deinit();
    var parser: Parser = try .init(arena.allocator(), "return 6/-3;");
    try std.testing.expectFmt("return -2;", "{f}", .{try parser.parse()});
}

test "Example" {
    var arena: std.heap.ArenaAllocator = .init(std.testing.allocator);
    defer arena.deinit();
    var parser: Parser = try .init(arena.allocator(), "return 1+2*3+-5;");
    try std.testing.expectFmt("return 2;", "{f}", .{try parser.parse()});
}

const son = @import("../root.zig");
const Parser = son.Parser;

const std = @import("std");
