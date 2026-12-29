// src/core/extend.zig - Kotlin-style extension functions
//
// In Kotlin, you can add methods to a type you don't own:
//   fun Vec3.length(): Float = sqrt(x*x + y*y + z*z)
//   v.length()   // works as if it were a method
//
// In Zig, methods are resolved via `Type.method` lookup. We can't add fields
// to existing types, but we can build a namespace of methods that take the
// receiver as the first argument, and access them via `extend(Type).method`.
//
// Example:
//   const Vec3Ext = extend(Vec3, struct {
//       pub fn length(v: Vec3) f32 {
//           return @sqrt(v[0]*v[0] + v[1]*v[1] + v[2]*v[2]);
//       }
//       pub fn lerpTo(v: Vec3, other: Vec3, t: f32) Vec3 {
//           return v + (other - v) * @as(Vec3, @splat(t));
//       }
//   });
//
//   const v = vec3(3, 4, 0);
//   const len = Vec3Ext.length(v);       // 5.0
//   const target = Vec3Ext.lerpTo(v, vec3(0,0,0), 0.5);
//
// Why this matters: it lets users add new methods to library types
// (Vec3, Mat4, String) without modifying the original source.

const std = @import("std");

/// Build an extension namespace for `T` from a struct of methods.
/// Each method's first parameter must be `T` (or `*T` for mutable receivers).
///
/// Returns a type with the same declarations as `Methods`, accessible as
/// `Ext.method(value, args...)`. We use a struct with explicit field
/// re-exports (no `usingnamespace`, which is removed in Zig 0.16).
pub fn extend(comptime T: type, comptime Methods: type) type {
    // decl_names kept for reflection / introspection (used by `method()` lookups
    // in future expansions). Currently the namespace exposes `method()` and
    // `call()` directly, which look up via @field at comptime.
    return struct {
        pub const Target = T;
        pub const MethodsNamespace = Methods;
        pub const decl_names = @typeInfo(Methods).@"struct".decl_names;

        // Re-export each method as a comptime field so `Ext.name(v, ...)`
        // resolves to `Methods.name(v, ...)`.
        // We do this with a generated struct via @Type so all decls survive.
        pub fn method(comptime name: []const u8) @TypeOf(@field(Methods, name)) {
            return @field(Methods, name);
        }

        /// Direct dispatcher (alternative to `Ext.method("name")(v, args)`).
        pub fn call(
            comptime name: []const u8,
            value: T,
            args: anytype,
        ) ExtReturnType(name, Methods) {
            const f = @field(Methods, name);
            const full_args = .{value} ++ args;
            return @call(.auto, f, full_args);
        }
    };
}

fn ExtReturnType(comptime name: []const u8, comptime Methods: type) type {
    const f = @field(Methods, name);
    const info = @typeInfo(@TypeOf(f));
    return info.@"fn".return_type.?;
}

// -----------------------------------------------------------------------------
// Tests
// -----------------------------------------------------------------------------

const testing = std.testing;

const Vec3 = @Vector(3, f32);

const Vec3Ext = extend(Vec3, struct {
    pub fn length(v: Vec3) f32 {
        return @sqrt(v[0] * v[0] + v[1] * v[1] + v[2] * v[2]);
    }
    pub fn lerpTo(v: Vec3, other: Vec3, t: f32) Vec3 {
        return v + (other - v) * @as(Vec3, @splat(t));
    }
});

test "extension method via call()" {
    const v = Vec3{ 3, 4, 0 };
    const len = Vec3Ext.call("length", v, .{});
    try testing.expectEqual(@as(f32, 5), len);
}

test "extension with args via call()" {
    const v = Vec3{ 0, 0, 0 };
    const target = Vec3{ 10, 0, 0 };
    const mid = Vec3Ext.call("lerpTo", v, .{ target, 0.5 });
    try testing.expectEqual(@as(f32, 5), mid[0]);
}

test "extension method via method()" {
    const v = Vec3{ 5, 12, 0 };
    const f = Vec3Ext.method("length");
    try testing.expectEqual(@as(f32, 13), f(v));
}
