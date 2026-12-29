// src/render/device.zig - Logical device + queue wrapper

const std = @import("std");

pub const QueueFamily = struct {
    graphics: u32,
    compute: u32,
    transfer: u32,
    present: u32,
};

pub const DeviceInfo = struct {
    name: [256]u8,
    name_len: usize,
    vendor_id: u32,
    device_id: u32,
    api_version: u32,
    driver_version: u32,
};

pub const Device = struct {
    handle: usize = 0, // opaque VkDevice pointer (cast)
    physical_handle: usize = 0,
    graphics_queue: usize = 0,
    graphics_queue_family: u32 = 0,
    info: DeviceInfo = .{
        .name = @splat(0),
        .name_len = 0,
        .vendor_id = 0,
        .device_id = 0,
        .api_version = 0,
        .driver_version = 0,
    },

    pub fn name(self: *const Device) []const u8 {
        return self.info.name[0..self.info.name_len];
    }
};

test "device defaults" {
    const d = Device{};
    try std.testing.expectEqual(@as(usize, 0), d.handle);
    try std.testing.expectEqualStrings("", d.name());
}
