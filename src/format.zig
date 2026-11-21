pub const NodeFmt = struct {
    node: *Node,

    pub fn format(
        fmt: NodeFmt,
        writer: *Io.Writer,
    ) Io.Writer.Error!void {
        try writer.writeAll("digraph SeaOfnodes {");
        try fmt.formatNode(fmt.node, writer);
        try writer.writeAll("\n}");
    }

    pub fn formatNode(fmt: NodeFmt, node: *Node, writer: *Io.Writer) Io.Writer.Error!void {
        try writer.print("\n  {d} [label=\"{t}({d})\" shape=box style=\"{s}\"];", .{
            node.id, node.tag, node.id, if (node.tag.isControl()) "filled" else "filled,rounded",
        });
        for (0..node.outputCount()) |i| {
            const out = node.output(i) orelse continue;
            try writer.print("\n  {d} -> {d}", .{ out.id, node.id });
            if (node.tag == .start and out.tag == .constant) {
                // The "input" of a Start to a Constant has no semantic meaning
                try writer.writeAll(" [style=dashed];");
            } else if (node.tag.isControl()) {
                try writer.writeAll(" [penwidth=2];");
            } else {
                try writer.writeAll(";");
            }
        }
        for (0..node.outputCount()) |i| {
            const out = node.output(i) orelse continue;
            try fmt.formatNode(out, writer);
        }
    }
};

const Node = @import("Node.zig");

const std = @import("std");
const Io = std.Io;
