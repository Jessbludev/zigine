// src/render/backend.zig - Render backend trait + factory
//
// The backend trait abstracts the underlying GPU API. For now, the only
// concrete implementation is Vulkan (via the C++ driver in cpp/drivers/).
// The trait is defined here so gameplay code doesn't depend on Vulkan headers.

const std = @import("std");
const oop = @import("../core/oop.zig");
const mat = @import("../math/mat.zig");

pub const BackendType = enum {
    vulkan,
    // future: metal, d3d12, webgpu
};

pub const BackendInfo = struct {
    backend_type: BackendType,
    api_version: u32,
    gpu_name: [256]u8,
    gpu_name_len: usize,
    max_push_constants_size: u32,
    max_storage_buffer_range: u32,
};

pub const FrameStats = struct {
    fps: f32,
    frame_time_ms: f32,
    draw_calls: u32,
    triangles: u32,
    vertices: u32,
};

/// Trait for a render backend.
pub const BackendTrait = oop.DefineTrait(struct {
    init: *const fn (*anyopaque) BackendInitResult,
    deinit: *const fn (*anyopaque) void,
    info: *const fn (*anyopaque) BackendInfo,
    begin_frame: *const fn (*anyopaque) bool,
    end_frame: *const fn (*anyopaque) void,
    resize: *const fn (*anyopaque, u32, u32) void,
    stats: *const fn (*anyopaque) FrameStats,
});

pub const BackendInitResult = struct {
    success: bool,
    error_message: [256]u8 = @splat(0),
    error_len: usize = 0,
};

/// A null/stub backend for headless tests (no GPU required).
pub const NullBackend = struct {
    initialized: bool = false,
    width: u32 = 1280,
    height: u32 = 720,
    last_frame_ms: f32 = 16.67,
    draw_calls: u32 = 0,
    triangles: u32 = 0,
    frame_count: u64 = 0,

    pub fn init(self: *NullBackend) BackendInitResult {
        self.initialized = true;
        return .{ .success = true };
    }
    pub fn deinit(self: *NullBackend) void {
        self.initialized = false;
    }
    pub fn info(self: *NullBackend) BackendInfo {
        _ = self;
        var name: [256]u8 = @splat(0);
        const n = "NullGPU";
        @memcpy(name[0..n.len], n);
        return .{
            .backend_type = .vulkan, // we lie for testing
            .api_version = 0x403000, // 1.3.0
            .gpu_name = name,
            .gpu_name_len = 7,
            .max_push_constants_size = 256,
            .max_storage_buffer_range = 1 << 27,
        };
    }
    pub fn beginFrame(self: *NullBackend) bool {
        self.frame_count += 1;
        return self.initialized;
    }
    pub fn endFrame(self: *NullBackend) void {
        // Note: we don't reset draw_calls/triangles here so callers can read
        // per-frame stats after endFrame. Real backends would flush per-frame.
        self.last_frame_ms = 16.67;
    }
    pub fn resize(self: *NullBackend, w: u32, h: u32) void {
        self.width = w;
        self.height = h;
    }
    pub fn stats(self: *NullBackend) FrameStats {
        return .{
            .fps = 1000.0 / self.last_frame_ms,
            .frame_time_ms = self.last_frame_ms,
            .draw_calls = self.draw_calls,
            .triangles = self.triangles,
            .vertices = 0,
        };
    }
};

pub const NullBackendImpl = oop.implStruct(BackendTrait, NullBackend);

test "null backend trait dispatch" {
    var backend = NullBackend{};
    const iface = NullBackendImpl.to_interface(&backend);

    const r = iface.call("init", .{});
    try std.testing.expect(r.success);

    const info = iface.call("info", .{});
    try std.testing.expectEqual(@as(u32, 256), info.max_push_constants_size);

    _ = iface.call("begin_frame", .{});
    iface.call("end_frame", .{});
    iface.call("deinit", .{});
}
