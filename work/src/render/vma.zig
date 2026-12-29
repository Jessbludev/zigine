// src/render/vma.zig - VMA wrapper (Vulkan Memory Allocator)
//
// Wraps the C ABI exposed by cpp/drivers/vma_allocator.cpp.
// Provides automatic GPU memory allocation for Vulkan: VMA picks the optimal
// memory type, manages blocks/alignments, and supports persistent mapping.
//
// When VMA/Vulkan is not vendored, all operations return errors and the
// engine falls back to the null backend.

const std = @import("std");

// C ABI
extern "C" fn zigine_vma_create_allocator(
    instance: u64,
    physical_device: u64,
    device: u64,
    out: *?*anyopaque,
) VmaResultC;

extern "C" fn zigine_vma_destroy_allocator(allocator: *anyopaque) void;

extern "C" fn zigine_vma_create_buffer(
    allocator: *anyopaque,
    ci: *const BufferCreateInfoC,
    out: *BufferInfoC,
) VmaResultC;

extern "C" fn zigine_vma_destroy_buffer(
    allocator: *anyopaque,
    buffer_handle: u64,
    allocation_handle: u64,
) void;

extern "C" fn zigine_vma_create_image(
    allocator: *anyopaque,
    ci: *const ImageCreateInfoC,
    out: *ImageInfoC,
) VmaResultC;

extern "C" fn zigine_vma_destroy_image(
    allocator: *anyopaque,
    image_handle: u64,
    allocation_handle: u64,
) void;

extern "C" fn zigine_vma_map_memory(
    allocator: *anyopaque,
    allocation_handle: u64,
    out_ptr: *?*anyopaque,
) VmaResultC;

extern "C" fn zigine_vma_unmap_memory(
    allocator: *anyopaque,
    allocation_handle: u64,
) VmaResultC;

extern "C" fn zigine_vma_get_stats(allocator: *anyopaque) StatsC;

pub const VmaResultC = extern struct {
    success: bool,
    err_msg: [256]u8,
    err_len: u32,
};

pub const StatsC = extern struct {
    device_local_bytes_used: u64,
    host_visible_bytes_used: u64,
    total_bytes_used: u64,
    total_block_count: u64,
};

pub const Stats = struct {
    device_local_bytes_used: u64,
    host_visible_bytes_used: u64,
    total_bytes_used: u64,
    total_block_count: u64,
};

pub const BufferCreateInfoC = extern struct {
    size: u64,
    usage_flags: u32,
    memory_usage: u32,
    sharing_mode: u32,
    queue_family_count: u32,
    queue_family_indices: ?[*]const u32,
};

pub const BufferInfoC = extern struct {
    buffer_handle: u64,
    allocation_handle: u64,
    mapped_data: u64,
    allocation_size: u64,
};

pub const ImageCreateInfoC = extern struct {
    image_type: u32,
    format: u32,
    width: u32,
    height: u32,
    depth: u32,
    mip_levels: u32,
    array_layers: u32,
    usage_flags: u32,
    memory_usage: u32,
};

pub const ImageInfoC = extern struct {
    image_handle: u64,
    allocation_handle: u64,
    allocation_size: u64,
};

pub const MemoryUsage = enum(u32) {
    gpu_only = 0,
    cpu_only = 1,
    cpu_to_gpu = 2,
    gpu_to_cpu = 3,
};

pub const SharingMode = enum(u32) {
    exclusive = 0,
    concurrent = 1,
};

pub const BufferCreateInfo = struct {
    size: u64,
    usage_flags: u32,
    memory_usage: MemoryUsage = .gpu_only,
    sharing_mode: SharingMode = .exclusive,
    queue_family_indices: []const u32 = &.{},
};

pub const BufferInfo = struct {
    buffer_handle: u64,
    allocation_handle: u64,
    mapped_data: ?[*]u8,
    allocation_size: u64,
};

pub const ImageCreateInfo = struct {
    image_type: u32 = 2, // 2D
    format: u32,
    width: u32,
    height: u32,
    depth: u32 = 1,
    mip_levels: u32 = 1,
    array_layers: u32 = 1,
    usage_flags: u32,
    memory_usage: MemoryUsage = .gpu_only,
};

pub const ImageInfo = struct {
    image_handle: u64,
    allocation_handle: u64,
    allocation_size: u64,
};

pub const VmaError = error{
    VmaNotAvailable,
    NullArgument,
    MapFailed,
    CreateFailed,
};

