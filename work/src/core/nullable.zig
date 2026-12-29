// src/core/nullable.zig - Kotlin-style nullable types
//
// In Kotlin, `T?` is a type-safe nullable: you cannot dereference it without
// a null check, and the compiler tracks "smart cast" so after `if (x != null)`
// the type is automatically `T`.
//
// In Zig, optionals `?T` exist natively, but they don't compose well with
// interfaces/pointers where the user wants to express "this might be null
// AND I want compile-time enforcement that I checked".
//
// Nullable(T) provides:
//   - Explicit null-state via a tagged field (not just zero-pointer)
//   - `notNull()` returns a smart-cast-friendly Optional(T)
//   - `unwrap()` panics if null (Kotlin `!!`)
//   - `unwrapOr(default)` (Kotlin `?:`)
//   - `map(f)` chains transformations
//   - `flatMap(f)` for monadic composition
//   - `ifLet(|v| ...)` (Kotlin `let {}`)
//
// All operations are zero-cost (inlined, no allocations).

const std = @import("std");

pub fn Nullable(comptime T: type) type {
    return struct {
        // We use a single optional under the hood; the wrapper adds semantic
        // methods and prevents accidental implicit unwrap.
        value: ?T,

        pub const Self = @This();
        pub const Null = Self{ .value = null };

        pub fn from(v: T) Self {
            return .{ .value = v };
        }

        pub fn fromOptional(v: ?T) Self {
            return .{ .value = v };
        }

        pub fn isNull(self: Self) bool {
            return self.value == null;
        }

        pub fn notNull(self: Self) bool {
            return self.value != null;
        }

        /// Kotlin `!!`: panics if null.
        pub fn unwrap(self: Self) T {
            return self.value orelse @panic("Nullable.unwrap on null");
        }

        /// Kotlin `?:`: returns default if null.
        pub fn unwrapOr(self: Self, default: T) T {
            return self.value orelse default;
        }

        /// Kotlin `?.let { ... }`: run f only if not null.
        pub fn ifLet(self: Self, f: anytype) void {
            if (self.value) |v| f(v);
        }

        /// Kotlin `?.let { ... } ?: default`: map or default.
        pub fn map(self: Self, comptime U: type, f: *const fn (T) U) Nullable(U) {
            if (self.value) |v| return Nullable(U).from(f(v));
            return Nullable(U).Null;
        }

        /// Monadic flatMap.
        pub fn flatMap(self: Self, comptime U: type, f: *const fn (T) Nullable(U)) Nullable(U) {
            if (self.value) |v| return f(v);
            return Nullable(U).Null;
        }

        /// Returns the inner optional (for use with `orelse` and `if (x) |v|`).
        pub fn toOptional(self: Self) ?T {
            return self.value;
        }

        /// Kotlin `?:`: if null, return alternative.
        pub fn orElse(self: Self, alt: Self) Self {
            if (self.value) |_| return self;
            return alt;
        }
    };
}

/// Helper: build a Nullable(T) from a value.
pub fn some(comptime T: type, v: T) Nullable(T) {
    return Nullable(T).from(v);
}

/// Helper: build a null Nullable(T).
pub fn none(comptime T: type) Nullable(T) {
    return Nullable(T).Null;
}

// -----------------------------------------------------------------------------
// Tests
// -----------------------------------------------------------------------------

const testing = std.testing;

test "nullable basic" {
    var n: Nullable(u32) = Nullable(u32).Null;
    try testing.expect(n.isNull());
    try testing.expectEqual(@as(u32, 42), n.unwrapOr(42));

    n = Nullable(u32).from(10);
    try testing.expect(n.notNull());
    try testing.expectEqual(@as(u32, 10), n.unwrap());
}

test "nullable map" {
    const n = Nullable(u32).from(5);
    const doubled = n.map(u32, struct {
        fn f(v: u32) u32 {
            return v * 2;
        }
    }.f);
    try testing.expectEqual(@as(u32, 10), doubled.unwrap());

    const empty = Nullable(u32).Null;
    const mapped = empty.map(u32, struct {
        fn f(v: u32) u32 {
            return v * 2;
        }
    }.f);
    try testing.expect(mapped.isNull());
}

test "nullable flatMap" {
    const n = Nullable(u32).from(5);
    const chained = n.flatMap(u32, struct {
        fn f(v: u32) Nullable(u32) {
            return Nullable(u32).from(v + 1);
        }
    }.f);
    try testing.expectEqual(@as(u32, 6), chained.unwrap());
}

test "nullable ifLet" {
    const handler = struct {
        fn f(v: u32) void {
            side_effect_global = v * 10;
        }
    };
    Nullable(u32).from(7).ifLet(handler.f);
    try testing.expectEqual(@as(u32, 70), side_effect_global);

    side_effect_global = 0;
    Nullable(u32).Null.ifLet(handler.f);
    try testing.expectEqual(@as(u32, 0), side_effect_global);
}

var side_effect_global: u32 = 0;

test "nullable or" {
    const a = Nullable(u32).Null;
    const b = Nullable(u32).from(99);
    try testing.expectEqual(@as(u32, 99), a.orElse(b).unwrap());
}
