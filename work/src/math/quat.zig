// src/math/quat.zig - Quaternion math for rotation

const std = @import("std");
const Vec3 = @import("vec.zig").Vec3;
const vec3 = @import("vec.zig").vec3;
const vec3_dot = @import("vec.zig").vec3_dot;
const vec3_cross = @import("vec.zig").vec3_cross;
const vec3_normalize = @import("vec.zig").vec3_normalize;

/// Quaternion (x, y, z, w) - matches GLSL layout
pub const Quat = @Vector(4, f32);

pub const quat_identity = Quat{ 0, 0, 0, 1 };

pub inline fn quat(x: f32, y: f32, z: f32, w: f32) Quat {
    return Quat{ x, y, z, w };
}

pub inline fn quat_from_axis_angle(axis: Vec3, angle: f32) Quat {
    const half = angle * 0.5;
    const s = @sin(half);
    const n = vec3_normalize(axis);
    return Quat{ n[0] * s, n[1] * s, n[2] * s, @cos(half) };
}

/// Euler angles (ZYX convention) -> quaternion
pub inline fn quat_from_euler(pitch: f32, yaw: f32, roll: f32) Quat {
    const cy = @cos(yaw * 0.5);
    const sy = @sin(yaw * 0.5);
    const cp = @cos(pitch * 0.5);
    const sp = @sin(pitch * 0.5);
    const cr = @cos(roll * 0.5);
    const sr = @sin(roll * 0.5);

    return Quat{
        sr * cp * cy - cr * sp * sy,
        cr * sp * cy + sr * cp * sy,
        cr * cp * sy - sr * sp * cy,
        cr * cp * cy + sr * sp * sy,
    };
}

/// Quaternion conjugate (inverse for unit quats)
pub inline fn quat_conjugate(q: Quat) Quat {
    return Quat{ -q[0], -q[1], -q[2], q[3] };
}

pub inline fn quat_dot(a: Quat, b: Quat) f32 {
    return @reduce(.Add, a * b);
}

pub inline fn quat_lengthSq(q: Quat) f32 {
    return quat_dot(q, q);
}

pub inline fn quat_length(q: Quat) f32 {
    return @sqrt(quat_lengthSq(q));
}

pub inline fn quat_normalize(q: Quat) Quat {
    const len = quat_length(q);
    if (len == 0) return quat_identity;
    return q / @as(Quat, @splat(len));
}

/// Quaternion multiplication (Hamilton product)
pub inline fn quat_mul(a: Quat, b: Quat) Quat {
    return Quat{
        a[3] * b[0] + a[0] * b[3] + a[1] * b[2] - a[2] * b[1],
        a[3] * b[1] - a[0] * b[2] + a[1] * b[3] + a[2] * b[0],
        a[3] * b[2] + a[0] * b[1] - a[1] * b[0] + a[2] * b[3],
        a[3] * b[3] - a[0] * b[0] - a[1] * b[1] - a[2] * b[2],
    };
}

/// Rotate a vector by a quaternion (unit quaternion assumed)
pub inline fn quat_rotate_vec3(q: Quat, v: Vec3) Vec3 {
    // Formula: v' = v + 2w(u × v) + 2(u × (u × v))   where u = q.xyz, w = q.w
    const uv = vec3_cross(vec3(q[0], q[1], q[2]), v);
    const uuv = vec3_cross(vec3(q[0], q[1], q[2]), uv);
    const w2 = @as(Vec3, @splat(2.0 * q[3]));
    const two = @as(Vec3, @splat(2.0));
    return v + uv * w2 + uuv * two;
}

/// Spherical linear interpolation
pub inline fn quat_slerp(a: Quat, b: Quat, t: f32) Quat {
    var cos_omega = quat_dot(a, b);
    var b1 = b;

    // If dot < 0, invert b for shortest arc
    if (cos_omega < 0) {
        b1 = -b1;
        cos_omega = -cos_omega;
    }

    if (cos_omega > 0.9995) {
        // Linear interpolation when very close
        const tv: Quat = @splat(t);
        return quat_normalize(a + (b1 - a) * tv);
    }

    const omega = std.math.acos(cos_omega);
    const sin_omega = @sin(omega);
    const sin_a = @sin((1.0 - t) * omega) / sin_omega;
    const sin_b = @sin(t * omega) / sin_omega;

    return a * @as(Quat, @splat(sin_a)) + b1 * @as(Quat, @splat(sin_b));
}

// ---------------------------------------------------------------------------
// Tests
// ---------------------------------------------------------------------------

test "quat identity rotation" {
    const v = vec3(1, 0, 0);
    const r = quat_rotate_vec3(quat_identity, v);
    try std.testing.expectEqual(v, r);
}

test "quat 90-degree rotation around Y" {
    const q = quat_from_axis_angle(vec3(0, 1, 0), 1.5707963); // 90 deg
    const v = vec3(1, 0, 0);
    const r = quat_rotate_vec3(q, v);
    try std.testing.expectApproxEqAbs(@as(f32, 0), r[0], 0.001);
    try std.testing.expectApproxEqAbs(@as(f32, 0), r[1], 0.001);
    try std.testing.expectApproxEqAbs(@as(f32, -1), r[2], 0.001);
}

test "quat slerp halfway" {
    const a = quat_identity;
    const b = quat_from_axis_angle(vec3(0, 1, 0), 1.5707963);
    const half = quat_slerp(a, b, 0.5);
    const v = quat_rotate_vec3(half, vec3(1, 0, 0));
    // 45 deg around Y: cos(45), 0, -sin(45)
    try std.testing.expectApproxEqAbs(@as(f32, 0.7071), v[0], 0.001);
    try std.testing.expectApproxEqAbs(@as(f32, 0), v[1], 0.001);
    try std.testing.expectApproxEqAbs(@as(f32, -0.7071), v[2], 0.001);
}

test "quat mul is identity when multiplied with identity" {
    const q = quat_from_axis_angle(vec3(1, 0, 0), 0.5);
    const r = quat_mul(q, quat_identity);
    try std.testing.expectEqual(q, r);
}
