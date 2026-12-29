// src/core/sealed.zig - Kotlin-style sealed classes + when() dispatch
//
// In Kotlin, `sealed class` defines a closed hierarchy: the compiler knows
// all subtypes at compile time, which lets `when(x)` be exhaustive without
// an `else` branch.
//
// In Zig, we model this with `union(enum)` (a tagged union). The Sealed()
// helper provides:
//   - type-safe construction via per-variant constructors
//   - `when(value, table)` for exhaustive pattern matching
//   - `whenOrDefault(value, table, default)` for non-exhaustive
//   - `is(Variant, value)` for type narrowing
//   - `as(Variant, value)` for safe downcast (returns Nullable)
//
// Example:
//   const Shape = Sealed(union(enum) {
//       circle: Circle,
//       square: Square,
//       triangle: Triangle,
//   });
//
//   fn area(s: Shape.Inner) f32 {
//       return when(s, .{
//           .circle = circleArea,
//           .square = squareArea,
//           .triangle = triangleArea,
//       });
//   }
//   fn circleArea(c: Circle) f32 { return std.math.pi * c.radius * c.radius; }
//   ...
//
// If you miss a variant, comptime error (exhaustiveness check).

const std = @import("std");
const Nullable = @import("nullable.zig").Nullable;

/// Wrap a tagged union to add Sealed-style helpers.
pub fn Sealed(comptime TaggedUnion: type) type {
    return struct {
        pub const Inner = TaggedUnion;
        pub const Tag = std.meta.Tag(TaggedUnion);

        /// Construct from a variant value.
        pub fn from(value: TaggedUnion) TaggedUnion {
            return value;
        }

        /// Check if `value` is the given variant (by tag name).
        pub fn is(value: TaggedUnion, comptime tag_name: []const u8) bool {
            return std.meta.activeTag(value) == @field(Tag, tag_name);
        }

        /// Safe downcast to a specific variant. Returns Nullable(T).
        pub fn as(value: TaggedUnion, comptime tag_name: []const u8) Nullable(@FieldType(TaggedUnion, tag_name)) {
            if (value == @field(Tag, tag_name)) {
                return Nullable(@FieldType(TaggedUnion, tag_name)).from(@field(value, tag_name));
            }
            return Nullable(@FieldType(TaggedUnion, tag_name)).Null;
        }
    };
}

/// Exhaustive pattern matching (Kotlin `when`).
///
/// `table` is a struct with one field per variant of `value`'s tag,
/// each field is a *function pointer* `*const fn (PayloadT) Result`.
///
/// If a variant is missing from the table, comptime error.
/// If a variant has no payload (void), the function takes no args.
pub fn when(
    value: anytype,
    table: anytype,
) WhenResult(@TypeOf(value), @TypeOf(table)) {
    const T = @TypeOf(value);
    const Tag = std.meta.Tag(T);
    const tag = std.meta.activeTag(value);

    // Verify exhaustiveness at comptime
    comptime verifyExhaustive(T, @TypeOf(table));

    inline for (@typeInfo(@TypeOf(table)).@"struct".field_names) |fname| {
        if (@field(Tag, fname) == tag) {
            const handler = @field(table, fname);
            const payload = @field(value, fname);
            if (@TypeOf(payload) == void) {
                return handler();
            } else {
                return handler(payload);
            }
        }
    }
    unreachable;
}

/// Non-exhaustive when() with a default branch.
pub fn whenOrDefault(
    value: anytype,
    table: anytype,
    default: anytype,
) WhenResultOrDefault(@TypeOf(value), @TypeOf(table), @TypeOf(default)) {
    const T = @TypeOf(value);
    const Tag = std.meta.Tag(T);
    const tag = std.meta.activeTag(value);

    inline for (@typeInfo(@TypeOf(table)).@"struct".field_names) |fname| {
        if (@field(Tag, fname) == tag) {
            const handler = @field(table, fname);
            const payload = @field(value, fname);
            const R = WhenResultOrDefault(T, @TypeOf(table), @TypeOf(default));
            if (@TypeOf(payload) == void) {
                return @as(R, handler());
            } else {
                return @as(R, handler(payload));
            }
        }
    }
    return default;
}

