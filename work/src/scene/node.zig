// src/scene/node.zig - Scene graph node

const std = @import("std");
const Transform = @import("../math/transform.zig").Transform;
const AABB = @import("../math/aabb.zig").AABB;
const oop = @import("../core/oop.zig");

pub const NodeId = u32;

pub const Node = struct {
    id: NodeId,
    name: []const u8 = "",
    local: Transform = .{},
    parent: ?NodeId = null,
    children: std.ArrayList(NodeId),
    visible: bool = true,
    local_bounds: AABB = AABB.empty,

    const Self = @This();

    // O(1) — init de lista vacía (el name NO se duplica: slice prestado).
    pub fn init(allocator: std.mem.Allocator, id: NodeId, name: []const u8) Self {
        _ = allocator;
        return .{
            .id = id,
            .name = name,
            .children = .empty,
        };
    }

    pub fn deinit(self: *Self, allocator: std.mem.Allocator) void {
        self.children.deinit(allocator);
    }

    pub fn addChild(self: *Self, allocator: std.mem.Allocator, child: NodeId) !void {
        try self.children.append(allocator, child);
    }

    // O(C) con C = hijos — escaneo lineal; O(1) si no está.
    pub fn removeChild(self: *Self, child: NodeId) void {
        var i: usize = 0;
        while (i < self.children.items.len) : (i += 1) {
            if (self.children.items[i] == child) {
                _ = self.children.orderedRemove(i);
                return;
            }
        }
    }
};

test "node init" {
    var n = Node.init(std.testing.allocator, 1, "root");
    defer n.deinit(std.testing.allocator);

    try n.addChild(std.testing.allocator, 2);
    try n.addChild(std.testing.allocator, 3);
    try std.testing.expectEqual(@as(usize, 2), n.children.items.len);

    n.removeChild(2);
    try std.testing.expectEqual(@as(usize, 1), n.children.items.len);
}
