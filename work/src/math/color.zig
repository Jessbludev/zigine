// src/math/color.zig - sRGB/linear color helpers

const std = @import("std");
const Vec4 = @import("vec.zig").Vec4;
const vec4 = @import("vec.zig").vec4;

pub const Color = Vec4;

pub const white = vec4(1, 1, 1, 1);
pub const black = vec4(0, 0, 0, 1);
pub const red = vec4(1, 0, 0, 1);
pub const green = vec4(0, 1, 0, 1);
pub const blue = vec4(0, 0, 1, 1);
pub const transparent = vec4(0, 0, 0, 0);

pub fn rgb(r: u8, g: u8, b: u8) Color {
    return vec4(
        @as(f32, r) / 255.0,
        @as(f32, g) / 255.0,
        @as(f32, b) / 255.0,
        1.0,
    );
}

pub fn rgba(r: u8, g: u8, b: u8, a: u8) Color {
    return vec4(
        @as(f32, r) / 255.0,
        @as(f32, g) / 255.0,
        @as(f32, b) / 255.0,
        @as(f32, a) / 255.0,
    );
}

pub fn fromHex(hex: u32) Color {
    return vec4(
        @as(f32, @floatFromInt((hex >> 16) & 0xff)) / 255.0,
        @as(f32, @floatFromInt((hex >> 8) & 0xff)) / 255.0,
        @as(f32, @floatFromInt(hex & 0xff)) / 255.0,
        1.0,
    );
}

/// sRGB to linear
pub fn srgbToLinear(c: Color) Color {
    const f = struct {
        fn convert(v: f32) f32 {
            if (v <= 0.04045) return v / 12.92;
            return std.math.pow(f32, (v + 0.055) / 1.055, 2.4);
        }
    };
    return vec4(f.convert(c[0]), f.convert(c[1]), f.convert(c[2]), c[3]);
}

/// Linear to sRGB
pub fn linearToSrgb(c: Color) Color {
    const f = struct {
        fn convert(v: f32) f32 {
            if (v <= 0.0031308) return v * 12.92;
            return 1.055 * std.math.pow(f32, v, 1.0 / 2.4) - 0.055;
        }
    };
    return vec4(f.convert(c[0]), f.convert(c[1]), f.convert(c[2]), c[3]);
}

test "color from hex" {
    const c = fromHex(0xFF8800);
    try std.testing.expectApproxEqAbs(@as(f32, 1.0), c[0], 0.001);
    try std.testing.expectApproxEqAbs(@as(f32, 0.533), c[1], 0.001);
    try std.testing.expectApproxEqAbs(@as(f32, 0.0), c[2], 0.001);
}

test "color srgb roundtrip" {
    const c = rgba(200, 100, 50, 255);
    const lin = srgbToLinear(c);
    const back = linearToSrgb(lin);
    try std.testing.expectApproxEqAbs(c[0], back[0], 0.001);
}
