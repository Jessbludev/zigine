// src/core/string.zig - Minimal string utilities (no external deps)

const std = @import("std");

// BIG O (hot en carga de assets, no por frame):
//   Interner.intern  : O(L) esperado con L = bytes de la clave — hash + 1 dupe si es nueva.
//   Interner.lookup  : O(1) — indexado por id en storage.
//   String.*         : O(L) con L = bytes — dupe/format/eql.


/// Owned heap string (refcounted via std.heap for simplicity).
pub const String = struct {
    bytes: []u8,
    backing: std.mem.Allocator,

    const Self = @This();

    pub fn fromSlice(allocator: std.mem.Allocator, s: []const u8) !Self {
        const bytes = try allocator.dupe(u8, s);
        return .{ .bytes = bytes, .backing = allocator };
    }

    pub fn fromFmt(allocator: std.mem.Allocator, comptime fmt: []const u8, args: anytype) !Self {
        const bytes = try std.fmt.allocPrint(allocator, fmt, args);
        return .{ .bytes = bytes, .backing = allocator };
    }

    pub fn deinit(self: Self) void {
        self.backing.free(self.bytes);
    }

    pub fn slice(self: Self) []const u8 {
        return self.bytes;
    }

    pub fn len(self: Self) usize {
        return self.bytes.len;
    }

    pub fn eql(self: Self, other: Self) bool {
        return std.mem.eql(u8, self.bytes, other.bytes);
    }

    pub fn eqlStr(self: Self, other: []const u8) bool {
        return std.mem.eql(u8, self.bytes, other);
    }
};

/// String interner for fast O(1) string identity (used for asset keys).
pub const Interner = struct {
    map: std.StringHashMap(usize),
    storage: std.ArrayList([]u8),
    backing: std.mem.Allocator,

    const Self = @This();

    // O(1) — init de 2 listas vacías.
    pub fn init(allocator: std.mem.Allocator) Self {
        return .{
            .map = std.StringHashMap(usize).init(allocator),
            .storage = .empty,
            .backing = allocator,
        };
    }

    // O(K) con K = claves internadas — 1 free por clave.
    pub fn deinit(self: *Self) void {
        for (self.storage.items) |s| self.backing.free(s);
        self.map.deinit();
        self.storage.deinit(self.backing);
    }

    /// Returns the stable id for `s`, interning if first seen.
    // O(L) esperado con L = bytes de la clave — hash + 1 dupe solo si es nueva.
    pub fn intern(self: *Self, s: []const u8) !usize {
        if (self.map.get(s)) |id| return id;
        const owned = try self.backing.dupe(u8, s);
        const id = self.storage.items.len;
        try self.storage.append(self.backing, owned);
        try self.map.put(owned, id);
        return id;
    }

    // O(1) — indexado por id en storage.
    pub fn lookup(self: *Self, id: usize) ?[]const u8 {
        if (id >= self.storage.items.len) return null;
        return self.storage.items[id];
    }
};

test "string basic" {
    var s = try String.fromSlice(std.testing.allocator, "hello");
    defer s.deinit();
    try std.testing.expectEqualStrings("hello", s.slice());
    try std.testing.expect(s.eqlStr("hello"));
}

test "interner dedup" {
    var ii = Interner.init(std.testing.allocator);
    defer ii.deinit();
    const a = try ii.intern("foo");
    const b = try ii.intern("foo");
    const c = try ii.intern("bar");
    try std.testing.expectEqual(a, b);
    try std.testing.expect(a != c);
}
