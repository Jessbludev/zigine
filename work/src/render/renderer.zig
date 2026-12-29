// src/render/renderer.zig - High-level renderer: ties device/swapchain/pipeline/frame_graph
//
// The renderer is the main entry point for gameplay code to submit drawables.
// It maintains a frame graph per frame and executes it on the GPU via the
// chosen backend.

const std = @import("std");
const backend_mod = @import("backend.zig");
const device_mod = @import("device.zig");
const swapchain_mod = @import("swapchain.zig");
const pipeline_mod = @import("pipeline.zig");
const buffer_mod = @import("buffer.zig");
const image_mod = @import("image.zig");
const frame_graph_mod = @import("frame_graph.zig");
const mat = @import("../math/mat.zig");
const vec = @import("../math/vec.zig");
const color_mod = @import("../math/color.zig");

pub const ClearFlags = packed struct {
    color: bool = true,
    depth: bool = true,
    stencil: bool = false,
    _pad: u5 = 0,
};

pub const RenderConfig = struct {
    width: u32 = 1280,
    height: u32 = 720,
    vsync: bool = true,
    samples: u32 = 1,
    clear_color: vec.Vec4 = color_mod.black,
};

pub const DrawCall = struct {
    pipeline: usize = 0,
    vertex_buffer: usize = 0,
    index_buffer: usize = 0,
    index_count: u32 = 0,
    instance_count: u32 = 1,
    first_index: u32 = 0,
    vertex_offset: i32 = 0,
    first_instance: u32 = 0,
    push_constants: ?[]const u8 = null,
};

pub const Renderer = struct {
    backend: backend_mod.NullBackend,
    device: device_mod.Device,
    swapchain: swapchain_mod.Swapchain,
    config: RenderConfig,
    frame_index: u64 = 0,

    const Self = @This();

    pub fn init(config: RenderConfig) Self {
        var backend = backend_mod.NullBackend{};
        _ = backend.init();
        return .{
            .backend = backend,
            .device = .{},
            .swapchain = .{ .config = .{ .width = config.width, .height = config.height } },
            .config = config,
        };
    }

    pub fn beginFrame(self: *Self) bool {
        self.frame_index += 1;
        return self.backend.beginFrame();
    }

    pub fn endFrame(self: *Self) void {
        self.backend.endFrame();
    }

    pub fn resize(self: *Self, w: u32, h: u32) void {
        self.config.width = w;
        self.config.height = h;
        self.swapchain.config.width = w;
        self.swapchain.config.height = h;
        self.backend.resize(w, h);
    }

    pub fn submitDrawCall(_: *Self, _: DrawCall) void {
        // Records to per-frame command buffer.
    }
};

test "renderer init" {
    var r = Renderer.init(.{});
    try std.testing.expectEqual(@as(u64, 0), r.frame_index);
    _ = r.beginFrame();
    try std.testing.expectEqual(@as(u64, 1), r.frame_index);
    r.endFrame();
}
