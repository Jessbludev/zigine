// src/scene/camera.zig - Camera types
//
// BIG O por frame:
//   viewMatrix/projectionMatrix/viewProjection : O(1) — ops matemáticas fijas
//   (look_at = 2 cross + 3 normalize; perspective = 8 stores).
//
const std = @import("std");
const mat = @import("../math/mat.zig");
const vec = @import("../math/vec.zig");
const Transform = @import("../math/transform.zig").Transform;

pub const ProjectionKind = enum {
    perspective,
    orthographic,
};

pub const Camera = struct {
    transform: Transform = .{},
    fov_y: f32 = 1.0472, // 60 degrees
    aspect: f32 = 16.0 / 9.0,
    near: f32 = 0.1,
    far: f32 = 1000.0,
    ortho_size: f32 = 5.0,
    kind: ProjectionKind = .perspective,

    // O(1) — look_at: 2 cross + 3 normalize + 12 stores.
    pub fn viewMatrix(self: *const Camera) mat.Mat4 {
        const eye = self.transform.translation;
        // forward direction from rotation
        const forward = vec.vec3(0, 0, -1);
        const f = vec.quat_rotate_vec3(self.transform.rotation, forward);
        const target = eye + f;
        const up = vec.vec3(0, 1, 0);
        return mat.mat4_look_at(eye, target, up);
    }

    // O(1) — 8 stores + 4 divisiones.
    pub fn projectionMatrix(self: *const Camera) mat.Mat4 {
        return switch (self.kind) {
            .perspective => mat.mat4_perspective(self.fov_y, self.aspect, self.near, self.far),
            .orthographic => blk: {
                const half = self.ortho_size;
                const h = half;
                const w = half * self.aspect;
                break :blk mat.mat4_ortho(-w, w, -h, h, self.near, self.far);
            },
        };
    }

    pub fn viewProjection(self: *const Camera) mat.Mat4 {
        return mat.mat4_mul(self.projectionMatrix(), self.viewMatrix());
    }
};

test "camera perspective" {
    var cam = Camera{};
    cam.aspect = 16.0 / 9.0;
    const p = cam.projectionMatrix();
    try std.testing.expect(p[0][0] > 0);
    try std.testing.expect(p[1][1] < 0); // Vulkan Y-flip
}

test "camera view matrix" {
    var cam = Camera{};
    cam.transform.translation = vec.vec3(0, 0, 5);
    const v = cam.viewMatrix();
    try std.testing.expectApproxEqAbs(@as(f32, 5), v[3][2], 0.001);
}
