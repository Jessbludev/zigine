//! Lector HMF1 para el motor. El archivo es entrada no confiable.
//! Zig 0.17.1. Solo little-endian.
const std = @import("std");
const builtin = @import("builtin");
const zstd = std.compress.zstd;
const Allocator = std.mem.Allocator;
const Blake3 = std.crypto.hash.Blake3;

comptime {
    if (builtin.cpu.arch.endian() != .little) @compileError("HMF1 requiere little-endian");
}

const header_len = 64;
const entry_len = 32;
const max_chunks = 4096;
const max_raw = 256 << 20;
const max_total = 1 << 30;

pub const Error = error{ NotHmf, BadVersion, BadHash, Corrupt, TooLarge } || Allocator.Error;

pub const Vertex = extern struct {
    pos: [4]i16,
    normal: [2]i8,
    tangent: [2]i8,
    uv: [2]u16,
    joints: [4]u8,
    weights: [4]u8,
};

pub const Material = extern struct {
    base_color: [4]f32,
    metallic: f32,
    roughness: f32,
    emissive: [3]f32,
    alpha_cutoff: f32,
    /// base, MR, normal, AO, emissive. maxInt(u32) = ninguna.
    textures: [5]u32,
    alpha_mode: u8,
    double_sided: u8,
    unlit: u8,
    _pad: u8,
};

pub const Delta = extern struct {
    vertex: u32 align(1),
    pos: [3]i16 align(1),
    normal: [3]i8,
    _pad: u8,
};

comptime {
    std.debug.assert(@sizeOf(Vertex) == 24);
    std.debug.assert(@sizeOf(Material) == 64);
    std.debug.assert(@sizeOf(Delta) == 14);
}

pub const Bone = struct {
    /// -1 = raíz; siempre menor que el índice propio.
    parent: i32,
    inverse_bind: [16]f32,
    translation: [3]f32,
    rotation: [4]f32,
    scale: [3]f32,
    name: []const u8,
};

pub const Morph = struct { name: []const u8, scale: f32, deltas: []const Delta };

pub const Indices = union(enum) { u16: []const u16, u32: []const u32 };

pub const Mesh = struct {
    group: u16,
    material: ?u32,
    center: [3]f32,
    half_extent: [3]f32,
    uv_min: [2]f32,
    uv_size: [2]f32,
    /// Listos para subir a GPU sin transformar.
    vertices: []const Vertex,
    indices: Indices,
    morphs: []const Morph = &.{},
    /// RGBA8 lineal, uno por vértice; vacío si el mesh no trae color (chunk COLR v1).
    colors: []const [4]u8 = &.{},
};

pub const Texture = struct { format: enum(u16) { png = 1, jpeg = 2, ktx2 = 3 }, bytes: []const u8 };

pub const Track = struct {
    bone: u8,
    path: enum(u8) { translation, rotation, scale },
    step: bool,
    times: []const f32,
    /// xyz o cuaternión xyzw.
    values: []const [4]f32,
};

pub const Animation = struct { name: []const u8, duration: f32, tracks: []const Track };

/// Escribe sobre `pose`, que debe empezar como copia de `Asset.bones`.
pub fn sample(anim: Animation, time: f32, pose: []Bone) void {
    for (anim.tracks) |t| {
        var i: usize = 0;
        while (i + 1 < t.times.len and t.times[i + 1] <= time) i += 1;
        const j = @min(i + 1, t.times.len - 1);
        const span = t.times[j] - t.times[i];
        const f: f32 = if (t.step or span <= 0) 0 else std.math.clamp((time - t.times[i]) / span, 0, 1);
        const a = t.values[i];
        var b = t.values[j];
        if (t.path == .rotation and a[0] * b[0] + a[1] * b[1] + a[2] * b[2] + a[3] * b[3] < 0) {
            for (&b) |*v| v.* = -v.*;
        }
        var v: [4]f32 = undefined;
        for (&v, a, b) |*o, x, y| o.* = x + (y - x) * f;
        const bone = &pose[t.bone];
        switch (t.path) {
            .translation => bone.translation = v[0..3].*,
            .scale => bone.scale = v[0..3].*,
            .rotation => {
                const n = @sqrt(v[0] * v[0] + v[1] * v[1] + v[2] * v[2] + v[3] * v[3]);
                for (&v) |*x| x.* /= n;
                bone.rotation = v;
            },
        }
    }
}

