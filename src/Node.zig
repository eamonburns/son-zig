tag: Tag,
id: Id,
// NOTE: I'm not sure inputs needs to be dynamic (outputs does though)
inputs: std.ArrayList(?*Node),
outputs: std.ArrayList(?*Node),
type: ?Type = null,

pub const Id = enum(u32) {
    _,

    // TODO: Thread-safe
    var next: Id = @fromBackingInt(1);

    /// Get the next available ID.
    pub fn getNext() Id {
        const id = next;
        next = @fromBackingInt(@backingInt(next) + 1);
        return id;
    }

    pub fn reset() void {
        next = @fromBackingInt(1);
    }
};

pub const Tag = enum {
    start,
    @"return",
    constant,
    add,
    div,
    minus,
    mul,
    sub,

    pub fn isControl(tag: Tag) bool {
        return switch (tag) {
            .start, .@"return" => true,
            .constant, .add, .div, .minus, .mul, .sub => false,
        };
    }

    pub fn Type(comptime tag: Tag) type {
        return switch (tag) {
            .start => Start,
            .@"return" => Return,
            .constant => Constant,
            .add => Add,
            .div => Div,
            .minus => Minus,
            .mul => Mul,
            .sub => Sub,
        };
    }
};

pub fn init(n: *Node, gpa: Allocator, tag: Tag, inputs: []const ?*Node) Allocator.Error!void { // NOTE: Why can the inputs be optional?
    n.* = .{
        .tag = tag,
        .id = .getNext(),
        .inputs = try .initCapacity(gpa, inputs.len),
        .outputs = .empty,
        .type = null,
    };

    for (inputs) |opt_input| {
        n.inputs.appendAssumeCapacity(opt_input);
        if (opt_input) |in| {
            _ = try in.addUse(gpa, n);
        }
    }
}

pub var disable_peephole = true;

pub fn peephole(n: *Node, gpa: Allocator) Allocator.Error!*Node {
    _ = gpa;
    n.type = n.compute();
    if (disable_peephole) return n;
    @panic("TODO: peephole optimization");
}

pub fn reset() void {
    Id.reset();
}

pub fn compute(n: *Node) Type {
    switch (n.tag) {
        inline else => |t| {
            const n_special: *t.Type() = .fromNode(n);
            return n_special.compute();
        },
    }
}

