// src/scene/scene.zig - Scene graph container
//
// BIG O por frame:
//   node(id)   : O(N) con N = nodos vivos — búsqueda lineal por id.
//                Ver DEBT: índice id→slot si N supera ~10³ por frame.
//   createNode : O(N) con parent — busca el padre por escaneo lineal (cold-ish).
//   count      : O(1).
//
const std = @import("std");
const node_mod = @import("node.zig");
const Transform = @import("../math/transform.zig").Transform;

pub const Scene = struct {
    allocator: std.mem.Allocator,
    nodes: std.ArrayList(node_mod.Node),
    next_id: node_mod.NodeId = 1,
    root: node_mod.NodeId = 0,

    const Self = @This();

    // O(1) — 1 init de listas vacías.
    pub fn init(allocator: std.mem.Allocator) Self {
        return .{ .allocator = allocator, .nodes = .empty };
    }

    // O(N) con N = nodos — 1 free por nodo + 1 free de la lista.
    pub fn deinit(self: *Self) void {
        for (self.nodes.items) |*n| n.deinit(self.allocator);
        self.nodes.deinit(self.allocator);
    }

    // O(N) con parent — escaneo lineal del padre; O(1) si parent = null.
    pub fn createNode(self: *Self, name: []const u8, parent: ?node_mod.NodeId) !node_mod.NodeId {
        const id = self.next_id;
        self.next_id += 1;
        var node_inst = node_mod.Node.init(self.allocator, id, name);
        node_inst.parent = parent;
        try self.nodes.append(self.allocator, node_inst);

        if (parent) |p| {
            for (self.nodes.items) |*n| {
                if (n.id == p) {
                    try n.addChild(self.allocator, id);
                    break;
                }
            }
        } else if (self.root == 0) {
            self.root = id;
        }
        return id;
    }

    // O(N) con N = nodos vivos — búsqueda lineal por id (hot path por frame).
    pub fn node(self: *Self, id: node_mod.NodeId) ?*node_mod.Node {
        for (self.nodes.items) |*n| {
            if (n.id == id) return n;
        }
        return null;
    }

    // O(1) — 1 load de len.
    pub fn count(self: *const Self) usize {
        return self.nodes.items.len;
    }
};

test "scene create node" {
    var s = Scene.init(std.testing.allocator);
    defer s.deinit();

    const root = try s.createNode("root", null);
    const child1 = try s.createNode("child1", root);
    _ = try s.createNode("child2", root);

    try std.testing.expectEqual(@as(usize, 3), s.count());
    try std.testing.expectEqual(root, s.root);

    const r = s.node(root).?;
    try std.testing.expectEqual(@as(usize, 2), r.children.items.len);
    try std.testing.expectEqual(child1, r.children.items[0]);
}
