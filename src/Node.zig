tag: Tag,
id: Id,
// NOTE: I'm not sure inputs needs to be dynamic (outputs does though)
inputs: std.ArrayList(?*Node),
outputs: std.ArrayList(?*Node),

// TODO: Thread-safe
var UNIQUE_ID: Id = @fromBackingInt(1);

pub const Id = enum(u32) { _ };

pub const Tag = enum {
    start,
    @"return",
    constant,

    pub fn isControl(tag: Tag) bool {
        return switch (tag) {
            .start, .@"return" => true,
            .constant => false,
        };
    }
};

pub fn init(n: *Node, gpa: Allocator, tag: Tag, inputs: []const ?*Node) Allocator.Error!void { // NOTE: Why can the inputs be optional?
    n.tag = tag;
    n.id = UNIQUE_ID;
    UNIQUE_ID = @fromBackingInt(@backingInt(UNIQUE_ID) + 1);

    n.inputs = try .initCapacity(gpa, inputs.len);
    n.outputs = .empty;

    for (inputs) |opt_input| {
        n.inputs.appendAssumeCapacity(opt_input);
        if (opt_input) |in| try in.outputs.append(gpa, n);
    }
}

pub fn reset() void {
    UNIQUE_ID = @fromBackingInt(1);
}

pub fn input(n: *Node, i: usize) ?*Node {
    return n.inputs.items[i];
}
pub fn inputCount(n: *Node) usize {
    return n.inputs.items.len;
}

pub fn output(n: *Node, i: usize) ?*Node {
    return n.outputs.items[i];
}
pub fn outputCount(n: *Node) usize {
    return n.outputs.items.len;
}

pub fn isUnused(n: *Node) bool {
    return n.outputCount() == 0;
}

// ===== Nodes ===== //

pub const Start = struct {
    node: Node,

    // TODO: Arguments
    pub fn create(arena: Allocator) Allocator.Error!*Start {
        var s = try arena.create(Start);
        try s.node.init(arena, .start, &.{});
        return s;
    }

    pub fn fromNode(n: *Node) *Start {
        assert(n.tag == .start);
        return @fieldParentPtr("node", n);
    }
};

pub const Return = struct {
    node: Node,
    // NOTE: Can they be non-optional?
    ctrl: ?*Node,
    expr: ?*Node,

    pub fn create(arena: Allocator, ctrl: *Node, expr: *Node) Allocator.Error!*Return {
        var r = try arena.create(Return);
        r.* = .{
            .node = undefined,
            .ctrl = ctrl,
            .expr = expr,
        };
        try r.node.init(arena, .@"return", &.{ ctrl, expr });
        return r;
    }

    pub fn fromNode(n: *Node) *Return {
        assert(n.tag == .@"return");
        return @fieldParentPtr("node", n);
    }
};

pub const Constant = struct {
    node: Node,
    value: i64,

    pub fn create(arena: Allocator, value: i64) Allocator.Error!*Constant {
        var c = try arena.create(Constant);
        c.* = .{
            .node = undefined,
            .value = value,
        };
        try c.node.init(arena, .constant, &.{&Parser.START.node});
        return c;
    }

    pub fn fromNode(n: *Node) *Constant {
        assert(n.tag == .constant);
        return @fieldParentPtr("node", n);
    }
};

const Parser = @import("Parser.zig");

const std = @import("std");
const Allocator = std.mem.Allocator;
const assert = std.debug.assert;

const Node = @This();