fn parseAnimation(a: Allocator, data: []const u8, bone_count: usize) Error!Animation {
    var c: Cursor = .{ .data = data };
    var anim: Animation = undefined;
    anim.name = try c.text();
    anim.duration = try c.float();
    const n = try c.int(u32);
    if (n > 1024) return error.TooLarge;
    const tracks = try a.alloc(Track, n);
    for (tracks) |*t| {
        t.bone = try c.int(u8);
        const path = try c.int(u8);
        t.step = try c.int(u8) == 1;
        _ = try c.int(u8);
        const keys: usize = try c.int(u32);
        if (t.bone >= bone_count or path > 2 or keys == 0 or keys > 1 << 20) return error.Corrupt;
        t.path = @fromBackingInt(@intCast(path));
        const times = try a.alloc(f32, keys);
        for (times) |*x| x.* = try c.float();
        const values = try a.alloc([4]f32, keys);
        for (values) |*v| {
            v.* = .{ 0, 0, 0, 0 };
            if (path == 1) {
                for (v) |*x| x.* = @as(f32, @floatFromInt(try c.int(i16))) / 32767;
            } else {
                v[0..3].* = try c.floats(3);
            }
        }
        t.times = times;
        t.values = values;
    }
    anim.tracks = tracks;
    return anim;
}

pub const Asset = struct {
    arena: std.heap.ArenaAllocator,
    bones: []const Bone = &.{},
    meshes: []const Mesh = &.{},
    materials: []const Material = &.{},
    textures: []const Texture = &.{},
    group_names: []const []const u8 = &.{},
    animations: []const Animation = &.{},

    pub fn deinit(self: *Asset) void {
        self.arena.deinit();
    }
};

const Cursor = struct {
    data: []const u8,

    fn take(c: *Cursor, n: usize) Error![]const u8 {
        if (n > c.data.len) return error.Corrupt;
        defer c.data = c.data[n..];
        return c.data[0..n];
    }
    fn int(c: *Cursor, comptime T: type) Error!T {
        return std.mem.readInt(T, (try c.take(@sizeOf(T)))[0..@sizeOf(T)], .little);
    }
    fn float(c: *Cursor) Error!f32 {
        return @bitCast(try c.int(u32));
    }
    fn floats(c: *Cursor, comptime n: usize) Error![n]f32 {
        var out: [n]f32 = undefined;
        for (&out) |*v| v.* = try c.float();
        return out;
    }
    fn text(c: *Cursor) Error![]const u8 {
        return c.take(try c.int(u16));
    }
};

