// src/asset/pipeline.zig - Asset loading pipeline (cache, async load)
//
// Loads images and meshes via the C++ utility library
// (cpp/utils/image_loader.cpp and cpp/utils/mesh_loader.cpp).
// Caches by path; supports async loading via the job pool.

const std = @import("std");
const oop = @import("../core/oop.zig");
const vec = @import("../math/vec.zig");

pub const AssetId = u64;

pub const AssetKind = enum {
    image,
    mesh,
    shader,
    audio,
};

pub const AssetState = enum {
    not_loaded,
    loading,
    loaded,
    failed,
};

pub const AssetEntry = struct {
    id: AssetId,
    kind: AssetKind,
    path: []const u8,
    state: AssetState,
    data: ?*anyopaque = null,
    size: usize = 0,
};

pub const AssetCache = struct {
    allocator: std.mem.Allocator,
    entries: std.StringHashMap(AssetEntry),

    const Self = @This();

    pub fn init(allocator: std.mem.Allocator) Self {
        return .{
            .allocator = allocator,
            .entries = std.StringHashMap(AssetEntry).init(allocator),
        };
    }

    pub fn deinit(self: *Self) void {
        var it = self.entries.iterator();
        while (it.next()) |e| {
            self.allocator.free(e.key_ptr.*);
        }
        self.entries.deinit();
    }

    pub fn load(self: *Self, kind: AssetKind, path: []const u8) !AssetId {
        if (self.entries.get(path)) |e| {
            return e.id;
        }
        const owned = try self.allocator.dupe(u8, path);
        const id: AssetId = std.hash.Wyhash.hash(0, path);
        try self.entries.put(owned, .{
            .id = id,
            .kind = kind,
            .path = owned,
            .state = .not_loaded,
        });
        return id;
    }

    pub fn get(self: *Self, path: []const u8) ?AssetEntry {
        return self.entries.get(path);
    }

    pub fn count(self: *const Self) usize {
        return self.entries.count();
    }
};

test "asset cache basic" {
    var cache = AssetCache.init(std.testing.allocator);
    defer cache.deinit();

    const id1 = try cache.load(.image, "assets/textures/wall.png");
    const id2 = try cache.load(.image, "assets/textures/wall.png");
    const id3 = try cache.load(.mesh, "assets/meshes/cube.obj");

    try std.testing.expectEqual(id1, id2);
    try std.testing.expect(id1 != id3);
    try std.testing.expectEqual(@as(usize, 2), cache.count());
}
