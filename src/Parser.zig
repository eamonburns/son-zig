gpa: Allocator,
node_pool: Node.Pool,
lexer: Lexer,
scope_node: *Node,

// TODO: Thread-safe
pub var START: *Node = undefined;

// TODO: Don't have ParseError. Use error nodes
pub const ParseError = error{Parse} || Allocator.Error;

pub fn init(gpa: Allocator, source: [:0]const u8) Allocator.Error!Parser {
    var nodes: Node.Pool = .empty;
    errdefer nodes.deinit(gpa);
    Node.reset();
    START = try .createStart(&nodes, gpa);
    return .{
        .gpa = gpa,
        .node_pool = nodes,
        .lexer = .init(source),
        .scope_node = try .createScope(&nodes, gpa),
    };
}

pub fn deinit(p: *Parser) void {
    START.destroy(&p.node_pool, p.gpa);
    p.node_pool.deinit(p.gpa);
}

pub fn scope(p: *Parser) *Node.Scope {
    const spec_scope = &p.scope_node.specific.scope;
    assert(spec_scope.node == p.scope_node);
    return spec_scope;
}

pub fn src(p: *Parser) []const u8 {
    return p.lexer.input;
}

pub fn parse(p: *Parser) ParseError!*Node {
    return p.parseExt(false);
}

pub fn parseExt(p: *Parser, show: bool) ParseError!*Node {
    const ret: *Node = try p.parseBlock();
    assert(ret.specific == .@"return");
    if (!p.lexer.isEof()) return p.errorSyntax("EOF");
    if (show) _ = p.showGraph();
    return ret;
}

fn parseBlock(p: *Parser) ParseError!*Node {
    try p.scope().push(p.gpa);
    defer p.scope().pop(&p.node_pool, p.gpa) catch {};

    var n: ?*Node = null;
    while (!p.peekChar('}') and !p.lexer.isEof()) {
        if (try p.parseStatement()) |n0| {
            n = n0;
        }
    }
    return n orelse unreachable; // TODO: Don't just crash on null...
}

fn parseStatement(p: *Parser) ParseError!?*Node {
    if (p.matchx("return")) return p.parseReturn();
    if (p.matchx("int")) return p.parseDecl();
    if (p.match("{")) return p.requireNode(try p.parseBlock(), "}");
    if (p.matchx("#showGraph")) {
        _ = p.showGraph();
        try p.require(";");
        return null;
    }
    if (p.match(";")) return null;
    return p.parseExpressionStatement();
}

fn parseReturn(p: *Parser) ParseError!*Node {
    const expr = try p.requireNode(try p.parseExpression(), ";");
    const ret: *Node = try .createReturn(&p.node_pool, p.gpa, START, expr);
    return ret;
}

fn parseExpressionStatement(p: *Parser) ParseError!*Node {
    const name = try p.requireId();
    try p.require("=");
    const expr = try p.requireNode(try p.parseExpression(), ";");
    _ = p.scope().update(&p.node_pool, p.gpa, name, expr) catch |err| switch (err) {
        error.OutOfMemory => |e| return e,
        error.NameNotDefined => {
            reportError("Undefined name '{s}'", .{name});
            return error.Parse;
        },
    };
    return expr;
}

fn parseDecl(p: *Parser) ParseError!*Node {
    const name = try p.requireId();
    try p.require("=");
    const expr = try p.requireNode(try p.parseExpression(), ";");
    _ = p.scope().define(p.gpa, name, expr) catch |err| switch (err) {
        error.OutOfMemory => |e| return e,
        error.NameDefined => {
            reportError("Redefining name '{s}'", .{name});
            return error.Parse;
        },
    };
    return expr;
}

fn parseExpression(p: *Parser) ParseError!*Node {
    return p.parseAddition();
}

fn parseAddition(p: *Parser) ParseError!*Node {
    const lhs = try p.parseMultiplication();
    if (p.match("+")) {
        const add: *Node = try .createAdd(&p.node_pool, p.gpa, lhs, try p.parseAddition());
        return add.peephole(&p.node_pool, p.gpa);
    }
    if (p.match("-")) {
        const sub: *Node = try .createSub(&p.node_pool, p.gpa, lhs, try p.parseAddition());
        return sub.peephole(&p.node_pool, p.gpa);
    }
    return lhs;
}

fn parseMultiplication(p: *Parser) ParseError!*Node {
    const lhs = try p.parseUnary();
    if (p.match("*")) {
        const mul: *Node = try .createMul(&p.node_pool, p.gpa, lhs, try p.parseMultiplication());
        return mul.peephole(&p.node_pool, p.gpa);
    }
    if (p.match("/")) {
        const div: *Node = try .createDiv(&p.node_pool, p.gpa, lhs, try p.parseMultiplication());
        return div.peephole(&p.node_pool, p.gpa);
    }
    return lhs;
}

fn parseUnary(p: *Parser) ParseError!*Node {
    if (p.match("-")) {
        const minus: *Node = try .createMinus(&p.node_pool, p.gpa, try p.parseUnary());
        return minus.peephole(&p.node_pool, p.gpa);
    }
    return p.parsePrimary();
}

fn parsePrimary(p: *Parser) ParseError!*Node {
    p.lexer.skipWhitespace();
    if (p.lexer.isNumber()) return p.parseIntegerLiteral();
    if (p.match("(")) return p.requireNode(try p.parseExpression(), ")");
    const name = p.lexer.matchId() orelse {
        return p.errorSyntax("an identifier or expression");
    };
    if (p.scope().lookup(name)) |n| {
        return n;
    } else {
        reportError("Undefined name '{s}'", .{name});
        return error.Parse;
    }
}

