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

test "Bad" {
    // Bad 1
    try testSyntaxError("ret");
    // Bad 2
    try testSyntaxError("return 0123;");
    // Bad 4
    try testSyntaxError("return 100");
    // Bad 6
    try testSyntaxError("return100");
    // Bad 7
    try testSyntaxError("return 1;}");
}

test "Not Bad" {
    // Not Bad 3
    try testParse("return --12;", "return 12;", .{ .peephole = true });
    // Not Bad 5
    try testParse("return -100;", "return -100;", .{ .peephole = true });
}

const son = @import("../root.zig");
const Parser = son.Parser;
const Node = son.Node;
const Type = son.Type;

const tests = @import("tests.zig");
const expectEqualNodes = tests.expectEqualNodes;
const testParse = tests.testParse;
const testSyntaxError = tests.testSyntaxError;

const std = @import("std");
