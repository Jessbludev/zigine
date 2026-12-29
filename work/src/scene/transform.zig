// src/scene/transform.zig - Convenience re-exports for scene module
//
// Historical note: this file was originally a stub that re-exported
// `math/transform.zig`. The DEBT.md entry "scene/transform.zig vs
// math/transform.zig" flagged this as a stub that could mislead.
//
// Resolution: keep the re-export for backward compatibility. The scene
// module uses TRS transforms from `math/transform.zig`. There is no
// scene-specific Transform type — `math/transform.zig.Transform` is the
// single source of truth.
//
// `mat4_identity` is exported here as a convenience for callers that need
// the identity matrix (previously this was exported as `Transform.identity`,
// which is a Transform struct, not a Mat4 — the name was misleading and
// has been corrected).

const math_transform = @import("../math/transform.zig");
const mat = @import("../math/mat.zig");

pub const Transform = math_transform.Transform;
pub const mat4_identity = mat.mat4_identity;
pub const mat4_trs = mat.mat4_trs;
pub const mat4_transform_point = mat.mat4_transform_point;
pub const mat4_translate = mat.mat4_translate;
pub const mat4_scale = mat.mat4_scale;
pub const mat4_mul = mat.mat4_mul;
