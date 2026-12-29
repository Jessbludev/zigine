// src/render/swapchain.zig - Swapchain descriptor + state

const std = @import("std");

pub const SwapchainConfig = struct {
    width: u32,
    height: u32,
    format: PixelFormat = .bgra8_unorm_srgb,
    color_space: ColorSpace = .srgb_nonlinear,
    present_mode: PresentMode = .mailbox,
    image_count: u32 = 3,
};

pub const PixelFormat = enum {
    bgra8_unorm,
    bgra8_unorm_srgb,
    rgba8_unorm,
    rgba8_unorm_srgb,
    r16g16b16a16_sfloat,
};

pub const ColorSpace = enum {
    srgb_nonlinear,
    extended_srgb_linear,
};

pub const PresentMode = enum {
    immediate,
    mailbox,
    fifo,
    fifo_relaxed,
};

pub const Swapchain = struct {
    config: SwapchainConfig,
    handle: usize = 0,
    images: []usize = &.{},
    current_image_index: u32 = 0,

    pub fn nextIndex(self: *Swapchain) u32 {
        self.current_image_index = (self.current_image_index + 1) % self.config.image_count;
        return self.current_image_index;
    }
};

test "swapchain config defaults" {
    const cfg = SwapchainConfig{ .width = 1920, .height = 1080 };
    try std.testing.expectEqual(@as(u32, 3), cfg.image_count);
    try std.testing.expectEqual(PresentMode.mailbox, cfg.present_mode);
}
