test "Simple Program" {
    var arena: std.heap.ArenaAllocator = .init(std.testing.allocator);
    defer arena.deinit();

    var parser: Parser = try .init(arena.allocator(), "return 1;");
    const ret = try parser.parse();
    const start = Parser.START;

    try expectEqualNodes(start, ret.input(0).?);
    const expr = ret.input(1).?;
    switch (expr.specific) {
        .constant => |con| {
            // const con: *Node.Constant = .fromNode(expr);
            try expectEqualNodes(start, expr.input(0).?);
            try std.testing.expectEqual(
                Type.integerConstant(1),
                expr.type,
            );
            try std.testing.expectEqual(
                Type.integerConstant(1),
                con.con,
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
    for (start.outputs.items) |opt_use| if (opt_use) |use| {
        switch (use.specific) {
            .constant => |con| {
                try std.testing.expectEqual(
                    Type.integerConstant(0),
                    use.type,
                );
                try std.testing.expectEqual(
                    Type.integerConstant(0),
                    con.con,
                );
            },
            else => {},
        }
        // if (use.specific == .constant) {
        //     const con: *Node.Constant = .fromNode(use);
        //     try std.testing.expectEqual(
        //         Type.integerConstant(0),
        //         con.node.type,
        //     );
        // }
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
    try testParse("return --12;", "return 12;", .{});
    // Not Bad 5
    try testParse("return -100;", "return -100;", .{});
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
