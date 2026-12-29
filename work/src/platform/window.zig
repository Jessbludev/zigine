// src/platform/window.zig - Window abstraction (backed by SDL3 driver)
//
// The actual SDL3 calls live in cpp/drivers/sdl_driver.cpp. This file
// provides a Zig-friendly facade + lifecycle management.

const std = @import("std");

pub const WindowDesc = struct {
    title: []const u8 = "Zigine",
    width: u32 = 1280,
    height: u32 = 720,
    fullscreen: bool = false,
    resizable: bool = true,
    vsync: bool = true,
};

pub const WindowHandle = usize;

extern "C" fn zigine_sdl_create_window(title: [*:0]const u8, w: u32, h: u32, flags: u32) WindowHandle;
extern "C" fn zigine_sdl_destroy_window(w: WindowHandle) void;
extern "C" fn zigine_sdl_poll_events(w: WindowHandle, out: *EventBuf) u32;
extern "C" fn zigine_sdl_window_size(w: WindowHandle, w: *u32, h: *u32) void;
extern "C" fn zigine_sdl_window_should_close(w: WindowHandle) bool;
extern "C" fn zigine_sdl_get_win_handle(w: WindowHandle) usize; // HWND / X11 window

pub const EventType = enum(u8) {
    none = 0,
    quit = 1,
    resized = 2,
    key_down = 3,
    key_up = 4,
    mouse_move = 5,
    mouse_down = 6,
    mouse_up = 7,
    mouse_wheel = 8,
    focus_gained = 9,
    focus_lost = 10,
};

pub const EventBuf = extern struct {
    count: u32,
    events: [64]Event,
};

pub const Event = extern struct {
    type: EventType,
    a: u32,
    b: u32,
    c: u32,
    d: u32,
};

pub const Window = struct {
    handle: WindowHandle = 0,
    desc: WindowDesc,

    const Self = @This();

    pub fn open(desc: WindowDesc) !Self {
        var title_buf: [256]u8 = undefined;
        if (desc.title.len >= title_buf.len) return error.TitleTooLong;
        @memcpy(title_buf[0..desc.title.len], desc.title);
        title_buf[desc.title.len] = 0;

        var flags: u32 = 0;
        if (desc.resizable) flags |= 0x20;
        if (desc.fullscreen) flags |= 0x1;

        const h = zigine_sdl_create_window(@ptrCast(&title_buf), desc.width, desc.height, flags);
        if (h == 0) return error.WindowCreateFailed;
        return .{ .handle = h, .desc = desc };
    }

    pub fn close(self: *Self) void {
        if (self.handle != 0) {
            zigine_sdl_destroy_window(self.handle);
            self.handle = 0;
        }
    }

    pub fn pollEvents(self: *Self, buf: *EventBuf) u32 {
        return zigine_sdl_poll_events(self.handle, buf);
    }

    pub fn size(self: *Self) struct { w: u32, h: u32 } {
        var w: u32 = 0;
        var h: u32 = 0;
        zigine_sdl_window_size(self.handle, &w, &h);
        return .{ .w = w, .h = h };
    }

    pub fn shouldClose(self: *Self) bool {
        return zigine_sdl_window_should_close(self.handle);
    }

    /// Returns the native window handle (HWND on Windows, X11 Window on Linux).
    pub fn nativeHandle(self: *Self) usize {
        return zigine_sdl_get_win_handle(self.handle);
    }
};

test "window desc defaults" {
    const d = WindowDesc{};
    try std.testing.expectEqualStrings("Zigine", d.title);
    try std.testing.expectEqual(@as(u32, 1280), d.width);
    try std.testing.expect(d.resizable);
}
