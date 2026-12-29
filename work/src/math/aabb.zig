// src/math/aabb.zig - Axis-Aligned Bounding Box

const std = @import("std");
const Vec3 = @import("vec.zig").Vec3;
const vec3 = @import("vec.zig").vec3;

pub const AABB = struct {
    min: Vec3,
    max: Vec3,

    pub const empty = AABB{
        .min = vec3(std.math.inf(f32), std.math.inf(f32), std.math.inf(f32)),
        .max = vec3(-std.math.inf(f32), -std.math.inf(f32), -std.math.inf(f32)),
    };

    pub fn fromMinMax(min: Vec3, max: Vec3) AABB {
        return .{ .min = min, .max = max };
    }

    pub fn fromCenterExtents(c: Vec3, ext: Vec3) AABB {
        return .{ .min = c - ext, .max = c + ext };
    }

    pub fn center(self: AABB) Vec3 {
        return (self.min + self.max) * @as(Vec3, @splat(0.5));
    }

    pub fn extents(self: AABB) Vec3 {
        return (self.max - self.min) * @as(Vec3, @splat(0.5));
    }

    pub fn contains(self: AABB, p: Vec3) bool {
        return p[0] >= self.min[0] and p[0] <= self.max[0] and
            p[1] >= self.min[1] and p[1] <= self.max[1] and
            p[2] >= self.min[2] and p[2] <= self.max[2];
    }

    pub fn intersects(self: AABB, other: AABB) bool {
        return !(self.max[0] < other.min[0] or self.min[0] > other.max[0] or
            self.max[1] < other.min[1] or self.min[1] > other.max[1] or
            self.max[2] < other.min[2] or self.min[2] > other.max[2]);
    }

    pub fn merge(self: AABB, other: AABB) AABB {
        return .{
            .min = @min(self.min, other.min),
            .max = @max(self.max, other.max),
        };
    }

    pub fn expand(self: AABB, point: Vec3) AABB {
        return .{
            .min = @min(self.min, point),
            .max = @max(self.max, point),
        };
    }
};

test "aabb contains" {
    const a = AABB.fromCenterExtents(vec3(0, 0, 0), vec3(1, 1, 1));
    try std.testing.expect(a.contains(vec3(0.5, 0.5, 0.5)));
    try std.testing.expect(!a.contains(vec3(2, 0, 0)));
}

test "aabb intersects" {
    const a = AABB.fromCenterExtents(vec3(0, 0, 0), vec3(1, 1, 1));
    const b = AABB.fromCenterExtents(vec3(1.5, 0, 0), vec3(1, 1, 1));
    try std.testing.expect(a.intersects(b));
    const c = AABB.fromCenterExtents(vec3(5, 0, 0), vec3(1, 1, 1));
    try std.testing.expect(!a.intersects(c));
}

test "aabb merge" {
    const a = AABB.fromCenterExtents(vec3(0, 0, 0), vec3(1, 1, 1));
    const b = AABB.fromCenterExtents(vec3(2, 0, 0), vec3(1, 1, 1));
    const m = a.merge(b);
    try std.testing.expectEqual(@as(f32, -1), m.min[0]);
    try std.testing.expectEqual(@as(f32, 3), m.max[0]);
}
