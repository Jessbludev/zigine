// src/math/transform.zig - TRS transform

const std = @import("std");
const Vec3 = @import("vec.zig").Vec3;
const vec3 = @import("vec.zig").vec3;
const Quat = @import("quat.zig").Quat;
const quat_identity = @import("quat.zig").quat_identity;
const Mat4 = @import("mat.zig").Mat4;
const mat4_trs = @import("mat.zig").mat4_trs;

/// TRS transform (translation, rotation, scale)
pub const Transform = struct {
    translation: Vec3 = vec3(0, 0, 0),
    rotation: Quat = quat_identity,
    scale: Vec3 = vec3(1, 1, 1),

    pub const identity = Transform{};

    pub fn toMat4(self: Transform) Mat4 {
        return mat4_trs(self.translation, self.rotation, self.scale);
    }

    /// Compose: child * parent (parent transform applied first)
    pub fn compose(child: Transform, parent: Transform) Transform {
        const parent_mat = parent.toMat4();
        const parented_t = @import("mat.zig").mat4_transform_point(parent_mat, child.translation);
        const parented_rot = @import("quat.zig").quat_mul(parent.rotation, child.rotation);
        const parented_scale = parent.scale * child.scale;
        return .{
            .translation = parented_t,
            .rotation = parented_rot,
            .scale = parented_scale,
        };
    }
};

test "transform identity to mat4" {
    const t = Transform.identity;
    const m = t.toMat4();
    try std.testing.expectEqual(@import("mat.zig").mat4_identity, m);
}

test "transform translate" {
    const t = Transform{ .translation = vec3(1, 2, 3) };
    const m = t.toMat4();
    try std.testing.expectEqual(@as(f32, 1), m[3][0]);
    try std.testing.expectEqual(@as(f32, 2), m[3][1]);
    try std.testing.expectEqual(@as(f32, 3), m[3][2]);
}
