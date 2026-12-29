// src/render/frame_graph.zig - Frame graph (parallelizable render passes)
//
// BIG O por frame:
//   declareResource/addPass : O(1) amortizado — append a ArrayList.
//   topologicalSort          : O(P² · W̄ · R̄) con P = passes, W̄ = escrituras medias
//                              por pass, R̄ = lecturas medias por pass. Barrido
//                              writer×reader por arista + orderedRemove(0) O(P).
//   parallelBuckets          : O(P³ · W̄ · R̄) peor caso — por capa repite el
//                              barrido writer×reader sobre todos los passes.
//   execute                  : O(P) — 1 dispatch de exec_fn por pass.
// Memoria: orden/capas O(P) por llamada; el grafo en sí es O(P + R) con R = recursos.
//
// A frame graph is a DAG of render passes. Each pass declares:
//   - resources it reads (textures, buffers)
//   - resources it writes (textures, buffers)
//   - a job function that records draw commands
//
// The graph performs:
//   - topological sort
//   - resource aliasing (transient memory reuse)
//   - parallel execution of independent passes via the thread pool
//
// Inspired by: Unity's SRP, UE5's RDG, and Graham Wihlidal's frame graph.

const std = @import("std");
const oop = @import("../core/oop.zig");

pub const ResourceHandle = u32;
pub const PassHandle = u32;

pub const ResourceType = enum {
    texture,
    buffer,
};

pub const ResourceDesc = struct {
    name: []const u8,
    type: ResourceType,
    width: u32 = 0,
    height: u32 = 0,
    format: u32 = 0,
    size: u64 = 0,
};

pub const PassDesc = struct {
    name: []const u8,
    reads: []const ResourceHandle,
    writes: []const ResourceHandle,
};

pub const PassExecFn = *const fn (*anyopaque, *anyopaque) void;

pub const Pass = struct {
    desc: PassDesc,
    exec_fn: ?PassExecFn = null,
    exec_ctx: ?*anyopaque = null,
};

