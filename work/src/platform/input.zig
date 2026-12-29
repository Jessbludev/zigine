// src/platform/input.zig - Input state (keyboard, mouse, gamepad)

const std = @import("std");

pub const KeyCode = enum(u16) {
    unknown = 0,
    a = 4,
    b = 5,
    c = 6,
    d = 7,
    e = 8,
    f = 9,
    g = 10,
    h = 11,
    i = 12,
    j = 13,
    k = 14,
    l = 15,
    m = 16,
    n = 17,
    o = 18,
    p = 19,
    q = 20,
    r = 21,
    s = 22,
    t = 23,
    u = 24,
    v = 25,
    w = 26,
    x = 27,
    y = 28,
    z = 29,
    num_1 = 30,
    num_2 = 31,
    num_3 = 32,
    num_4 = 33,
    num_5 = 34,
    num_6 = 35,
    num_7 = 36,
    num_8 = 37,
    num_9 = 38,
    num_0 = 39,
    space = 44,
    enter = 40,
    escape = 41,
    backspace = 42,
    tab = 43,
    left = 80,
    right = 79,
    up = 82,
    down = 81,
    shift_left = 225,
    shift_right = 229,
    ctrl_left = 224,
    ctrl_right = 228,
    f1 = 58,
    f2 = 59,
    f3 = 60,
    f4 = 61,
    f5 = 62,
    f6 = 63,
    f7 = 64,
    f8 = 65,
    f9 = 66,
    f10 = 67,
    f11 = 68,
    f12 = 69,
};

pub const MouseButton = enum(u8) {
    left = 0,
    right = 1,
    middle = 2,
    x1 = 3,
    x2 = 4,
};

pub const InputState = struct {
    keys_down: [256]bool = @splat(false),
    keys_pressed: [256]bool = @splat(false),
    keys_released: [256]bool = @splat(false),
    mouse_x: f32 = 0,
    mouse_y: f32 = 0,
    mouse_dx: f32 = 0,
    mouse_dy: f32 = 0,
    wheel: f32 = 0,
    mouse_buttons_down: [5]bool = @splat(false),
    mouse_buttons_pressed: [5]bool = @splat(false),
    mouse_buttons_released: [5]bool = @splat(false),

    const Self = @This();

    pub fn isKeyDown(self: *const Self, key: KeyCode) bool {
        return self.keys_down[@intFromEnum(key)];
    }
    pub fn wasKeyPressed(self: *const Self, key: KeyCode) bool {
        return self.keys_pressed[@intFromEnum(key)];
    }
    pub fn wasKeyReleased(self: *const Self, key: KeyCode) bool {
        return self.keys_released[@intFromEnum(key)];
    }
    pub fn isMouseButtonDown(self: *const Self, btn: MouseButton) bool {
        return self.mouse_buttons_down[@intFromEnum(btn)];
    }
    pub fn wasMouseButtonPressed(self: *const Self, btn: MouseButton) bool {
        return self.mouse_buttons_pressed[@intFromEnum(btn)];
    }
    pub fn wasMouseButtonReleased(self: *const Self, btn: MouseButton) bool {
        return self.mouse_buttons_released[@intFromEnum(btn)];
    }

    /// Call once at end of frame to reset edge-triggered state.
    pub fn endFrame(self: *Self) void {
        @memset(&self.keys_pressed, false);
        @memset(&self.keys_released, false);
        @memset(&self.mouse_buttons_pressed, false);
        @memset(&self.mouse_buttons_released, false);
        self.mouse_dx = 0;
        self.mouse_dy = 0;
        self.wheel = 0;
    }

    pub fn onKeyDown(self: *Self, key: KeyCode) void {
        const idx = @intFromEnum(key);
        if (idx < self.keys_down.len) {
            if (!self.keys_down[idx]) self.keys_pressed[idx] = true;
            self.keys_down[idx] = true;
        }
    }
    pub fn onKeyUp(self: *Self, key: KeyCode) void {
        const idx = @intFromEnum(key);
        if (idx < self.keys_down.len) {
            if (self.keys_down[idx]) self.keys_released[idx] = true;
            self.keys_down[idx] = false;
        }
    }
    pub fn onMouseMove(self: *Self, x: f32, y: f32, dx: f32, dy: f32) void {
        self.mouse_x = x;
        self.mouse_y = y;
        self.mouse_dx += dx;
        self.mouse_dy += dy;
    }
    pub fn onMouseDown(self: *Self, btn: MouseButton) void {
        const idx = @intFromEnum(btn);
        if (idx < self.mouse_buttons_down.len) {
            if (!self.mouse_buttons_down[idx]) self.mouse_buttons_pressed[idx] = true;
            self.mouse_buttons_down[idx] = true;
        }
    }
    pub fn onMouseUp(self: *Self, btn: MouseButton) void {
        const idx = @intFromEnum(btn);
        if (idx < self.mouse_buttons_down.len) {
            if (self.mouse_buttons_down[idx]) self.mouse_buttons_released[idx] = true;
            self.mouse_buttons_down[idx] = false;
        }
    }
    pub fn onWheel(self: *Self, amount: f32) void {
        self.wheel += amount;
    }
};

test "input state key events" {
    var is = InputState{};
    is.onKeyDown(.w);
    try std.testing.expect(is.isKeyDown(.w));
    try std.testing.expect(is.wasKeyPressed(.w));
    is.endFrame();
    try std.testing.expect(is.isKeyDown(.w));
    try std.testing.expect(!is.wasKeyPressed(.w));
    is.onKeyUp(.w);
    try std.testing.expect(!is.isKeyDown(.w));
    try std.testing.expect(is.wasKeyReleased(.w));
}
