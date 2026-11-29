const std = @import("std");
const Io = std.Io;

const son = @import("son");
const Parser = son.Parser;
const Node = son.Node;
const NodeFmt = son.NodeFmt;
const Type = son.Type;

pub fn main(init: std.process.Init) !void {
    const io = init.io;
    const gpa = init.gpa;
    const arena = init.arena.allocator();

    var stdout_buf: [1024]u8 = undefined;
    var stdout_writer = Io.File.stdout().writer(io, &stdout_buf);
    const output = &stdout_writer.interface;

    var parser: Parser = try .init(arena, "return 1+2*3+-5;");
    Node.disable_peephole = true;
    defer Node.disable_peephole = false;
    const ret = try parser.parse();

    std.debug.print("{f}\n\n", .{&ret.node});
    try output.print("{f}\n", .{NodeFmt.init(gpa, &Parser.START.node)});
    try output.flush();
}

test "Chapter01/SimpleProgram" {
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

test "Chapter01/Zero" {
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

test "Chapter01/Bad1" {
    var arena: std.heap.ArenaAllocator = .init(std.testing.allocator);
    defer arena.deinit();
    var parser: Parser = try .init(arena.allocator(), "ret");
    try std.testing.expectError(error.Parse, parser.parse());
}

test "Chapter01/Bad2" {
    var arena: std.heap.ArenaAllocator = .init(std.testing.allocator);
    defer arena.deinit();
    var parser: Parser = try .init(arena.allocator(), "return 0123;");
    try std.testing.expectError(error.Parse, parser.parse());
}

test "Chapter01/NotBad3" {
    var arena: std.heap.ArenaAllocator = .init(std.testing.allocator);
    defer arena.deinit();
    var parser: Parser = try .init(arena.allocator(), "return --12;");
    try std.testing.expectFmt("return 12;", "{f}", .{try parser.parse()});
}

test "Chapter01/Bad4" {
    var arena: std.heap.ArenaAllocator = .init(std.testing.allocator);
    defer arena.deinit();
    var parser: Parser = try .init(arena.allocator(), "return 100");
    try std.testing.expectError(error.Parse, parser.parse());
}

test "Chapter01/NotBad5" {
    var arena: std.heap.ArenaAllocator = .init(std.testing.allocator);
    defer arena.deinit();
    var parser: Parser = try .init(arena.allocator(), "return -100;");
    try std.testing.expectFmt("return -100;", "{f}", .{try parser.parse()});
}

test "Chapter01/Bad6" {
    var arena: std.heap.ArenaAllocator = .init(std.testing.allocator);
    defer arena.deinit();
    var parser: Parser = try .init(arena.allocator(), "return100");
    try std.testing.expectError(error.Parse, parser.parse());
}

test "Chapter01/Bad7" {
    var arena: std.heap.ArenaAllocator = .init(std.testing.allocator);
    defer arena.deinit();
    var parser: Parser = try .init(arena.allocator(), "return 1;}");
    try std.testing.expectError(error.Parse, parser.parse());
}

// test "Chapter02/AddPeephole" {
//     var arena: std.heap.ArenaAllocator = .init(std.testing.allocator);
//     defer arena.deinit();
//     var parser: Parser = try .init(arena.allocator(), "return 1+2;");
//     const ret = try parser.parse();
// }

fn expectEqualNodes(expected: *const Node, actual: *const Node) !void {
    try std.testing.expectEqual(expected.tag, actual.tag);
    if (expected.id != actual.id) {
        std.testing.failPrint("expected {t}({d}), found {t}({d})", .{
            expected.tag, expected.id,
            actual.tag,   actual.id,
        });
        return error.TestExpectedEqual;
    }
}
