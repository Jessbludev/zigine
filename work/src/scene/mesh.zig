// src/scene/mesh.zig - Mesh data (vertex + index buffers)

const std = @import("std");
const vec = @import("../math/vec.zig");
const AABB = @import("../math/aabb.zig").AABB;

pub const Vertex = extern struct {
    position: [3]f32 align(16),
    normal: [3]f32 align(16),
    uv: [2]f32 align(8),
    color: [4]f32 align(16),
};

pub const Mesh = struct {
    vertices: []Vertex,
    indices: []u32,
    bounds: AABB,
    name: []const u8 = "",
    allocator: std.mem.Allocator,

    const Self = @This();

    // O(1) — 2 frees.
    pub fn deinit(self: *Self) void {
        self.allocator.free(self.vertices);
        self.allocator.free(self.indices);
    }

    /// Builds a unit cube (8 vertices, 36 indices, 12 triangles).
    // O(1) — 2 dupes (vertices + indices).
    pub fn cube(allocator: std.mem.Allocator) !Self {
        const verts = [_]Vertex{
            .{ .position = .{ -0.5, -0.5, -0.5 }, .normal = .{ 0, 0, -1 }, .uv = .{ 0, 0 }, .color = .{ 1, 1, 1, 1 } },
            .{ .position = .{ 0.5, -0.5, -0.5 }, .normal = .{ 0, 0, -1 }, .uv = .{ 1, 0 }, .color = .{ 1, 1, 1, 1 } },
            .{ .position = .{ 0.5, 0.5, -0.5 }, .normal = .{ 0, 0, -1 }, .uv = .{ 1, 1 }, .color = .{ 1, 1, 1, 1 } },
            .{ .position = .{ -0.5, 0.5, -0.5 }, .normal = .{ 0, 0, -1 }, .uv = .{ 0, 1 }, .color = .{ 1, 1, 1, 1 } },
            .{ .position = .{ -0.5, -0.5, 0.5 }, .normal = .{ 0, 0, 1 }, .uv = .{ 0, 0 }, .color = .{ 1, 1, 1, 1 } },
            .{ .position = .{ 0.5, -0.5, 0.5 }, .normal = .{ 0, 0, 1 }, .uv = .{ 1, 0 }, .color = .{ 1, 1, 1, 1 } },
            .{ .position = .{ 0.5, 0.5, 0.5 }, .normal = .{ 0, 0, 1 }, .uv = .{ 1, 1 }, .color = .{ 1, 1, 1, 1 } },
            .{ .position = .{ -0.5, 0.5, 0.5 }, .normal = .{ 0, 0, 1 }, .uv = .{ 0, 1 }, .color = .{ 1, 1, 1, 1 } },
        };
        const idx = [_]u32{
            0, 1, 2, 0, 2, 3,
            4, 5, 6, 4, 6, 7,
            0, 4, 7, 0, 7, 3,
            1, 5, 6, 1, 6, 2,
            3, 2, 6, 3, 6, 7,
            0, 1, 5, 0, 5, 4,
        };

        const v = try allocator.dupe(Vertex, &verts);
        const i = try allocator.dupe(u32, &idx);

        return .{
            .vertices = v,
            .indices = i,
            .bounds = AABB.fromMinMax(vec.vec3(-0.5, -0.5, -0.5), vec.vec3(0.5, 0.5, 0.5)),
            .name = "cube",
            .allocator = allocator,
        };
    }
};

test "mesh cube" {
    var m = try Mesh.cube(std.testing.allocator);
    defer m.deinit();
    try std.testing.expectEqual(@as(usize, 8), m.vertices.len);
    try std.testing.expectEqual(@as(usize, 36), m.indices.len);
    try std.testing.expect(m.bounds.contains(vec.vec3(0, 0, 0)));
}
