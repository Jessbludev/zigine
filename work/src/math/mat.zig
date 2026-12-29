// src/math/mat.zig - Matrix math (4x4 column-major for Vulkan/GLSL)

const std = @import("std");
const vec_mod = @import("vec.zig");
const Vec3 = vec_mod.Vec3;
const Vec4 = vec_mod.Vec4;
const vec3 = vec_mod.vec3;
const vec3_cross = vec_mod.vec3_cross;
const vec3_dot = vec_mod.vec3_dot;
const vec3_normalize = vec_mod.vec3_normalize;
const Quat = @import("quat.zig").Quat;

/// 4x4 column-major matrix, matches GLSL `mat4` and Vulkan's expected layout.
pub const Mat4 = [4]Vec4;

pub const mat4_identity = Mat4{
    .{ 1, 0, 0, 0 },
    .{ 0, 1, 0, 0 },
    .{ 0, 0, 1, 0 },
    .{ 0, 0, 0, 1 },
};

pub inline fn mat4_identity_fn() Mat4 {
    return mat4_identity;
}

/// Column-major multiply: result = a * b
pub inline fn mat4_mul(a: Mat4, b: Mat4) Mat4 {
    var r: Mat4 = undefined;
    inline for (0..4) |col| {
        inline for (0..4) |row| {
            var sum: f32 = 0;
            inline for (0..4) |k| {
                sum += a[k][row] * b[col][k];
            }
            r[col][row] = sum;
        }
    }
    return r;
}

/// Translate matrix
pub inline fn mat4_translate(t: Vec3) Mat4 {
    return Mat4{
        .{ 1, 0, 0, 0 },
        .{ 0, 1, 0, 0 },
        .{ 0, 0, 1, 0 },
        .{ t[0], t[1], t[2], 1 },
    };
}

/// Scale matrix
pub inline fn mat4_scale(s: Vec3) Mat4 {
    return Mat4{
        .{ s[0], 0, 0, 0 },
        .{ 0, s[1], 0, 0 },
        .{ 0, 0, s[2], 0 },
        .{ 0, 0, 0, 1 },
    };
}

/// Rotation around X axis
pub inline fn mat4_rot_x(angle: f32) Mat4 {
    const c = @cos(angle);
    const s = @sin(angle);
    return Mat4{
        .{ 1, 0, 0, 0 },
        .{ 0, c, s, 0 },
        .{ 0, -s, c, 0 },
        .{ 0, 0, 0, 1 },
    };
}

/// Rotation around Y axis
pub inline fn mat4_rot_y(angle: f32) Mat4 {
    const c = @cos(angle);
    const s = @sin(angle);
    return Mat4{
        .{ c, 0, -s, 0 },
        .{ 0, 1, 0, 0 },
        .{ s, 0, c, 0 },
        .{ 0, 0, 0, 1 },
    };
}

/// Rotation around Z axis
pub inline fn mat4_rot_z(angle: f32) Mat4 {
    const c = @cos(angle);
    const s = @sin(angle);
    return Mat4{
        .{ c, s, 0, 0 },
        .{ -s, c, 0, 0 },
        .{ 0, 0, 1, 0 },
        .{ 0, 0, 0, 1 },
    };
}

/// Rotation from quaternion
pub inline fn mat4_from_quat(q: Quat) Mat4 {
    const xx = q[0] * q[0];
    const yy = q[1] * q[1];
    const zz = q[2] * q[2];
    const xy = q[0] * q[1];
    const xz = q[0] * q[2];
    const yz = q[1] * q[2];
    const wx = q[3] * q[0];
    const wy = q[3] * q[1];
    const wz = q[3] * q[2];

    return Mat4{
        .{ 1 - 2 * (yy + zz), 2 * (xy + wz), 2 * (xz - wy), 0 },
        .{ 2 * (xy - wz), 1 - 2 * (xx + zz), 2 * (yz + wx), 0 },
        .{ 2 * (xz + wy), 2 * (yz - wx), 1 - 2 * (xx + yy), 0 },
        .{ 0, 0, 0, 1 },
    };
}

/// TRS: translation, rotation (quat), scale
pub inline fn mat4_trs(t: Vec3, q: Quat, s: Vec3) Mat4 {
    const t_mat = mat4_translate(t);
    const r_mat = mat4_from_quat(q);
    const s_mat = mat4_scale(s);
    return mat4_mul(t_mat, mat4_mul(r_mat, s_mat));
}

