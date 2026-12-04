id: Id,
// NOTE: I'm not sure inputs needs to be dynamic (outputs does though)
inputs: std.ArrayList(?*Node),
outputs: std.ArrayList(?*Node),
type: ?Type = null,
specific: Specific,

_addr: if (address_check) usize else void = if (address_check) 0 else {},

const address_check = false;

pub const Pool = std.heap.MemoryPool(Node);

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

    scope,

    pub fn isControl(t: Tag) bool {
        return switch (t) {
            .start, .@"return" => true,
            .constant, .add, .div, .minus, .mul, .sub, .scope => false,
        };
    }
};

// NOTE: Why can the inputs be optional?
fn create(node_pool: *Pool, gpa: Allocator, specific: Specific, inputs: []const ?*Node) Allocator.Error!*Node {
    std.debug.print("Node.create({t})\n", .{specific});
    const n = try node_pool.create(gpa);
    n.* = .{
        .id = .getNext(),
        .inputs = try .initCapacity(gpa, inputs.len),
        .outputs = .empty,
        .type = null,
        .specific = specific,
    };
    std.debug.print("  id: {d}\n", .{n.id});
    if (address_check) n._addr = @intFromPtr(n);

    for (inputs) |opt_input| {
        n.inputs.appendAssumeCapacity(opt_input);
        if (opt_input) |in| {
            _ = try in.addUse(gpa, n);
        }
    }
    return n;
}

// Destroys this node, and all nodes used by it
pub fn destroy(n: *Node, node_pool: *Pool, gpa: Allocator) void {
    for (n.inputs.items) |opt_node| if (opt_node) |node| {
        if (node.delUse(n)) {
            node.kill(node_pool, gpa);
        }
    };
    n.inputs.deinit(gpa);

    // for (n.outputs.items) |opt_node| if (opt_node) |node| {
    //     node.destroy(node_pool, gpa);
    // };
    n.outputs.deinit(gpa);
    node_pool.destroy(n);
}

pub fn tag(n: Node) Tag {
    return n.specific;
}

pub var disable_peephole = false;

pub fn peephole(n: *Node, node_pool: *Pool, gpa: Allocator) Allocator.Error!*Node {
    n.checkAddress();
    const @"type" = n.compute();
    n.type = @"type";
    if (disable_peephole) return n;

    if (n.specific != .constant and @"type".isConstant()) {
        // Delete this node, and just make a constant
        n.kill(node_pool, gpa);
        const new_constant: *Node = try .createConstant(node_pool, gpa, @"type");
        return new_constant.peephole(node_pool, gpa);
    }

    if (n.idealize()) |new_n| return new_n;

    return n;
}

pub fn reset() void {
    Id.reset();
    disable_peephole = false;
}

const IdSet = std.AutoHashMapUnmanaged(Id, void);
pub fn find(n: *Node, gpa: Allocator, nid: Id) Allocator.Error!?*Node {
    var visited: IdSet = .empty;
    defer visited.deinit(gpa);
    return n.findInner(&visited, gpa, nid);
}

fn findInner(n: *Node, visited: *IdSet, gpa: Allocator, nid: Id) Allocator.Error!?*Node {
    if (n.id == nid) return n;
    if (visited.get(n.id)) |_| return null;
    try visited.put(gpa, n.id, {});

    for (n.inputs.items) |opt_def| if (opt_def) |def| {
        if (try def.findInner(visited, gpa, nid)) |rez| return rez;
    };
    for (n.outputs.items) |opt_use| if (opt_use) |use| {
        if (try use.findInner(visited, gpa, nid)) |rez| return rez;
    };
    return null;
}