pub fn idealize(n: *Node) Type {
    switch (n.tag) {
        inline else => |t| {
            const n_special: *t.Type() = .fromNode(n);
            return n_special.idealize();
        },
    }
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

pub fn setDef(n: *Node, gpa: Allocator, idx: usize, new_def: ?*Node) *Node {
    const old_def = n.input(idx);
    if (old_def == new_def) return n;

    if (new_def) |nd| {
        _ = try nd.addUse(n);
    }
    if (old_def) |od| if (od.delUse(n)) {
        od.kill(gpa);
    };
    n.inputs.items[idx] = new_def;
    return new_def;
}

pub fn addUse(n: *Node, gpa: Allocator, node: ?*Node) Allocator.Error!*Node {
    try n.outputs.append(gpa, node);
    return n;
}

pub fn delUse(n: *Node, use: ?*Node) bool {
    if (std.mem.findScalar(?*Node, n.outputs.items, use)) |idx| {
        _ = n.outputs.swapRemove(idx);
    }
    return n.outputs.items.len == 0;
}

pub fn kill(n: *Node, gpa: Allocator) void {
    assert(n.isUnused());
    for (0..n.inputCount()) |i| {
        _ = n.setDef(gpa, i, null);
    }
    n.inputs.clearAndFree(gpa);
    n.type = null;
    assert(n.isDead());
}

pub fn isDead(n: *Node) bool {
    return n.isUnused() and n.inputCount() == 0 and n.type == null;
}

// ===== Formatting ===== //

// TODO: formatting

pub fn format(
    n: *Node,
    writer: *Io.Writer,
) Io.Writer.Error!void {
    try n.print0(writer);
}

fn print0(
    n: *Node,
    writer: *Io.Writer,
) Io.Writer.Error!void {
    if (n.isDead()) {
        try writer.print("{f}:DEAD", .{});
    }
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

    pub fn compute(_: *Start) Type {
        return .bot;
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

    pub fn compute(_: *Return) Type {
        return .bot;
    }
};

pub const Constant = struct {
    node: Node,
    con: Type,

    pub fn create(arena: Allocator, @"type": Type) Allocator.Error!*Constant {
        var c = try arena.create(Constant);
        c.* = .{
            .node = undefined,
            .con = @"type",
        };
        try c.node.init(arena, .constant, &.{&Parser.START.node});
        return c;
    }

    pub fn fromNode(n: *Node) *Constant {
        assert(n.tag == .constant);
        return @fieldParentPtr("node", n);
    }

    pub fn compute(c: *Constant) Type {
        return c.con;
    }
};

pub const Add = struct {
    node: Node,

    pub fn create(arena: Allocator, lhs: *Node, rhs: *Node) Allocator.Error!*Add {
        var a = try arena.create(Add);
        a.* = .{
            .node = undefined,
        };
        try a.node.init(arena, .add, &.{ lhs, rhs });
        return a;
    }

    pub fn fromNode(n: *Node) *Add {
        assert(n.tag == .add);
        return @fieldParentPtr("node", n);
    }

    pub fn compute(a: *Add) Type {
        const int0 = switch (a.node.input(0).?.type.?) {
            .int => |i| i,
            else => return .bot,
        };
        const int1 = switch (a.node.input(1).?.type.?) {
            .int => |i| i,
            else => return .bot,
        };

        if (int0.isConstant() and int1.isConstant()) {
            return .integerConstant(int0.con + int1.con);
        } else {
            return .bot;
        }
    }
};

pub const Div = struct {
    node: Node,

    pub fn create(arena: Allocator, lhs: *Node, rhs: *Node) Allocator.Error!*Div {
        var d = try arena.create(Div);
        d.* = .{
            .node = undefined,
        };
        try d.node.init(arena, .div, &.{ lhs, rhs });
        return d;
    }

    pub fn fromNode(n: *Node) *Div {
        assert(n.tag == .div);
        return @fieldParentPtr("node", n);
    }

    pub fn compute(a: *Div) Type {
        const int0 = switch (a.node.input(0).?.type.?) {
            .int => |i| i,
            else => return .bot,
        };
        const int1 = switch (a.node.input(1).?.type.?) {
            .int => |i| i,
            else => return .bot,
        };

        if (int0.isConstant() and int1.isConstant()) {
            if (int1.con == 0) {
                // NOTE: I guess division by zero is defined as zero
                return .{ .int = .zero };
            } else {
                return .integerConstant(@divTrunc(int0.con, int1.con));
            }
        } else {
            return .bot;
        }
    }
};

pub const Minus = struct {
    node: Node,

    pub fn create(arena: Allocator, in: *Node) Allocator.Error!*Minus {
        var m = try arena.create(Minus);
        m.* = .{
            .node = undefined,
        };
        try m.node.init(arena, .minus, &.{in});
        return m;
    }

    pub fn fromNode(n: *Node) *Minus {
        assert(n.tag == .minus);
        return @fieldParentPtr("node", n);
    }

    pub fn compute(a: *Minus) Type {
        const int0 = switch (a.node.input(0).?.type.?) {
            .int => |i| i,
            else => return .bot,
        };

        if (int0.isConstant()) {
            return .integerConstant(-int0.con);
        } else {
            return .{ .int = int0 };
        }
    }
};

pub const Mul = struct {
    node: Node,

    pub fn create(arena: Allocator, lhs: *Node, rhs: *Node) Allocator.Error!*Mul {
        var m = try arena.create(Mul);
        m.* = .{
            .node = undefined,
        };
        try m.node.init(arena, .mul, &.{ lhs, rhs });
        return m;
    }

    pub fn fromNode(n: *Node) *Mul {
        assert(n.tag == .mul);
        return @fieldParentPtr("node", n);
    }

    pub fn compute(a: *Mul) Type {
        const int0 = switch (a.node.input(0).?.type.?) {
            .int => |i| i,
            else => return .bot,
        };
        const int1 = switch (a.node.input(1).?.type.?) {
            .int => |i| i,
            else => return .bot,
        };

        if (int0.isConstant() and int1.isConstant()) {
            return .integerConstant(int0.con * int1.con);
        } else {
            return .bot;
        }
    }
};

pub const Sub = struct {
    node: Node,

    pub fn create(arena: Allocator, lhs: *Node, rhs: *Node) Allocator.Error!*Sub {
        var s = try arena.create(Sub);
        s.* = .{
            .node = undefined,
        };
        try s.node.init(arena, .sub, &.{ lhs, rhs });
        return s;
    }

    pub fn fromNode(n: *Node) *Sub {
        assert(n.tag == .sub);
        return @fieldParentPtr("node", n);
    }

    pub fn compute(a: *Sub) Type {
        const int0 = switch (a.node.input(0).?.type.?) {
            .int => |i| i,
            else => return .bot,
        };
        const int1 = switch (a.node.input(1).?.type.?) {
            .int => |i| i,
            else => return .bot,
        };

        if (int0.isConstant() and int1.isConstant()) {
            return .integerConstant(int0.con - int1.con);
        } else {
            return .bot;
        }
    }
};

const Parser = @import("Parser.zig");
const Type = @import("type.zig").Type;

const std = @import("std");
const Io = std.Io;
const Allocator = std.mem.Allocator;
const assert = std.debug.assert;

const Node = @This();