/// Copia todo a un arena propio: `file` puede liberarse al volver.
pub fn load(gpa: Allocator, file: []const u8) Error!Asset {
    if (file.len < header_len or !std.mem.eql(u8, file[0..4], "HMF1")) return error.NotHmf;
    var h: Cursor = .{ .data = file[4..header_len] };
    if (try h.int(u16) != 1) return error.BadVersion;
    _ = try h.int(u16);
    const count: usize = try h.int(u32);
    if (try h.int(u32) != header_len) return error.Corrupt;
    if (try h.int(u64) != file.len) return error.Corrupt;
    var digest: [32]u8 = undefined;
    Blake3.hash(file[header_len..], &digest, .{});
    if (!std.mem.eql(u8, &digest, file[32..64])) return error.BadHash;
    if (count > max_chunks or header_len + count * entry_len > file.len) return error.Corrupt;

    var asset: Asset = .{ .arena = .init(gpa) };
    errdefer asset.arena.deinit();
    const a = asset.arena.allocator();
    const window = try gpa.alloc(u8, zstd.default_window_len + zstd.block_size_max);
    defer gpa.free(window);

    var meshes: std.ArrayList(Mesh) = .empty;
    var textures: std.ArrayList(Texture) = .empty;
    var total: u64 = 0;
    var animations: std.ArrayList(Animation) = .empty;
    var last_was_mesh = false;
    for (0..count) |i| {
        var e: Cursor = .{ .data = file[header_len + i * entry_len ..][0..entry_len] };
        const id = try e.take(4);
        const codec = try e.int(u16);
        const flags = try e.int(u16);
        const off = try e.int(u64);
        const len = try e.int(u64);
        const raw = try e.int(u64);
        if (raw > max_raw) return error.TooLarge;
        total += raw;
        if (total > max_total) return error.TooLarge;
        if (off < header_len + count * entry_len or off > file.len or len > file.len - off) return error.Corrupt;
        const src = file[@intCast(off)..][0..@intCast(len)];
        const data = try a.alignedAlloc(u8, .@"16", @intCast(raw));
        switch (codec) {
            0 => {
                if (src.len != data.len) return error.Corrupt;
                @memcpy(data, src);
            },
            1 => {
                var in: std.Io.Reader = .fixed(src);
                var d: zstd.Decompress = .init(&in, window, .{});
                d.reader.readSliceAll(data) catch return error.Corrupt;
                var extra: [1]u8 = undefined;
                const more = d.reader.readSliceShort(&extra) catch return error.Corrupt;
                if (more != 0) return error.Corrupt;
            },
            else => return error.Corrupt,
        }
        const is = struct {
            fn eq(x: []const u8, y: *const [4]u8) bool {
                return std.mem.eql(u8, x, y);
            }
        }.eq;
        if (is(id, "SKEL")) {
            asset.bones = try parseSkeleton(a, data);
        } else if (is(id, "MESH")) {
            var m = try parseMesh(data);
            m.group = flags;
            try meshes.append(a, m);
        } else if (is(id, "MORF")) {
            if (!last_was_mesh) return error.Corrupt;
            const m = &meshes.items[meshes.items.len - 1];
            m.morphs = try parseMorphs(a, data, m.vertices.len);
        } else if (is(id, "COLR")) {
            if (meshes.items.len == 0 or flags != 1) return error.Corrupt;
            const m = &meshes.items[meshes.items.len - 1];
            if (m.colors.len != 0 or data.len != m.vertices.len * 4) return error.Corrupt;
            m.colors = @as([*]const [4]u8, @ptrCast(data.ptr))[0..m.vertices.len];
        } else if (is(id, "MAT ")) {
            if (data.len % 64 != 0) return error.Corrupt;
            asset.materials = @as([*]const Material, @ptrCast(data.ptr))[0 .. data.len / 64];
        } else if (is(id, "TEX ")) {
            if (flags < 1 or flags > 3) return error.Corrupt;
            try textures.append(a, .{ .format = @fromBackingInt(@intCast(flags)), .bytes = data });
        } else if (is(id, "ANIM")) {
            try animations.append(a, try parseAnimation(a, data, asset.bones.len));
        } else if (is(id, "GRUP")) {
            var c: Cursor = .{ .data = data };
            var names: std.ArrayList([]const u8) = .empty;
            while (c.data.len > 0) try names.append(a, try c.text());
            asset.group_names = names.items;
        }
        last_was_mesh = is(id, "MESH");
    }
    asset.meshes = meshes.items;
    asset.animations = animations.items;
    asset.textures = textures.items;
    try validate(&asset);
    return asset;
}

