pub const NodeFmt = struct {
    gpa: Allocator,
    node: *Node,

    pub fn init(gpa: Allocator, node: *Node) NodeFmt {
        return .{ .gpa = gpa, .node = node };
    }

    pub fn format(
        fmt: NodeFmt,
        writer: *Io.Writer,
    ) Io.Writer.Error!void {
        var seen_nodes: std.ArrayList(Node.Id) = .empty;
        defer seen_nodes.deinit(fmt.gpa);
        try writer.writeAll(
            \\digraph SeaOfnodes {
            \\  graph [rankdir=BT]
            \\
        );
        try fmt.formatNode(fmt.node, &seen_nodes, writer);
        try writer.writeAll(
            \\
            \\}
        );
    }

    pub fn formatNode(fmt: NodeFmt, node: *Node, seen_nodes: *std.ArrayList(Node.Id), writer: *Io.Writer) Io.Writer.Error!void {
        try writer.print("\n  {f} {f};", .{
            node.fmtUniqueName(), NodeStyle.init(node),
        });
        for (0..node.outputCount()) |i| {
            const out = node.output(i) orelse continue;
            try writer.print("\n  {f} -> {f} {f};", .{
                out.fmtUniqueName(), node.fmtUniqueName(),
                if (node.specific == .start and out.specific == .constant)
                    EdgeStyle.constant_to_start
                else if (node.isControl())
                    EdgeStyle.control
                else
                    EdgeStyle.data,
            });
        }
        for (0..node.outputCount()) |i| {
            const out = node.output(i) orelse continue;
            if (std.mem.findScalar(Node.Id, seen_nodes.items, out.id) == null) {
                try fmt.formatNode(out, seen_nodes, writer);
                seen_nodes.append(fmt.gpa, out.id) catch return error.WriteFailed;
            }
        }
    }

    const NodeStyle = struct {
        node: *const Node,

        pub fn init(node: *const Node) NodeStyle {
            return .{ .node = node };
        }

        pub fn format(style: NodeStyle, writer: *Io.Writer) Io.Writer.Error!void {
            try writer.print("[label=\"{t}({d})\" shape=box style=\"{s}\"]", .{
                style.node.specific, style.node.id,
                if (style.node.isControl())
                    "filled"
                else
                    "filled,rounded",
            });
        }
    };
    const EdgeStyle = enum {
        control,
        data,
        constant_to_start,

        pub fn format(style: EdgeStyle, writer: *Io.Writer) Io.Writer.Error!void {
            switch (style) {
                .control => try writer.writeAll("[penwidth=2]"),
                .data => try writer.writeAll("[penwidth=1]"),
                // The "input" of a Start to a Constant has no semantic meaning
                .constant_to_start => try writer.writeAll("[style=dashed]"),
            }
        }
    };
};

const Node = @import("Node.zig");

const std = @import("std");
const Io = std.Io;
const Allocator = std.mem.Allocator;
