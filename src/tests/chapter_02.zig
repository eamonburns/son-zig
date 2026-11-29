test "Peephole" {
    // Add Peephole
    try testParse("return 1+2;", "return 3;", .{ .peephole = true });
    // Sub Peephole
    try testParse("return 1-2;", "return -1;", .{ .peephole = true });
    // Mul Peephole
    try testParse("return 2*3;", "return 6;", .{ .peephole = true });
    // Div Peephole
    try testParse("return 6/3;", "return 2;", .{ .peephole = true });
    // Minus Peephole
    try testParse("return 6/-3;", "return -2;", .{ .peephole = true });
    // Example
    try testParse("return 1+2*3+-5;", "return 2;", .{ .peephole = true });
}

const testParse = @import("tests.zig").testParse;
