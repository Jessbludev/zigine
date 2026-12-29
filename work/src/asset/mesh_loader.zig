// src/asset/mesh_loader.zig - Mesh loader bindings (tinyobj in C++)
//
// C++ side: cpp/utils/mesh_loader.cpp wraps tinyobjloader.
// Zig side: declares extern functions, returns a Mesh.

const std = @import("std");
const mesh_mod = @import("../scene/mesh.zig");
const vec = @import("../math/vec.zig");
const AABB = @import("../math/aabb.zig").AABB;

pub const LoadedMesh = extern struct {
    vertices: [*]mesh_mod.Vertex,
    vertex_count: u32,
    indices: [*]u32,
    index_count: u32,
    bounds_min: [3]f32,
    bounds_max: [3]f32,
};

extern "C" fn zigine_mesh_load_obj(path: [*:0]const u8, out: *LoadedMesh) bool;
extern "C" fn zigine_mesh_free(m: *LoadedMesh) void;

pub fn loadObj(allocator: std.mem.Allocator, path: []const u8) !mesh_mod.Mesh {
    var path_buf: [512]u8 = undefined;
    if (path.len >= path_buf.len) return error.PathTooLong;
    @memcpy(path_buf[0..path.len], path);
    path_buf[path.len] = 0;

    var lm: LoadedMesh = undefined;
    if (zigine_mesh_load_obj(@ptrCast(&path_buf), &lm)) {
        const verts = try allocator.dupe(mesh_mod.Vertex, lm.vertices[0..lm.vertex_count]);
        const idx = try allocator.dupe(u32, lm.indices[0..lm.index_count]);
        zigine_mesh_free(&lm);

        const min = vec.vec3(lm.bounds_min[0], lm.bounds_min[1], lm.bounds_min[2]);
        const max = vec.vec3(lm.bounds_max[0], lm.bounds_max[1], lm.bounds_max[2]);
        return .{
            .vertices = verts,
            .indices = idx,
            .bounds = AABB.fromMinMax(min, max),
            .name = "loaded_obj",
            .allocator = allocator,
        };
    }
    // Fallback to cube if OBJ loader is unavailable or file missing
    return mesh_mod.Mesh.cube(allocator);
}

test "mesh loader fallback to cube" {
    var m = try loadObj(std.testing.allocator, "nonexistent.obj");
    defer m.deinit();
    try std.testing.expectEqual(@as(usize, 8), m.vertices.len);
}
