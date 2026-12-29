// src/asset/image_loader.zig - Image loader bindings (stb_image in C++)
//
// C++ side: cpp/utils/image_loader.cpp wraps stb_image.
// Zig side: declares extern functions, wraps in a friendly API.

const std = @import("std");

pub const PixelFormat = enum(u8) {
    grey = 1,
    grey_alpha = 2,
    rgb = 3,
    rgba = 4,
};

pub const ImageData = struct {
    width: u32,
    height: u32,
    channels: u8,
    pixels: []u8,
    owned: bool = true,
    allocator: ?std.mem.Allocator = null,

    const Self = @This();

    pub fn deinit(self: *Self) void {
        if (self.owned and self.pixels.len > 0 and self.allocator != null) {
            self.allocator.?.free(self.pixels);
        }
    }

    /// Solid color image (used as fallback).
    pub fn solidColor(allocator: std.mem.Allocator, w: u32, h: u32, rgba: [4]u8) !Self {
        const pixels = try allocator.alloc(u8, w * h * 4);
        var i: usize = 0;
        while (i < pixels.len) : (i += 4) {
            pixels[i] = rgba[0];
            pixels[i + 1] = rgba[1];
            pixels[i + 2] = rgba[2];
            pixels[i + 3] = rgba[3];
        }
        return .{
            .width = w,
            .height = h,
            .channels = 4,
            .pixels = pixels,
            .allocator = allocator,
        };
    }
};

// External FFI to cpp/utils/image_loader.cpp
extern "C" fn zigine_image_load(path: [*:0]const u8, w: *u32, h: *u32, c: *u32) ?[*]u8;
extern "C" fn zigine_image_load_mem(data: [*]const u8, len: usize, w: *u32, h: *u32, c: *u32) ?[*]u8;
extern "C" fn zigine_image_free(ptr: [*]u8, len: usize) void;
extern "C" fn zigine_image_info(path: [*:0]const u8, w: *u32, h: *u32, c: *u32) bool;

pub fn loadFromFile(allocator: std.mem.Allocator, path: []const u8) !ImageData {
    var path_buf: [512]u8 = undefined;
    if (path.len >= path_buf.len) return error.PathTooLong;
    @memcpy(path_buf[0..path.len], path);
    path_buf[path.len] = 0;

    var w: u32 = 0;
    var h: u32 = 0;
    var c: u32 = 0;
    const ptr = zigine_image_load(@ptrCast(&path_buf), &w, &h, &c);
    if (ptr == null) {
        // Fallback to a magenta solid color when no GPU loader is available
        return ImageData.solidColor(allocator, 64, 64, .{ 255, 0, 255, 255 });
    }

    const pixel_count: usize = @as(usize, w) * @as(usize, h) * @as(usize, c);
    const pixels = try allocator.dupe(u8, ptr.?[0..pixel_count]);
    zigine_image_free(ptr.?, pixel_count);

    return .{
        .width = w,
        .height = h,
        .channels = @intCast(c),
        .pixels = pixels,
        .allocator = allocator,
    };
}

test "image data solid color" {
    var img = try ImageData.solidColor(std.testing.allocator, 8, 8, .{ 255, 128, 0, 255 });
    defer img.deinit();
    try std.testing.expectEqual(@as(u32, 8), img.width);
    try std.testing.expectEqual(@as(usize, 8 * 8 * 4), img.pixels.len);
    try std.testing.expectEqual(@as(u8, 255), img.pixels[0]);
}
