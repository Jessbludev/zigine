// src/render/buffer.zig - Buffer + memory descriptor

const std = @import("std");

pub const BufferUsage = packed struct {
    vertex_buffer: bool = false,
    index_buffer: bool = false,
    uniform_buffer: bool = false,
    storage_buffer: bool = false,
    transfer_src: bool = false,
    transfer_dst: bool = false,
    indirect: bool = false,
    _pad: u1 = 0,
};

pub const MemoryUsage = enum {
    gpu_only,
    cpu_only,
    cpu_to_gpu,
    gpu_to_cpu,
};

pub const BufferDesc = struct {
    size: u64,
    usage: BufferUsage,
    memory_usage: MemoryUsage = .gpu_only,
};

pub const Buffer = struct {
    handle: usize = 0,
    allocation: usize = 0,
    desc: BufferDesc,
    mapped: ?[*]u8 = null,

    pub fn isMapped(self: *const Buffer) bool {
        return self.mapped != null;
    }

    pub fn mappedSlice(self: *Buffer, comptime T: type) []T {
        if (self.mapped == null) return &.{};
        return @as([*]T, @ptrCast(@alignCast(self.mapped.?)))[0..@intCast(self.desc.size / @sizeOf(T))];
    }
};

test "buffer usage flags" {
    const desc = BufferDesc{
        .size = 1024,
        .usage = .{ .vertex_buffer = true, .transfer_dst = true },
    };
    try std.testing.expect(desc.usage.vertex_buffer);
    try std.testing.expect(desc.usage.transfer_dst);
    try std.testing.expect(!desc.usage.uniform_buffer);
}
