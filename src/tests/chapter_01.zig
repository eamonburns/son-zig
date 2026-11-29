test "Simple Program" {
    var arena: std.heap.ArenaAllocator = .init(std.testing.allocator);
    defer arena.deinit();

    var parser: Parser = try .init(arena.allocator(), "return 1;");
    const ret: *Node.Return = try parser.parse();
    const start = Parser.START;

    try expectEqualNodes(&start.node, ret.ctrl.?);
    const expr = ret.expr.?;
    switch (expr.tag) {
        .constant => {
            const con: *Node.Constant = .fromNode(expr);
            try expectEqualNodes(&start.node, con.node.input(0).?);
            try std.testing.expectEqual(
                Type.integerConstant(1),
                con.node.type,
            );
        },
        else => return error.TestFailed,
    }
}

test "Zero" {
    var arena: std.heap.ArenaAllocator = .init(std.testing.allocator);
    defer arena.deinit();

    var parser: Parser = try .init(arena.allocator(), "return 0;");
    _ = try parser.parse();

    const start = Parser.START;
    for (start.node.outputs.items) |opt_use| if (opt_use) |use| {
        if (use.tag == .constant) {
            const con: *Node.Constant = .fromNode(use);
            try std.testing.expectEqual(
                Type.integerConstant(0),
                con.node.type,
            );
        }
    };
}

test "Bad 1" {
    var arena: std.heap.ArenaAllocator = .init(std.testing.allocator);
    defer arena.deinit();
    var parser: Parser = try .init(arena.allocator(), "ret");
    try std.testing.expectError(error.Parse, parser.parse());
}

test "Bad 2" {
    var arena: std.heap.ArenaAllocator = .init(std.testing.allocator);
    defer arena.deinit();
    var parser: Parser = try .init(arena.allocator(), "return 0123;");
    try std.testing.expectError(error.Parse, parser.parse());
}

test "Not Bad 3" {
    var arena: std.heap.ArenaAllocator = .init(std.testing.allocator);
    defer arena.deinit();
    var parser: Parser = try .init(arena.allocator(), "return --12;");
    try std.testing.expectFmt("return 12;", "{f}", .{try parser.parse()});
}

test "Bad 4" {
    var arena: std.heap.ArenaAllocator = .init(std.testing.allocator);
    defer arena.deinit();
    var parser: Parser = try .init(arena.allocator(), "return 100");
    try std.testing.expectError(error.Parse, parser.parse());
}

test "Not Bad 5" {
    var arena: std.heap.ArenaAllocator = .init(std.testing.allocator);
    defer arena.deinit();
    var parser: Parser = try .init(arena.allocator(), "return -100;");
    try std.testing.expectFmt("return -100;", "{f}", .{try parser.parse()});
}

test "Bad 6" {
    var arena: std.heap.ArenaAllocator = .init(std.testing.allocator);
    defer arena.deinit();
    var parser: Parser = try .init(arena.allocator(), "return100");
    try std.testing.expectError(error.Parse, parser.parse());
}

test "Bad 7" {
    var arena: std.heap.ArenaAllocator = .init(std.testing.allocator);
    defer arena.deinit();
    var parser: Parser = try .init(arena.allocator(), "return 1;}");
    try std.testing.expectError(error.Parse, parser.parse());
}

const son = @import("../root.zig");
const Parser = son.Parser;
const Node = son.Node;
const expectEqualNodes = @import("tests.zig").expectEqualNodes;
const Type = son.Type;

const std = @import("std");
