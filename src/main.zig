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
    // const arena = init.arena.allocator();

    var stdout_buf: [1024]u8 = undefined;
    var stdout_writer = Io.File.stdout().writer(io, &stdout_buf);
    const output = &stdout_writer.interface;

    var parser: Parser = try .init(gpa, "return 1+2*3+-5/1+20;");
    defer parser.deinit();
    // Node.disable_peephole = true;
    // defer Node.disable_peephole = false;
    const ret = try parser.parse();
    std.debug.print("freed nodes: {d}\n", .{parser.node_pool.free_list.len()});

    std.debug.print("{f}\n", .{ret});
    try output.print("{f}\n", .{NodeFmt.init(gpa, Parser.START)});
    try output.flush();
}
