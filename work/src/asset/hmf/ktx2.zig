//! Transcodifica las texturas KTX2 de un HMF al formato de la GPU.
const std = @import("std");

pub const Format = enum(u32) {
    bc7 = 6,
    astc4x4 = 10,
    rgba8 = 13,
};

pub const Level = struct { width: u32, height: u32, levels: u32 };

extern fn hmf_ktx2_level(data: [*]const u8, len: u32, level: u32, w: *u32, h: *u32, levels: *u32) c_int;
extern fn hmf_ktx2_transcode(data: [*]const u8, len: u32, level: u32, format: u32, out: [*]u8, units: u32) c_int;

pub fn info(ktx: []const u8, level: u32) error{BadTexture}!Level {
    var l: Level = undefined;
    const len = std.math.cast(u32, ktx.len) orelse return error.BadTexture;
    if (hmf_ktx2_level(ktx.ptr, len, level, &l.width, &l.height, &l.levels) == 0) return error.BadTexture;
    if (l.width == 0 or l.height == 0 or l.width > 16384 or l.height > 16384) return error.BadTexture;
    return l;
}

/// El llamador libera el resultado.
pub fn transcode(gpa: std.mem.Allocator, ktx: []const u8, level: u32, format: Format) ![]u8 {
    const l = try info(ktx, level);
    const units: u32 = switch (format) {
        .rgba8 => l.width * l.height,
        else => ((l.width + 3) / 4) * ((l.height + 3) / 4),
    };
    const out = try gpa.alloc(u8, @as(usize, units) * @as(usize, if (format == .rgba8) 4 else 16));
    errdefer gpa.free(out);
    if (hmf_ktx2_transcode(ktx.ptr, @intCast(ktx.len), level, @backingInt(format), out.ptr, units) == 0) return error.BadTexture;
    return out;
}

test "transcodifica todos los niveles" {
    inline for (.{ "testdata/etc1s.ktx2", "testdata/uastc.ktx2" }) |name| {
        const data = @embedFile(name);
        const n = (try info(data, 0)).levels;
        try std.testing.expectEqual(5, n);
        for (0..n) |i| for ([_]Format{ .bc7, .astc4x4, .rgba8 }) |f| {
            std.testing.allocator.free(try transcode(std.testing.allocator, data, @intCast(i), f));
        };
    }
    try std.testing.expectError(error.BadTexture, info("no es ktx2", 0));
}