fn parseIntegerLiteral(p: *Parser) ParseError!*Node {
    const value = try p.lexer.parseNumber();
    const con: *Node = try .createConstant(&p.node_pool, p.gpa, value);
    return con.peephole(&p.node_pool, p.gpa);
}

fn showGraph(p: *Parser) ?*Node {
    std.debug.print("{f}\n", .{NodeFmt.init(p.gpa, START)});
    return null;
}

fn match(p: *Parser, syntax: []const u8) bool {
    return p.lexer.match(syntax);
}
fn matchx(p: *Parser, syntax: []const u8) bool {
    return p.lexer.matchx(syntax);
}
fn peekChar(p: *Parser, c: u8) bool {
    return p.lexer.peekChar(c);
}
fn requireId(p: *Parser) ParseError![]const u8 {
    if (p.lexer.matchId()) |id| {
        if (!KEYWORDS.has(id)) return id;
        reportError("Syntax error, expected an identifier: keyword {s}", .{id});
        return error.Parse;
    } else {
        return p.errorSyntax("identifier");
    }
}

fn require(p: *Parser, syntax: []const u8) ParseError!void {
    _ = try p.requireNode(undefined, syntax);
}
fn requireNode(p: *Parser, n: *Node, syntax: []const u8) ParseError!*Node {
    if (p.match(syntax)) return n;
    return p.errorSyntax(syntax);
}

/// Report a syntax error
fn errorSyntax(p: *Parser, msg: []const u8) ParseError {
    reportError("Syntax error, expected {s}: {s}", .{ msg, p.lexer.getAnyNextToken() });
    return error.Parse;
}

fn reportError(comptime format: []const u8, args: anytype) void {
    if (@import("builtin").is_test) return;
    std.log.scoped(.parse).err(format, args);
}

pub const Lexer = struct {
    input: [:0]const u8,
    position: usize,

    pub fn init(source: [:0]const u8) Lexer {
        return .{ .input = source, .position = 0 };
    }

    pub fn isEof(l: *Lexer) bool {
        assert(l.position <= l.input.len);
        return l.position == l.input.len;
    }

    pub fn peek(l: *Lexer) u8 {
        // If at EOF, it will be NULL
        return l.input[l.position];
    }

    pub fn peekChar(l: *Lexer, c: u8) bool {
        l.skipWhitespace();
        return l.peek() == c;
    }

    pub fn nextChar(l: *Lexer) u8 {
        defer l.position += 1;
        return l.peek();
    }

    pub fn isWhitespace(l: *Lexer) bool {
        return std.ascii.isWhitespace(l.peek());
    }

    pub fn skipWhitespace(l: *Lexer) void {
        while (l.isWhitespace()) {
            l.position += 1;
        }
    }

    pub fn match(l: *Lexer, syntax: []const u8) bool {
        l.skipWhitespace();
        if (!std.mem.startsWith(u8, l.input[l.position..], syntax)) return false;
        l.position += syntax.len;
        return true;
    }

    pub fn matchx(l: *Lexer, syntax: []const u8) bool {
        if (!l.match(syntax)) return false;
        if (!l.isIdChar()) return true;
        l.position -= syntax.len;
        return false;
    }

    pub fn matchId(l: *Lexer) ?[]const u8 {
        l.skipWhitespace();
        if (!l.isIdStart()) return null;
        return l.parseId();
    }

    pub fn getAnyNextToken(l: *Lexer) []const u8 {
        if (l.isEof()) return ""; // Shouldn't this just be "EOF"?
        if (l.isIdStart()) return l.parseId();
        if (l.isNumber()) return l.parseNumberString();
        if (l.isPunctuation()) return l.parsePunctuation();
        return l.input[l.position..][0..1];
    }

    pub fn isNumber(l: *Lexer) bool {
        return std.ascii.isDigit(l.peek());
    }

    pub fn parseNumber(l: *Lexer) error{Parse}!Type {
        const num_str = l.parseNumberString();
        if (num_str.len > 1 and num_str[0] == '0') {
            reportError("Syntax error: integer values cannot start with 0", .{});
            return error.Parse;
        }
        const num = std.fmt.parseInt(i64, num_str, 10) catch |err| switch (err) {
            error.InvalidCharacter => unreachable, // Validated by parseNumberString
            error.Overflow => {
                reportError("Integer too large: {s}", .{num_str});
                return error.Parse;
            },
        };
        return .integerConstant(num);
    }

    pub fn parseNumberString(l: *Lexer) []const u8 {
        const start = l.position;
        while (l.isNumber()) l.position += 1;
        return l.input[start..l.position];
    }

    pub fn isIdStart(l: *Lexer) bool {
        const c = l.peek();
        return std.ascii.isAlphabetic(c) or c == '_';
    }
    pub fn isIdChar(l: *Lexer) bool {
        const c = l.peek();
        return std.ascii.isAlphanumeric(c) or c == '_';
    }
    pub fn parseId(l: *Lexer) []const u8 {
        const start = l.position;
        while (l.isIdChar()) l.position += 1;
        return l.input[start..l.position];
    }

    pub fn isPunctuation(l: *Lexer) bool {
        return switch (l.peek()) {
            '=', ';', '[', ']' => true,
            '<', '>', '(', ')' => true,
            '{', '}', '+', '-' => true,
            '/', '*', '!' => true,
            else => false,
        };
    }

    pub fn parsePunctuation(l: *Lexer) []const u8 {
        return l.input[l.position..][0..1];
    }
};

const KEYWORDS: std.StaticStringMap(void) = .initComptime(&.{
    .{"int"},
    .{"return"},
});

const Node = @import("Node.zig");
const Type = @import("type.zig").Type;
const NodeFmt = @import("format.zig").NodeFmt;

const std = @import("std");
const Allocator = std.mem.Allocator;
const assert = std.debug.assert;

const Parser = @This();