fn WhenResultOrDefault(comptime T: type, comptime Table: type, comptime Default: type) type {
    _ = T;
    _ = Table;
    return Default;
}

fn verifyExhaustive(comptime T: type, comptime Table: type) void {
    const Tag = std.meta.Tag(T);
    const tag_field_names = @typeInfo(Tag).@"enum".field_names;
    const table_field_names = @typeInfo(Table).@"struct".field_names;

    outer: for (tag_field_names) |tf_name| {
        for (table_field_names) |hf_name| {
            if (std.mem.eql(u8, tf_name, hf_name)) continue :outer;
        }
        @compileError("Non-exhaustive when(): missing variant '" ++ tf_name ++ "' for type " ++ @typeName(T));
    }
}

fn WhenResult(comptime T: type, comptime Table: type) type {
    _ = T;
    const field_names = @typeInfo(Table).@"struct".field_names;
    const field_types = @typeInfo(Table).@"struct".field_types;
    if (field_names.len == 0) {
        @compileError("when() requires at least one variant in the table");
    }
    const Fn = field_types[0];
    const info = @typeInfo(Fn);
    if (info == .@"fn") {
        return info.@"fn".return_type.?;
    }
    if (info == .@"pointer") {
        const fn_type = info.@"pointer".child;
        const fn_info = @typeInfo(fn_type);
        if (fn_info == .@"fn") {
            return fn_info.@"fn".return_type.?;
        }
    }
    @compileError("Expected handler to be a function or function pointer, got " ++ @typeName(Fn));
}

// -----------------------------------------------------------------------------
// Tests
// -----------------------------------------------------------------------------

const testing = std.testing;

const TestCircle = struct { radius: f32 };
const TestSquare = struct { side: f32 };
const TestTriangle = struct { base: f32, height: f32 };

const TestShape = Sealed(union(enum) {
    circle: TestCircle,
    square: TestSquare,
    triangle: TestTriangle,
});

fn circleArea(c: TestCircle) f32 {
    return std.math.pi * c.radius * c.radius;
}
fn squareArea(s: TestSquare) f32 {
    return s.side * s.side;
}
fn triangleArea(t: TestTriangle) f32 {
    return 0.5 * t.base * t.height;
}

test "sealed when exhaustive" {
    const s = TestShape.from(.{ .circle = .{ .radius = 2.0 } });
    const area: f32 = when(s, .{
        .circle = circleArea,
        .square = squareArea,
        .triangle = triangleArea,
    });
    try testing.expectApproxEqAbs(@as(f32, 12.566), area, 0.01);
}

fn startMsg() []const u8 {
    return "GO";
}
fn stopMsg() []const u8 {
    return "STOP";
}
fn pauseMsg() []const u8 {
    return "WAIT";
}

test "sealed when no payload" {
    const Signal = Sealed(union(enum) {
        start,
        stop,
        pause,
    });

    const sig: Signal.Inner = .start;
    const msg: []const u8 = when(sig, .{
        .start = startMsg,
        .stop = stopMsg,
        .pause = pauseMsg,
    });
    try testing.expectEqualStrings("GO", msg);
}

test "sealed is + as (smart cast)" {
    const s = TestShape.from(.{ .square = .{ .side = 5.0 } });

    try testing.expect(TestShape.is(s, "square"));
    try testing.expect(!TestShape.is(s, "circle"));

    const sq = TestShape.as(s, "square");
    try testing.expect(sq.notNull());
    try testing.expectEqual(@as(f32, 5.0), sq.unwrap().side);

    const ci = TestShape.as(s, "circle");
    try testing.expect(ci.isNull());
}

test "sealed whenOrDefault" {
    const s = TestShape.from(.{ .triangle = .{ .base = 4.0, .height = 3.0 } });

    const area: f32 = whenOrDefault(s, .{
        .circle = circleArea,
    }, @as(f32, 0.0));
    try testing.expectEqual(@as(f32, 0.0), area);
}