/// Referencias cruzadas: el motor puede indexar sin volver a comprobar.
fn validate(asset: *const Asset) Error!void {
    for (asset.materials) |m| {
        for (m.textures) |t| if (t != std.math.maxInt(u32) and t >= asset.textures.len) return error.Corrupt;
    }
    for (asset.meshes) |m| {
        if (m.material) |i| if (i >= asset.materials.len) return error.Corrupt;
        if (asset.bones.len == 0) continue;
        for (m.vertices) |v| {
            for (v.joints) |j| if (j >= asset.bones.len) return error.Corrupt;
        }
    }
}

fn parseSkeleton(a: Allocator, data: []const u8) Error![]const Bone {
    var c: Cursor = .{ .data = data };
    const n = try c.int(u32);
    if (n > 256) return error.TooLarge;
    const bones = try a.alloc(Bone, n);
    for (bones, 0..) |*b, i| {
        b.parent = try c.int(i32);
        if (b.parent < -1 or b.parent >= @as(i32, @intCast(i))) return error.Corrupt;
        b.inverse_bind = try c.floats(16);
        b.translation = try c.floats(3);
        b.rotation = try c.floats(4);
        b.scale = try c.floats(3);
        b.name = try c.text();
    }
    return bones;
}

fn parseMesh(data: []align(16) const u8) Error!Mesh {
    var c: Cursor = .{ .data = data };
    const vc: usize = try c.int(u32);
    const ic: usize = try c.int(u32);
    const material = try c.int(u32);
    const isize_ = try c.int(u32);
    var m: Mesh = undefined;
    m.group = 0;
    m.morphs = &.{};
    m.colors = &.{};
    m.material = if (material == std.math.maxInt(u32)) null else material;
    m.center = try c.floats(3);
    m.half_extent = try c.floats(3);
    m.uv_min = try c.floats(2);
    m.uv_size = try c.floats(2);
    _ = try c.take(8);
    if (vc > max_raw / 24 or ic > max_raw / 4 or ic % 3 != 0) return error.Corrupt;
    const vb = try c.take(vc * 24);
    m.vertices = @as([*]const Vertex, @ptrCast(@alignCast(vb.ptr)))[0..vc];
    switch (isize_) {
        2 => {
            const ib = try c.take(ic * 2);
            const s = @as([*]const u16, @ptrCast(@alignCast(ib.ptr)))[0..ic];
            for (s) |i| if (i >= vc) return error.Corrupt;
            m.indices = .{ .u16 = s };
        },
        4 => {
            const ib = try c.take(ic * 4);
            const s = @as([*]const u32, @ptrCast(@alignCast(ib.ptr)))[0..ic];
            for (s) |i| if (i >= vc) return error.Corrupt;
            m.indices = .{ .u32 = s };
        },
        else => return error.Corrupt,
    }
    return m;
}

fn parseMorphs(a: Allocator, data: []const u8, vertex_count: usize) Error![]const Morph {
    var c: Cursor = .{ .data = data };
    const n = try c.int(u32);
    if (n > 1024) return error.TooLarge;
    const out = try a.alloc(Morph, n);
    for (out) |*m| {
        m.name = try c.text();
        const count: usize = try c.int(u32);
        m.scale = try c.float();
        if (count > vertex_count) return error.Corrupt;
        const bytes = try c.take(count * 14);
        m.deltas = @as([*]const Delta, @ptrCast(bytes.ptr))[0..count];
        for (m.deltas) |d| if (d.vertex >= vertex_count) return error.Corrupt;
    }
    return out;
}

/// Matrices column-major.
pub const Mat4 = [16]f32;

fn mul(a: Mat4, b: Mat4) Mat4 {
    var o: Mat4 = undefined;
    for (0..4) |c| {
        for (0..4) |r| {
            o[c * 4 + r] = a[r] * b[c * 4] + a[4 + r] * b[c * 4 + 1] + a[8 + r] * b[c * 4 + 2] + a[12 + r] * b[c * 4 + 3];
        }
    }
    return o;
}

