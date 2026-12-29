// src/render/image.zig - Image + sampler descriptors

const std = @import("std");
const swapchain = @import("swapchain.zig");

pub const ImageType = enum { d1, d2, d3, cube };

pub const ImageUsage = packed struct {
    sampled: bool = false,
    storage: bool = false,
    color_attachment: bool = false,
    depth_stencil_attachment: bool = false,
    transfer_src: bool = false,
    transfer_dst: bool = false,
    _pad: u2 = 0,
};

pub const ImageDesc = struct {
    type: ImageType = .d2,
    width: u32,
    height: u32,
    depth: u32 = 1,
    mip_levels: u32 = 1,
    array_layers: u32 = 1,
    format: swapchain.PixelFormat = .rgba8_unorm_srgb,
    usage: ImageUsage,
};

pub const Image = struct {
    handle: usize = 0,
    allocation: usize = 0,
    view: usize = 0,
    desc: ImageDesc,
};

pub const FilterMode = enum { nearest, linear };

pub const AddressMode = enum { repeat, mirrored, clamp_to_edge, clamp_to_border };

pub const SamplerDesc = struct {
    mag_filter: FilterMode = .linear,
    min_filter: FilterMode = .linear,
    address_mode_u: AddressMode = .repeat,
    address_mode_v: AddressMode = .repeat,
    address_mode_w: AddressMode = .repeat,
    max_anisotropy: f32 = 1.0,
    max_lod: f32 = 1000.0,
};

pub const Sampler = struct {
    handle: usize = 0,
    desc: SamplerDesc,
};

test "image desc defaults" {
    const d = ImageDesc{ .width = 512, .height = 512, .usage = .{ .sampled = true } };
    try std.testing.expectEqual(@as(u32, 1), d.mip_levels);
    try std.testing.expectEqual(swapchain.PixelFormat.rgba8_unorm_srgb, d.format);
    try std.testing.expect(d.usage.sampled);
}
