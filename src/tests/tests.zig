//! Testing utilities

pub fn expectEqualNodes(expected: *const Node, actual: *const Node) !void {
    try std.testing.expectEqual(expected.tag, actual.tag);
    if (expected.id != actual.id) {
        std.testing.failPrint("expected {f}, found {f}", .{
            expected.fmtUniqueName(), actual.fmtUniqueName(),
        });
        return error.TestExpectedEqual;
    }
}

const son = @import("../root.zig");
const Node = son.Node;

const std = @import("std");