/// Perspective projection (Vulkan NDC depth [0,1], right-handed)
pub inline fn mat4_perspective(fov_y: f32, aspect: f32, near: f32, far: f32) Mat4 {
    const f = 1.0 / @tan(fov_y / 2.0);
    const range = far - near;

    return Mat4{
        .{ f / aspect, 0, 0, 0 },
        .{ 0, -f, 0, 0 },
        .{ 0, 0, far / range, 1 },
        .{ 0, 0, -(far * near) / range, 0 },
    };
}

/// Orthographic projection (Vulkan NDC depth [0,1])
pub inline fn mat4_ortho(left: f32, right: f32, bottom: f32, top: f32, near: f32, far: f32) Mat4 {
    const r = 1.0 / (right - left);
    const t = 1.0 / (top - bottom);
    const f = 1.0 / (far - near);

    return Mat4{
        .{ 2 * r, 0, 0, 0 },
        .{ 0, 2 * t, 0, 0 },
        .{ 0, 0, -f, 0 },
        .{ -(right + left) * r, -(top + bottom) * t, -near * f, 1 },
    };
}

/// Look-at (right-handed)
pub inline fn mat4_look_at(eye: Vec3, target: Vec3, up: Vec3) Mat4 {
    const z = vec3_normalize(eye - target);
    const x = vec3_normalize(vec3_cross(up, z));
    const y = vec3_cross(z, x);

    return Mat4{
        .{ x[0], y[0], z[0], 0 },
        .{ x[1], y[1], z[1], 0 },
        .{ x[2], y[2], z[2], 0 },
        .{ -vec3_dot(x, eye), -vec3_dot(y, eye), -vec3_dot(z, eye), 1 },
    };
}

/// Transpose
pub inline fn mat4_transpose(m: Mat4) Mat4 {
    var r: Mat4 = undefined;
    inline for (0..4) |i| {
        inline for (0..4) |j| {
            r[i][j] = m[j][i];
        }
    }
    return r;
}

/// Transform a point by a Mat4 (assumes w=1)
pub inline fn mat4_transform_point(m: Mat4, p: Vec3) Vec3 {
    const v4 = Vec4{ p[0], p[1], p[2], 1 };
    var out: Vec4 = .{ 0, 0, 0, 0 };
    inline for (0..4) |col| {
        out += @as(Vec4, @splat(v4[col])) * m[col];
    }
    if (out[3] != 0 and out[3] != 1) {
        const inv = 1.0 / out[3];
        return vec3(out[0] * inv, out[1] * inv, out[2] * inv);
    }
    return vec3(out[0], out[1], out[2]);
}

/// Transform a direction by a Mat4 (assumes w=0)
pub inline fn mat4_transform_dir(m: Mat4, d: Vec3) Vec3 {
    var out: Vec3 = .{ 0, 0, 0 };
    inline for (0..3) |col| {
        out += @as(Vec3, @splat(d[col])) * Vec3{ m[col][0], m[col][1], m[col][2] };
    }
    return out;
}

// ---------------------------------------------------------------------------
// Tests
// ---------------------------------------------------------------------------

test "mat4 identity multiply is identity" {
    const m = mat4_mul(mat4_identity, mat4_identity);
    try std.testing.expectEqual(mat4_identity, m);
}

test "mat4 translate" {
    const m = mat4_translate(vec3(1, 2, 3));
    try std.testing.expectEqual(@as(f32, 1), m[3][0]);
    try std.testing.expectEqual(@as(f32, 2), m[3][1]);
    try std.testing.expectEqual(@as(f32, 3), m[3][2]);
}

test "mat4 translate then transform origin" {
    const m = mat4_translate(vec3(5, 0, 0));
    const p = mat4_transform_point(m, vec3(0, 0, 0));
    try std.testing.expectEqual(vec3(5, 0, 0), p);
}

test "mat4 perspective sanity" {
    const m = mat4_perspective(1.0472, 1.7777, 0.1, 100.0);
    try std.testing.expect(m[0][0] > 0);
    try std.testing.expect(m[1][1] < 0);
    try std.testing.expect(m[2][2] > 0);
}

test "mat4 transpose" {
    const m = mat4_translate(vec3(1, 2, 3));
    const t = mat4_transpose(m);
    try std.testing.expectEqual(@as(f32, 1), t[0][3]);
    try std.testing.expectEqual(@as(f32, 2), t[1][3]);
    try std.testing.expectEqual(@as(f32, 3), t[2][3]);
}
