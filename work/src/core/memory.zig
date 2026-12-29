// src/core/memory.zig - Scoped allocators + arena helpers (minimal optimization)

const std = @import("std");
const Allocator = std.mem.Allocator;
const Alignment = std.mem.Alignment;

// BIG O por frame:
//   ScopedAllocator alloc/free : O(1) — 1 rawAlloc/rawFree + 1 contador.
//   FrameAllocator (arena)     : O(1) bump; reset O(1) (retain_capacity).
//   PoolAllocator acquire      : O(C) con C = capacidad — escaneo lineal de hueco
//                                libre; release O(1) (@fieldParentPtr).


/// A scope-bound allocator that asserts all allocations are freed before
/// exit. Useful for tight game loops where you want zero leaks per frame.
pub const ScopedAllocator = struct {
    backing: Allocator,
    parent: ?*ScopedAllocator = null,
    alive: usize = 0,

    const Self = @This();

    pub fn init(backing: Allocator) Self {
        return .{ .backing = backing };
    }

    pub fn allocator(self: *Self) Allocator {
        return .{
            .ptr = self,
            .vtable = &vtable,
        };
    }

    pub fn deinit(self: *Self) void {
        std.debug.assert(self.alive == 0);
    }

    const vtable: Allocator.VTable = .{
        .alloc = &allocImpl,
        .resize = &resizeImpl,
        .remap = &remapImpl,
        .free = &freeImpl,
    };

    fn allocImpl(ctx: *anyopaque, len: usize, alignment: Alignment, ra: usize) ?[*]u8 {
        const self: *Self = @ptrCast(@alignCast(ctx));
        const p = self.backing.rawAlloc(len, alignment, ra);
        if (p != null) self.alive += 1;
        return p;
    }

    fn resizeImpl(ctx: *anyopaque, buf: []u8, alignment: Alignment, new_len: usize, ra: usize) bool {
        const self: *Self = @ptrCast(@alignCast(ctx));
        return self.backing.rawResize(buf, alignment, new_len, ra);
    }

    fn remapImpl(ctx: *anyopaque, buf: []u8, alignment: Alignment, new_len: usize, ra: usize) ?[*]u8 {
        const self: *Self = @ptrCast(@alignCast(ctx));
        return self.backing.rawRemap(buf, alignment, new_len, ra);
    }

    fn freeImpl(ctx: *anyopaque, buf: []u8, alignment: Alignment, ra: usize) void {
        const self: *Self = @ptrCast(@alignCast(ctx));
        self.backing.rawFree(buf, alignment, ra);
        if (self.alive > 0) self.alive -= 1;
    }
};

/// Frame allocator: bump-style, freed at end of frame. Zero per-alloc overhead.
pub const FrameAllocator = struct {
    arena: std.heap.ArenaAllocator,

    const Self = @This();

    pub fn init(child: Allocator) Self {
        return .{ .arena = std.heap.ArenaAllocator.init(child) };
    }

    pub fn allocator(self: *Self) Allocator {
        return self.arena.allocator();
    }

    /// Reset for the next frame; all prior allocations are invalid.
    pub fn reset(self: *Self) void {
        _ = self.arena.reset(.retain_capacity);
    }

    pub fn deinit(self: *Self) void {
        self.arena.deinit();
    }
};

/// Pool allocator for fixed-size chunks. O(1) alloc/free, no fragmentation.
pub fn PoolAllocator(comptime T: type) type {
    return struct {
        chunks: []Chunk,
        backing: Allocator,

        const Self = @This();
        const Chunk = struct {
            data: T,
            in_use: bool = false,
        };

        pub fn init(backing: Allocator, capacity: usize) !Self {
            const chunks = try backing.alloc(Chunk, capacity);
            return .{ .chunks = chunks, .backing = backing };
        }

        pub fn deinit(self: *Self) void {
            self.backing.free(self.chunks);
        }

        // O(C) con C = capacidad — escaneo lineal de chunk libre.
        pub fn acquire(self: *Self) ?*T {
            for (self.chunks) |*c| {
                if (!c.in_use) {
                    c.in_use = true;
                    return &c.data;
                }
            }
            return null;
        }

        pub fn release(_: *Self, item: *T) void {
            const chunk: *Chunk = @fieldParentPtr("data", item);
            chunk.in_use = false;
        }
    };
}

test "scoped allocator tracks allocations" {
    var scoped = ScopedAllocator.init(std.testing.allocator);
    defer scoped.deinit();
    const a = scoped.allocator();

    const slice = try a.alloc(u32, 4);
    a.free(slice);
}

test "frame allocator reset" {
    var fa = FrameAllocator.init(std.testing.allocator);
    defer fa.deinit();
    const a = fa.allocator();

    _ = try a.alloc(u32, 100);
    fa.reset();
}

test "pool allocator acquire/release" {
    var pool = try PoolAllocator(u64).init(std.testing.allocator, 2);
    defer pool.deinit();

    const a = pool.acquire() orelse unreachable;
    _ = pool.acquire() orelse unreachable;
    const c = pool.acquire();
    try std.testing.expect(c == null);
    pool.release(a);
    const d = pool.acquire();
    try std.testing.expect(d != null);
}
