pub const Type = union(Tag) {
    bot: void,
    top: void,
    simple: void, // NOTE: I think I should get rid of this

    int: Integer,

    pub const Tag = enum(u8) {
        bot = 0, // All
        top = 1, // Any
        simple = 2, // End of simple types

        int = 3, // All integers
    };

    pub const Integer = struct {
        con: i64,

        pub const zero: Integer = .{ .con = 0 };

        pub fn isConstant(_: Integer) bool {
            return true;
        }

        pub fn format(
            int: Integer,
            writer: *Io.Writer,
        ) Io.Writer.Error!void {
            try writer.printInt(int.con, 10, .lower, .{});
        }
    };

    pub fn integerConstant(con: i64) Type {
        return .{ .int = .{ .con = con } };
    }

    pub fn isSimple(t: Type) bool {
        return @backingInt(t) < @backingInt(Tag.simple);
    }
    pub fn isConstant(t: Type) bool {
        return switch (t) {
            .top => true,
            .bot => false,
            .simple => unreachable,
            inline else => |tt| tt.isConstant(),
        };
    }

    pub fn format(
        t: Type,
        writer: *Io.Writer,
    ) Io.Writer.Error!void {
        switch (t) {
            .bot, .top => try writer.writeAll(@tagName(t)),
            .simple => unreachable, // NOTE: ...
            inline else => |tt| {
                try writer.print("{f}", .{tt});
            },
        }
    }
};

const std = @import("std");
const Io = std.Io;
