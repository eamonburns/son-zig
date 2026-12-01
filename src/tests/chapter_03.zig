test {
    // Var Decl
    try testParse(
        \\int a = 1;
        \\return a;
    , "return 1;", .{});

    // Var Add
    try testParse(
        \\int a=1;
        \\int b=2;
        \\int c=0;
        \\{
        \\  int b=3;
        \\  c=a+b;
        \\}
        \\return c;
    , "return 4;", .{});

    // Var Scope
    try testParse(
        \\int a=1;
        \\int b=2;
        \\int c=0;
        \\{
        \\  int b=3;
        \\  c=a+b;
        \\}
        \\return c;
    , "return 4;", .{});

    // Var Scope No Peephole
    try testParse(
        \\int a=1;
        \\int b=2;
        \\int c=0;
        \\{
        \\  int b=3;
        \\  c=a+b;
        \\  #showGraph;
        \\}
        \\return c;
        \\#showGraph;
    , "return (1 + 3);", .{ .peephole = false });

    // Var Dist
    try testParse(
        \\int x0=1;
        \\int y0=2;
        \\int x1=3;
        \\int y1=4;
        \\return (x0-x1)*(x0-x1) + (y0-y1)*(y0-y1);
        \\#showGraph;
    , "return 8;", .{});

    // =====================================
    // try testParse(
    //     \\XXX
    // , "return XXX;", .{});
}

test "Bad" {
    try testSyntaxError("int a = a; return a;");
    try testSyntaxError("int a=1; int b=2; int c=0; { int b=3; c=a+b;");
}

const tests = @import("tests.zig");
const testParse = tests.testParse;
const testSyntaxError = tests.testSyntaxError;
