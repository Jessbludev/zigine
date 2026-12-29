// src/math/vec.zig - Vector math with @Vector SIMD
// Zig 0.16.0 native, GLSL on GPU. No external deps.

const std = @import("std");

// BIG O por frame:
//   Todas las ops de vec/mat/quat: O(1) por op (dot = 1 mul + 1 hadd;
//   normalize = 1 rsqrt + 1 div por lane; cross = 6 mul + 3 sub).
//   El coste por frame es lineal en nº de ops emitidas, no en N de datos:
//   dominado por el ancho SIMD (@Vector) del target, no por el algoritmo.


/// Vec2 - 2D float vector
pub const Vec2 = @Vector(2, f32);

pub const vec2_zero = Vec2{ 0, 0 };
pub const vec2_one = Vec2{ 1, 1 };
pub const vec2_unit_x = Vec2{ 1, 0 };
pub const vec2_unit_y = Vec2{ 0, 1 };

pub inline fn vec2(x: f32, y: f32) Vec2 {
    return Vec2{ x, y };
}

pub inline fn vec2_dot(a: Vec2, b: Vec2) f32 {
    return @reduce(.Add, a * b);
}

pub inline fn vec2_lengthSq(a: Vec2) f32 {
    return vec2_dot(a, a);
}

pub inline fn vec2_length(a: Vec2) f32 {
    return @sqrt(vec2_lengthSq(a));
}

pub inline fn vec2_normalize(a: Vec2) Vec2 {
    const len = vec2_length(a);
    if (len == 0) return vec2_zero;
    return a / @as(Vec2, @splat(len));
}

pub inline fn vec2_lerp(a: Vec2, b: Vec2, t: f32) Vec2 {
    const tv: Vec2 = @splat(t);
    return a + (b - a) * tv;
}

/// Vec3 - 3D float vector (the most-used math primitive)
pub const Vec3 = @Vector(3, f32);

pub const vec3_zero = Vec3{ 0, 0, 0 };
pub const vec3_one = Vec3{ 1, 1, 1 };
pub const vec3_unit_x = Vec3{ 1, 0, 0 };
pub const vec3_unit_y = Vec3{ 0, 1, 0 };
pub const vec3_unit_z = Vec3{ 0, 0, 1 };

pub inline fn vec3(x: f32, y: f32, z: f32) Vec3 {
    return Vec3{ x, y, z };
}

pub inline fn vec3_from_splat(s: f32) Vec3 {
    return @splat(s);
}

pub inline fn vec3_dot(a: Vec3, b: Vec3) f32 {
    return @reduce(.Add, a * b);
}

pub inline fn vec3_cross(a: Vec3, b: Vec3) Vec3 {
    return Vec3{
        a[1] * b[2] - a[2] * b[1],
        a[2] * b[0] - a[0] * b[2],
        a[0] * b[1] - a[1] * b[0],
    };
}

pub inline fn vec3_lengthSq(a: Vec3) f32 {
    return vec3_dot(a, a);
}

pub inline fn vec3_length(a: Vec3) f32 {
    return @sqrt(vec3_lengthSq(a));
}

pub inline fn vec3_normalize(a: Vec3) Vec3 {
    const len = vec3_length(a);
    if (len == 0) return vec3_zero;
    return a / @as(Vec3, @splat(len));
}

pub inline fn vec3_lerp(a: Vec3, b: Vec3, t: f32) Vec3 {
    const tv: Vec3 = @splat(t);
    return a + (b - a) * tv;
}

pub inline fn vec3_reflect(v: Vec3, n: Vec3) Vec3 {
    const d = vec3_dot(v, n);
    const dv: Vec3 = @splat(2.0 * d);
    return v - n * dv;
}

/// Vec4 - 4D float vector (also used as RGBA color)
pub const Vec4 = @Vector(4, f32);

pub const vec4_zero = Vec4{ 0, 0, 0, 0 };
pub const vec4_one = Vec4{ 1, 1, 1, 1 };

pub inline fn vec4(x: f32, y: f32, z: f32, w: f32) Vec4 {
    return Vec4{ x, y, z, w };
}

pub inline fn vec4_dot(a: Vec4, b: Vec4) f32 {
    return @reduce(.Add, a * b);
}

pub inline fn vec4_length(a: Vec4) f32 {
    return @sqrt(vec4_dot(a, a));
}

pub inline fn vec4_normalize(a: Vec4) Vec4 {
    const len = vec4_length(a);
    if (len == 0) return vec4_zero;
    return a / @as(Vec4, @splat(len));
}

/// IVec3 - 3D int vector (used for grid/voxel coords)
pub const IVec3 = @Vector(3, i32);

pub inline fn ivec3(x: i32, y: i32, z: i32) IVec3 {
    return IVec3{ x, y, z };
}

// ---------------------------------------------------------------------------
// Tests
// ---------------------------------------------------------------------------

test "vec2 basics" {
    const a = vec2(3, 4);
    try std.testing.expectEqual(@as(f32, 25), vec2_lengthSq(a));
    try std.testing.expectEqual(@as(f32, 5), vec2_length(a));
    const n = vec2_normalize(a);
    try std.testing.expectApproxEqAbs(@as(f32, 1.0), vec2_length(n), 0.0001);
}

test "vec3 cross product (right-hand rule)" {
    const x = vec3_unit_x;
    const y = vec3_unit_y;
    const z = vec3_cross(x, y);
    try std.testing.expectEqual(vec3_unit_z, z);
}

test "vec3 dot product" {
    try std.testing.expectEqual(@as(f32, 14), vec3_dot(vec3(1, 2, 3), vec3(1, 2, 3)));
}

test "vec3 reflect" {
    const v = vec3(1, -1, 0);
    const n = vec3_unit_y;
    const r = vec3_reflect(v, n);
    try std.testing.expectApproxEqAbs(@as(f32, 1), r[0], 0.0001);
    try std.testing.expectApproxEqAbs(@as(f32, 1), r[1], 0.0001);
}

test "vec3 lerp" {
    const a = vec3(0, 0, 0);
    const b = vec3(10, 20, 30);
    const r = vec3_lerp(a, b, 0.5);
    try std.testing.expectEqual(vec3(5, 10, 15), r);
}

test "vec4 normalize" {
    const a = vec4(0, 0, 0, 4);
    const n = vec4_normalize(a);
    try std.testing.expectEqual(vec4(0, 0, 0, 1), n);
}