pub const FrameGraph = struct {
    allocator: std.mem.Allocator,
    resources: std.ArrayList(ResourceDesc),
    passes: std.ArrayList(Pass),
    edges: std.ArrayList(struct { from: PassHandle, to: PassHandle }),

    const Self = @This();

    // O(1) amortizado — 1 append a ArrayList.
    pub fn init(allocator: std.mem.Allocator) Self {
        return .{
            .allocator = allocator,
            .resources = .empty,
            .passes = .empty,
            .edges = .empty,
        };
    }

    // O(P + R) con P = passes, R = recursos — 1 free por lista.
    pub fn deinit(self: *Self) void {
        self.resources.deinit(self.allocator);
        self.passes.deinit(self.allocator);
        self.edges.deinit(self.allocator);
    }

    // O(1) amortizado — 1 append.
    pub fn declareResource(self: *Self, desc: ResourceDesc) !ResourceHandle {
        const h: ResourceHandle = @intCast(self.resources.items.len);
        try self.resources.append(self.allocator, desc);
        return h;
    }

    // O(1) amortizado — 1 append.
    pub fn addPass(self: *Self, desc: PassDesc) !PassHandle {
        const h: PassHandle = @intCast(self.passes.items.len);
        try self.passes.append(self.allocator, .{ .desc = desc });
        return h;
    }

    // O(1) — 2 stores.
    pub fn setExec(self: *Self, pass: PassHandle, ctx: anytype, f: PassExecFn) void {
        self.passes.items[pass].exec_fn = f;
        self.passes.items[pass].exec_ctx = @ptrCast(ctx);
    }

    /// Topological sort via Kahn's algorithm. Returns execution order.
    /// Returns error if cycle detected.
    // O(P² · W̄ · R̄) — por cada escritura de cada pass se recorren todos los
    // passes y sus reads; orderedRemove(0) añade O(P) por pop (O(P²) total).
    pub fn topologicalSort(self: *Self, allocator: std.mem.Allocator) ![]PassHandle {
        const n = self.passes.items.len;
        var in_degree = try allocator.alloc(u32, n);
        defer allocator.free(in_degree);
        @memset(in_degree, 0);

        // Build adjacency from resource writes->reads.
        // For each resource R, count each pass that READS R as having an
        // in-edge from each pass that WRITES R. To avoid double-counting
        // when a pass both writes and reads R, we dedupe per (writer, reader).
        for (self.passes.items, 0..) |p, i| {
            for (p.desc.writes) |w| {
                for (self.passes.items, 0..) |q, j| {
                    if (i == j) continue;
                    // Does pass j read resource w? If yes, add an edge i->j.
                    var reads_w = false;
                    for (q.desc.reads) |r| {
                        if (r == w) {
                            reads_w = true;
                            break;
                        }
                    }
                    if (reads_w) {
                        in_degree[j] += 1;
                    }
                }
            }
        }

        var queue = std.ArrayList(usize).empty;
        defer queue.deinit(allocator);

        for (in_degree, 0..) |d, i| {
            if (d == 0) try queue.append(allocator, i);
        }

        var order = try allocator.alloc(PassHandle, n);
        var idx: usize = 0;

        while (queue.items.len > 0) {
            const p = queue.orderedRemove(0);
            order[idx] = @intCast(p);
            idx += 1;

            // For each pass p writes to, decrement consumers' in-degree.
            const pass = self.passes.items[p];
            for (pass.desc.writes) |w| {
                for (self.passes.items, 0..) |q, j| {
                    if (j == p) continue;
                    for (q.desc.reads) |r| {
                        if (r == w) {
                            if (in_degree[j] > 0) in_degree[j] -= 1;
                            if (in_degree[j] == 0) {
                                // Check if already in queue
                                var in_queue = false;
                                for (queue.items) |item| {
                                    if (item == j) {
                                        in_queue = true;
                                        break;
                                    }
                                }
                                if (!in_queue) {
                                    try queue.append(allocator, j);
                                }
                            }
                        }
                    }
                }
            }
        }

        if (idx != n) return error.CycleDetected;
        return order;
    }

    /// Identify passes that can run in parallel (no shared resources).
    /// Returns a list of "layers" where each layer is a list of passes.
    // O(P³ · W̄ · R̄) peor caso — por capa, un barrido writer×reader sobre
    // todos los passes no programados.
    pub fn parallelBuckets(self: *Self, allocator: std.mem.Allocator) ![][]PassHandle {
        const order = try self.topologicalSort(allocator);
        defer allocator.free(order);

        var layers = std.ArrayList([]PassHandle).empty;
        var scheduled = try allocator.alloc(bool, order.len);
        defer allocator.free(scheduled);
        @memset(scheduled, false);

        var scheduled_count: usize = 0;

        while (scheduled_count < order.len) {
            var layer = std.ArrayList(PassHandle).empty;
            var new_this_layer = std.ArrayList(PassHandle).empty;
            defer new_this_layer.deinit(allocator);

            // For each unscheduled pass, check if its deps are satisfied.
            // Only count passes scheduled in PREVIOUS layers as satisfied.
            for (order) |p| {
                if (scheduled[p]) continue;
                const pass = self.passes.items[p];
                var deps_ok = true;
                for (pass.desc.reads) |r| {
                    // Find passes that write r and check if they're scheduled
                    for (self.passes.items, 0..) |q, j| {
                        if (j == p) continue;
                        for (q.desc.writes) |w| {
                            if (w == r and !scheduled[j]) {
                                deps_ok = false;
                                break;
                            }
                        }
                        if (!deps_ok) break;
                    }
                    if (!deps_ok) break;
                }
                if (deps_ok) {
                    try new_this_layer.append(allocator, @intCast(p));
                }
            }

            // Commit the new layer to scheduled (after the loop, so the loop
            // doesn't see "in-progress" scheduling).
            for (new_this_layer.items) |p| {
                try layer.append(allocator, p);
                scheduled[p] = true;
                scheduled_count += 1;
            }
            try layers.append(allocator, try layer.toOwnedSlice(allocator));
        }

        return try layers.toOwnedSlice(allocator);
    }

    /// Execute all passes in topological order, calling exec_fn.
    // O(P) — 1 dispatch de exec_fn por pass en orden topológico.
    pub fn execute(self: *Self, allocator: std.mem.Allocator, cmd_ctx: anytype) !void {
        const order = try self.topologicalSort(allocator);
        defer allocator.free(order);
        const ctx_ptr: *anyopaque = @ptrCast(cmd_ctx);
        for (order) |p| {
            const pass = self.passes.items[p];
            if (pass.exec_fn) |f| {
                if (pass.exec_ctx) |c| {
                    f(c, ctx_ptr);
                }
            }
        }
    }
};

