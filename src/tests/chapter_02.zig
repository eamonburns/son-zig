test "Peephole" {
    // Add Peephole
    try testParse("return 1+2;", "return 3;", .{});
    // Sub Peephole
    try testParse("return 1-2;", "return -1;", .{});
    // Mul Peephole
    try testParse("return 2*3;", "return 6;", .{});
    // Div Peephole
    try testParse("return 6/3;", "return 2;", .{});
    // Minus Peephole
    try testParse("return 6/-3;", "return -2;", .{});
    // Example
    try testParse("return 1+2*3+-5;", "return 2;", .{});
}

const tests = @import("tests.zig");
const testParse = tests.testParse;