pub fn compute(n: *Node) Type {
    n.checkAddress();
    switch (n.specific) {
        .start, .@"return" => return .bot,
        .add => {
            const int0 = switch (n.input(0).?.type.?) {
                .int => |i| i,
                else => return .bot,
            };
            const int1 = switch (n.input(1).?.type.?) {
                .int => |i| i,
                else => return .bot,
            };

            if (int0.isConstant() and int1.isConstant()) {
                return .integerConstant(int0.con + int1.con);
            } else {
                return .bot;
            }
        },
        .div => {
            const int0 = switch (n.input(0).?.type.?) {
                .int => |i| i,
                else => return .bot,
            };
            const int1 = switch (n.input(1).?.type.?) {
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
        },
        .minus => {
            const int0 = switch (n.input(0).?.type.?) {
                .int => |i| i,
                else => return .bot,
            };

            if (int0.isConstant()) {
                return .integerConstant(-int0.con);
            } else {
                return .{ .int = int0 };
            }
        },
        .mul => {
            const int0 = switch (n.input(0).?.type.?) {
                .int => |i| i,
                else => return .bot,
            };
            const int1 = switch (n.input(1).?.type.?) {
                .int => |i| i,
                else => return .bot,
            };

            if (int0.isConstant() and int1.isConstant()) {
                return .integerConstant(int0.con * int1.con);
            } else {
                return .bot;
            }
        },
        .sub => {
            const int0 = switch (n.input(0).?.type.?) {
                .int => |i| i,
                else => return .bot,
            };
            const int1 = switch (n.input(1).?.type.?) {
                .int => |i| i,
                else => return .bot,
            };

            if (int0.isConstant() and int1.isConstant()) {
                return .integerConstant(int0.con - int1.con);
            } else {
                return .bot;
            }
        },
        inline else => |*spec, t| {
            comptime if (@TypeOf(spec.*) == void) @compileError("unhandled void case: Specific." ++ @tagName(t));
            return spec.compute();
        },
    }
}

pub fn idealize(n: *Node) ?*Node {
    n.checkAddress();
    switch (n.specific) {
        .start => return null,
        .@"return" => return null,
        .constant => return null,
        // TODO(tutorial): add of 0, and many other peepholes added in Chaper04
        .add => return null,
        .div => return null,
        .minus => return null,
        .mul => return null,
        .sub => return null,
        .scope => return null,
    }
}

pub fn input(n: *const Node, i: usize) ?*Node {
    n.checkAddress();
    return n.inputs.items[i];
}
pub fn inputCount(n: *const Node) usize {
    n.checkAddress();
    return n.inputs.items.len;
}

pub fn output(n: *const Node, i: usize) ?*Node {
    n.checkAddress();
    return n.outputs.items[i];
}
pub fn outputCount(n: *const Node) usize {
    n.checkAddress();
    return n.outputs.items.len;
}

pub fn isUnused(n: *const Node) bool {
    n.checkAddress();
    return n.outputCount() == 0;
}

pub fn popN(n: *Node, node_pool: *Pool, gpa: Allocator, count: usize) void {
    for (0..count) |_| {
        const old_def = n.inputs.pop().?; // NOTE: Assert non-empty
        if (old_def) |od| {
            if (od.delUse(n)) od.kill(node_pool, gpa);
        }
    }
}

pub fn setDef(n: *Node, node_pool: *Pool, gpa: Allocator, idx: usize, new_def: ?*Node) Allocator.Error!?*Node {
    n.checkAddress();
    const old_def = n.input(idx);
    if (old_def == new_def) return n;

    if (new_def) |nd| {
        _ = try nd.addUse(gpa, n);
    }
    if (old_def) |od| if (od.delUse(n)) {
        od.kill(node_pool, gpa);
    };
    n.inputs.items[idx] = new_def;
    return new_def;
}

pub fn addDef(n: *Node, gpa: Allocator, new_def: ?*Node) Allocator.Error!?*Node {
    n.checkAddress();
    try n.inputs.append(gpa, new_def);
    if (new_def) |nd| {
        _ = try nd.addUse(gpa, n);
    }
    return new_def;
}

pub fn addUse(n: *Node, gpa: Allocator, node: ?*Node) Allocator.Error!*Node {
    n.checkAddress();
    try n.outputs.append(gpa, node);
    return n;
}

pub fn delUse(n: *Node, use: ?*Node) bool {
    n.checkAddress();
    if (std.mem.findScalar(?*Node, n.outputs.items, use)) |idx| {
        _ = n.outputs.swapRemove(idx);
    }
    return n.outputs.items.len == 0;
}

pub fn kill(n: *Node, node_pool: *Pool, gpa: Allocator) void {
    n.checkAddress();
    assert(n.isUnused());
    n.popN(node_pool, gpa, n.inputCount());
    n.type = null;
    assert(n.isDead());

    n.destroy(node_pool, gpa);
}

pub fn isDead(n: *const Node) bool {
    n.checkAddress();
    return n.isUnused() and n.inputCount() == 0 and n.type == null;
}

pub fn isControl(n: *const Node) bool {
    return Tag.isControl(n.specific);
}

// ===== Formatting ===== //

pub fn format(
    n: *const Node,
    writer: *Io.Writer,
) Io.Writer.Error!void {
    n.checkAddress();
    try n.print0(writer);
}

fn print0(
    n: *const Node,
    writer: *Io.Writer,
) Io.Writer.Error!void {
    n.checkAddress();
    if (n.isDead()) {
        try writer.print("{f}:DEAD", .{n.fmtUniqueName()});
    }

    switch (n.specific) {
        .@"return" => try writer.print("return {f};", .{n.input(1).?}),
        .add => try writer.print("({f} + {f})", .{
            n.input(0).?, n.input(1).?,
        }),
        .div => try writer.print("({f} / {f})", .{
            n.input(0).?, n.input(1).?,
        }),
        .minus => try writer.print("(-{f})", .{
            n.input(0).?,
        }),
        .mul => try writer.print("({f} * {f})", .{
            n.input(0).?, n.input(1).?,
        }),
        .sub => try writer.print("({f} - {f})", .{
            n.input(0).?, n.input(1).?,
        }),
        inline else => |spec, t| {
            if (@TypeOf(spec) == void) {
                try writer.print("<TODO print1(Specific.{t})>", .{t});
                return;
            }
            return spec.print1(n, writer);
        },
        .scope => unreachable,
    }
}

pub fn fmtUniqueName(n: *const Node) std.fmt.Alt(*const Node, fmtUniqueNameImpl) {
    n.checkAddress();
    return .{ .data = n };
}

fn fmtUniqueNameImpl(n: *const Node, writer: *Io.Writer) Io.Writer.Error!void {
    n.checkAddress();
    try writer.print("{t}{d}", .{
        n.specific, n.id,
    });
}

// ===== Nodes ===== //

pub const Specific = union(Tag) {
    start: void,
    @"return": void,
    constant: Constant,
    add: void,
    div: void,
    minus: void,
    mul: void,
    sub: void,
    scope: Scope,
};

pub fn createStart(node_pool: *Pool, gpa: Allocator) Allocator.Error!*Node {
    return create(node_pool, gpa, .start, &.{});
}

pub fn createReturn(node_pool: *Pool, gpa: Allocator, ctrl: *Node, expr: *Node) Allocator.Error!*Node {
    return create(node_pool, gpa, .@"return", &.{ ctrl, expr });
}

pub fn createConstant(node_pool: *Pool, gpa: Allocator, @"type": Type) Allocator.Error!*Node {
    return create(node_pool, gpa, .{ .constant = .{ .con = @"type" } }, &.{Parser.START});
}

pub const Constant = struct {
    con: Type,

    pub fn compute(c: *Constant) Type {
        return c.con;
    }

    pub fn print1(c: *const Constant, n: *const Node, writer: *Io.Writer) Io.Writer.Error!void {
        _ = n;
        try writer.print("{f}", .{c.con});
    }
};

pub fn createAdd(node_pool: *Pool, gpa: Allocator, lhs: *Node, rhs: *Node) Allocator.Error!*Node {
    return create(node_pool, gpa, .add, &.{ lhs, rhs });
}

pub fn createDiv(node_pool: *Pool, gpa: Allocator, lhs: *Node, rhs: *Node) Allocator.Error!*Node {
    return create(node_pool, gpa, .div, &.{ lhs, rhs });
}

pub fn createMinus(node_pool: *Pool, gpa: Allocator, in: *Node) Allocator.Error!*Node {
    return create(node_pool, gpa, .minus, &.{in});
}

pub fn createMul(node_pool: *Pool, gpa: Allocator, lhs: *Node, rhs: *Node) Allocator.Error!*Node {
    return create(node_pool, gpa, .mul, &.{ lhs, rhs });
}

pub fn createSub(node_pool: *Pool, gpa: Allocator, lhs: *Node, rhs: *Node) Allocator.Error!*Node {
    return create(node_pool, gpa, .sub, &.{ lhs, rhs });
}

pub fn createScope(node_pool: *Pool, gpa: Allocator) Allocator.Error!*Node {
    const n = try create(node_pool, gpa, .{ .scope = .{
        .node = undefined,
        .frames = .empty,
    } }, &.{});
    n.type = .bot;
    n.specific.scope.node = n;
    return n;
}

pub const Scope = struct {
    node: *Node,
    // _scopes
    frames: std.ArrayList(Frame),

    pub const Frame = std.StringHashMapUnmanaged(usize);

    pub fn reverseNames(scope: *Scope, gpa: Allocator) Allocator.Error![]const []const u8 {
        const names = try gpa.alloc([]const u8, scope.node.inputCount());
        errdefer gpa.free(names);

        for (scope.frames.items) |frame| {
            var symbol_it = frame.iterator();
            while (symbol_it.next()) |entry| {
                names[entry.value_ptr.*] = entry.key_ptr.*;
            }
        }

        return names;
    }

    pub fn compute(_: *Scope) Type {
        return .bot;
    }

    pub fn push(scope: *Scope, gpa: Allocator) Allocator.Error!void {
        try scope.frames.append(gpa, .empty);
    }

    pub fn pop(scope: *Scope, node_pool: *Pool, gpa: Allocator) Allocator.Error!void {
        const last_frame = scope.frames.pop() orelse unreachable;
        scope.node.popN(node_pool, gpa, last_frame.size);
    }

    pub const DefineError = error{NameDefined} || Allocator.Error;

    pub fn define(scope: *Scope, gpa: Allocator, name: []const u8, n: *Node) DefineError!?*Node {
        const current_frame = scope.frames.lastPtr() orelse unreachable;
        const gop = try current_frame.getOrPut(gpa, name);
        if (gop.found_existing) return error.NameDefined;
        gop.value_ptr.* = scope.node.inputCount();
        return scope.node.addDef(gpa, n);
    }

    pub fn lookup(scope: *Scope, name: []const u8) ?*Node {
        return scope.updateCommon(null, .failing, name, null, scope.frames.items.len - 1) catch |err| switch (err) {
            // Should never happen, since it should not allocate when passed a null node
            error.OutOfMemory => unreachable,
            error.NameNotDefined => null,
        };
    }

    pub const UpdateError = error{NameNotDefined} || Allocator.Error;

    pub fn update(scope: *Scope, node_pool: *Pool, gpa: Allocator, name: []const u8, n: *Node) UpdateError!*Node {
        return scope.updateCommon(node_pool, gpa, name, n, scope.frames.items.len - 1);
    }

    fn updateCommon(scope: *Scope, opt_node_pool: ?*Pool, gpa: Allocator, name: []const u8, opt_n: ?*Node, nestingLevel: usize) UpdateError!*Node {
        const current_frame = scope.frames.items[nestingLevel];
        const idx = current_frame.get(name) orelse {
            if (nestingLevel == 0) return error.NameNotDefined;
            return scope.updateCommon(opt_node_pool, gpa, name, opt_n, nestingLevel - 1);
        };
        if (opt_n) |n| {
            const node_pool = opt_node_pool orelse unreachable;
            // Update existing
            const new = try scope.node.setDef(node_pool, gpa, idx, n);
            return new orelse unreachable;
        } else {
            assert(opt_node_pool == null);
            // Lookup
            const old = scope.node.input(idx) orelse unreachable;
            return old;
        }
    }

    pub fn ctrl(scope: *Scope) ?*Node {
        return scope.node.input(0);
    }
    pub fn setCtrl(scope: *Scope, gpa: Allocator, n: ?*Node) Allocator.Error!?*Node {
        return scope.node.setDef(gpa, 0, n);
    }
};

// TODO: I don't think this is needed anymore
fn checkAddress(n: *const Node) void {
    if (!address_check) return;
    assert(@intFromPtr(n) == n._addr);
}

const Parser = @import("Parser.zig");
const Type = @import("type.zig").Type;

const std = @import("std");
const Io = std.Io;
const Allocator = std.mem.Allocator;
const assert = std.debug.assert;

const Node = @This();