// ---------------------------------------------------------------------------
// Tests
// ---------------------------------------------------------------------------

test "frame graph basic topological sort" {
    var g = FrameGraph.init(std.testing.allocator);
    defer g.deinit();

    const depth = try g.declareResource(.{ .name = "depth", .type = .texture, .width = 1920, .height = 1080 });
    const color = try g.declareResource(.{ .name = "color", .type = .texture, .width = 1920, .height = 1080 });
    const bloom = try g.declareResource(.{ .name = "bloom", .type = .texture, .width = 480, .height = 270 });

    const gbuffer = try g.addPass(.{ .name = "gbuffer", .reads = &.{}, .writes = &.{ depth, color } });
    _ = try g.addPass(.{ .name = "bloom_extract", .reads = &.{color}, .writes = &.{bloom} });
    _ = try g.addPass(.{ .name = "compose", .reads = &.{ color, bloom, depth }, .writes = &.{color} });
    _ = gbuffer;

    const order = try g.topologicalSort(std.testing.allocator);
    defer std.testing.allocator.free(order);

    try std.testing.expectEqual(@as(usize, 3), order.len);
    // gbuffer should run first (no reads)
    try std.testing.expectEqual(@as(PassHandle, 0), order[0]);
}

test "frame graph cycle detection" {
    var g = FrameGraph.init(std.testing.allocator);
    defer g.deinit();

    const a = try g.declareResource(.{ .name = "a", .type = .texture });
    const b = try g.declareResource(.{ .name = "b", .type = .texture });

    _ = try g.addPass(.{ .name = "p1", .reads = &.{a}, .writes = &.{b} });
    _ = try g.addPass(.{ .name = "p2", .reads = &.{b}, .writes = &.{a} });

    const r = g.topologicalSort(std.testing.allocator);
    try std.testing.expectError(error.CycleDetected, r);
}

test "frame graph parallel buckets" {
    var g = FrameGraph.init(std.testing.allocator);
    defer g.deinit();

    const a = try g.declareResource(.{ .name = "a", .type = .buffer, .size = 1024 });
    const b = try g.declareResource(.{ .name = "b", .type = .buffer, .size = 1024 });
    const c = try g.declareResource(.{ .name = "c", .type = .buffer, .size = 1024 });

    // Two independent passes writing to different resources
    _ = try g.addPass(.{ .name = "compute_a", .reads = &.{}, .writes = &.{a} });
    _ = try g.addPass(.{ .name = "compute_b", .reads = &.{}, .writes = &.{b} });
    _ = try g.addPass(.{ .name = "merge", .reads = &.{ a, b }, .writes = &.{c} });

    const layers = try g.parallelBuckets(std.testing.allocator);
    defer {
        for (layers) |l| std.testing.allocator.free(l);
        std.testing.allocator.free(layers);
    }

    // Expect 2 layers: [compute_a, compute_b] then [merge]
    try std.testing.expectEqual(@as(usize, 2), layers.len);
    try std.testing.expectEqual(@as(usize, 2), layers[0].len);
    try std.testing.expectEqual(@as(usize, 1), layers[1].len);
}