pub const Allocator = struct {
    handle: ?*anyopaque = null,

    const Self = @This();

    pub fn create(instance: u64, physical_device: u64, device: u64) VmaError!Self {
        var h: ?*anyopaque = null;
        const r = zigine_vma_create_allocator(instance, physical_device, device, &h);
        if (!r.success) return error.VmaNotAvailable;
        return .{ .handle = h };
    }

    pub fn destroy(self: *Self) void {
        if (self.handle) |h| {
            zigine_vma_destroy_allocator(h);
            self.handle = null;
        }
    }

    pub fn createBuffer(self: *Self, ci: BufferCreateInfo) VmaError!BufferInfo {
        if (self.handle == null) return error.VmaNotAvailable;
        const c_ci = BufferCreateInfoC{
            .size = ci.size,
            .usage_flags = ci.usage_flags,
            .memory_usage = @intFromEnum(ci.memory_usage),
            .sharing_mode = @intFromEnum(ci.sharing_mode),
            .queue_family_count = @intCast(ci.queue_family_indices.len),
            .queue_family_indices = if (ci.queue_family_indices.len > 0)
                ci.queue_family_indices.ptr
            else
                null,
        };
        var out: BufferInfoC = undefined;
        const r = zigine_vma_create_buffer(self.handle.?, &c_ci, &out);
        if (!r.success) return error.CreateFailed;
        return .{
            .buffer_handle = out.buffer_handle,
            .allocation_handle = out.allocation_handle,
            .mapped_data = if (out.mapped_data != 0)
                @ptrFromInt(out.mapped_data)
            else
                null,
            .allocation_size = out.allocation_size,
        };
    }

    pub fn destroyBuffer(self: *Self, info: BufferInfo) void {
        if (self.handle) |h| {
            zigine_vma_destroy_buffer(h, info.buffer_handle, info.allocation_handle);
        }
    }

    pub fn createImage(self: *Self, ci: ImageCreateInfo) VmaError!ImageInfo {
        if (self.handle == null) return error.VmaNotAvailable;
        const c_ci = ImageCreateInfoC{
            .image_type = ci.image_type,
            .format = ci.format,
            .width = ci.width,
            .height = ci.height,
            .depth = ci.depth,
            .mip_levels = ci.mip_levels,
            .array_layers = ci.array_layers,
            .usage_flags = ci.usage_flags,
            .memory_usage = @intFromEnum(ci.memory_usage),
        };
        var out: ImageInfoC = undefined;
        const r = zigine_vma_create_image(self.handle.?, &c_ci, &out);
        if (!r.success) return error.CreateFailed;
        return .{
            .image_handle = out.image_handle,
            .allocation_handle = out.allocation_handle,
            .allocation_size = out.allocation_size,
        };
    }

    pub fn destroyImage(self: *Self, info: ImageInfo) void {
        if (self.handle) |h| {
            zigine_vma_destroy_image(h, info.image_handle, info.allocation_handle);
        }
    }

    pub fn mapMemory(self: *Self, allocation_handle: u64) VmaError![*]u8 {
        if (self.handle == null) return error.VmaNotAvailable;
        var ptr: ?*anyopaque = null;
        const r = zigine_vma_map_memory(self.handle.?, allocation_handle, &ptr);
        if (!r.success) return error.MapFailed;
        if (ptr == null) return error.MapFailed;
        return @ptrCast(ptr.?);
    }

    pub fn unmapMemory(self: *Self, allocation_handle: u64) VmaError!void {
        if (self.handle == null) return error.VmaNotAvailable;
        _ = zigine_vma_unmap_memory(self.handle.?, allocation_handle);
    }

    pub fn stats(self: *Self) Stats {
        if (self.handle == null) return .{
            .device_local_bytes_used = 0,
            .host_visible_bytes_used = 0,
            .total_bytes_used = 0,
            .total_block_count = 0,
        };
        const c = zigine_vma_get_stats(self.handle.?);
        return .{
            .device_local_bytes_used = c.device_local_bytes_used,
            .host_visible_bytes_used = c.host_visible_bytes_used,
            .total_bytes_used = c.total_bytes_used,
            .total_block_count = c.total_block_count,
        };
    }
};

// -----------------------------------------------------------------------------
// Tests
// -----------------------------------------------------------------------------

const testing = std.testing;

test "vma allocator create fails gracefully without VMA" {
    // Without VMA vendored, create() returns VmaNotAvailable.
    const result = Allocator.create(0, 0, 0);
    try testing.expectError(error.VmaNotAvailable, result);
}

test "vma buffer create info defaults" {
    const ci = BufferCreateInfo{
        .size = 1024,
        .usage_flags = 0x20, // VERTEX_BUFFER
    };
    try testing.expectEqual(@as(u64, 1024), ci.size);
    try testing.expectEqual(MemoryUsage.gpu_only, ci.memory_usage);
    try testing.expectEqual(SharingMode.exclusive, ci.sharing_mode);
    try testing.expectEqual(@as(usize, 0), ci.queue_family_indices.len);
}

test "vma stats empty" {
    var allocator = Allocator{ .handle = null };
    const s = allocator.stats();
    try testing.expectEqual(@as(u64, 0), s.total_bytes_used);
}
