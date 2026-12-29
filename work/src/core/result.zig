// src/core/result.zig - Java-like Result<T,E> / Zig-style error union helpers

const std = @import("std");

/// Result wraps Zig's natural `T!E` union into a more Java-flavored form
/// that supports `match`, `isOk`, `isErr`, `unwrap`, `unwrapOr`, `map`.
pub fn Result(comptime T: type, comptime E: type) type {
    return union(enum) {
        ok: T,
        err: E,

        const Self = @This();

        pub fn isOk(self: Self) bool {
            return self == .ok;
        }

        pub fn isErr(self: Self) bool {
            return self == .err;
        }

        pub fn unwrap(self: Self) !T {
            return switch (self) {
                .ok => |v| v,
                .err => error.ResultIsErr,
            };
        }

        pub fn unwrapOr(self: Self, default: T) T {
            return switch (self) {
                .ok => |v| v,
                .err => default,
            };
        }

        pub fn map(self: Self, comptime U: type, f: *const fn (T) U) Result(U, E) {
            return switch (self) {
                .ok => |v| .{ .ok = f(v) },
                .err => |e| .{ .err = e },
            };
        }

        pub fn mapErr(self: Self, comptime F: type, f: *const fn (E) F) Result(T, F) {
            return switch (self) {
                .ok => |v| .{ .ok = v },
                .err => |e| .{ .err = f(e) },
            };
        }

        /// Zig-style error union -> Result
        pub fn fromZigError(value: anyerror!T) Self {
            return if (value) |v|
                .{ .ok = v }
            else |e|
                .{ .err = @errorCast(e) };
        }

        /// Result -> Zig-style error union
        pub fn toZigError(self: Self) error{ResultIsErr}!T {
            return switch (self) {
                .ok => |v| v,
                .err => error.ResultIsErr,
            };
        }
    };
}

test "result basics" {
    const R = Result(u32, []const u8);
    const ok: R = .{ .ok = 42 };
    const err: R = .{ .err = "boom" };

    try std.testing.expect(ok.isOk());
    try std.testing.expect(err.isErr());
    try std.testing.expectEqual(@as(u32, 42), ok.unwrapOr(0));
    try std.testing.expectEqual(@as(u32, 0), err.unwrapOr(0));
}

test "result map" {
    const R = Result(u32, []const u8);
    const ok: R = .{ .ok = 10 };
    const dbl = ok.map(u32, struct {
        fn f(v: u32) u32 {
            return v * 2;
        }
    }.f);
    try std.testing.expectEqual(@as(u32, 20), dbl.unwrapOr(0));
}