fn trs(b: Bone) Mat4 {
    const x, const y, const z, const w = b.rotation;
    const sx, const sy, const sz = b.scale;
    const t = b.translation;
    return .{
        (1 - 2 * (y * y + z * z)) * sx, 2 * (x * y + z * w) * sx,       2 * (x * z - y * w) * sx,       0,
        2 * (x * y - z * w) * sy,       (1 - 2 * (x * x + z * z)) * sy, 2 * (y * z + x * w) * sy,       0,
        2 * (x * z + y * w) * sz,       2 * (y * z - x * w) * sz,       (1 - 2 * (x * x + y * y)) * sz, 0,
        t[0],                           t[1],                           t[2],                           1,
    };
}

/// Paleta de skinning (world * inverse_bind). `bones` puede venir ya posado.
pub fn skinMatrices(bones: []const Bone, world: []Mat4, palette: []Mat4) void {
    for (bones, 0..) |b, i| {
        world[i] = if (b.parent < 0) trs(b) else mul(world[@intCast(b.parent)], trs(b));
        palette[i] = mul(world[i], b.inverse_bind);
    }
}

const fixture = @embedFile("testdata/RiggedFigure.hmf");

test "carga y la paleta en pose base es rígida" {
    var asset = try load(std.testing.allocator, fixture);
    defer asset.deinit();
    try std.testing.expect(asset.meshes.len == 1 and asset.bones.len > 0);
    var world: [256]Mat4 = undefined;
    var palette: [256]Mat4 = undefined;
    skinMatrices(asset.bones, &world, &palette);
    // No siempre es identidad (glTF lo permite), pero sí una rotación sin escala aquí.
    for (palette[0..asset.bones.len]) |m| {
        for (0..3) |c| {
            const len = m[c * 4] * m[c * 4] + m[c * 4 + 1] * m[c * 4 + 1] + m[c * 4 + 2] * m[c * 4 + 2];
            try std.testing.expectApproxEqAbs(@as(f32, 1), len, 1e-3);
        }
    }
}

test "rechaza truncado y alterado" {
    const gpa = std.testing.allocator;
    try std.testing.expectError(error.Corrupt, load(gpa, fixture[0 .. fixture.len - 1]));
    var bad = fixture.*;
    bad[bad.len - 1] ^= 1;
    try std.testing.expectError(error.BadHash, load(gpa, &bad));
}

test "mutaciones con hash válido nunca provocan pánico" {
    var prng = std.Random.DefaultPrng.init(1);
    const r = prng.random();
    for (0..3000) |_| {
        var bad = fixture.*;
        for (0..r.intRangeAtMost(usize, 1, 4)) |_| {
            bad[r.intRangeLessThan(usize, header_len, bad.len)] = r.int(u8);
        }
        Blake3.hash(bad[header_len..], bad[32..64], .{});
        var asset = load(std.testing.allocator, &bad) catch continue;
        asset.deinit();
    }
}

test "la animación mueve la pose" {
    var asset = try load(std.testing.allocator, fixture);
    defer asset.deinit();
    const anim = asset.animations[0];
    var a: [256]Bone = undefined;
    var b: [256]Bone = undefined;
    const n = asset.bones.len;
    @memcpy(a[0..n], asset.bones);
    @memcpy(b[0..n], asset.bones);
    sample(anim, 0, a[0..n]);
    sample(anim, anim.duration / 2, b[0..n]);
    var moved = false;
    for (a[0..n], b[0..n]) |x, y| {
        for (x.rotation, y.rotation) |p, q| moved = moved or @abs(p - q) > 1e-3;
    }
    try std.testing.expect(moved);
}

test "el pelo trae cabeza y color por vértice (COLR v1)" {
    var asset = try load(std.testing.allocator, @embedFile("testdata/Hair.hmf"));
    defer asset.deinit();
    try std.testing.expect(asset.bones.len > 0);
    var colored: usize = 0;
    for (asset.meshes) |m| {
        if (m.colors.len == 0) continue;
        try std.testing.expectEqual(m.vertices.len, m.colors.len);
        colored += 1;
    }
    try std.testing.expect(colored > 0);
}
