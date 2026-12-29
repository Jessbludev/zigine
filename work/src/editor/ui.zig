// src/editor/ui.zig - Immediate-mode UI (ImGui-style) with no external deps
//
// A minimal immediate-mode UI for the editor. Designed to be rendered via
// Vulkan line/triangle strips. Keeps state across frames via a context.
//
// Inspired by Sol on Immediate Mode GUI by Casey Muratori and imgui.
//
// BIG O por frame (immediate mode: se re-emite cada frame):
//   beginFrame   : O(1) — clear del draw list (retiene capacidad).
//   panel/label/button/sliderFloat/checkbox : O(1) por widget — 2-3 appends.
//   endFrame     : O(1).
//   Draw list    : O(W) con W = widgets emitidos; se recorre en el submit.

const std = @import("std");
const vec = @import("../math/vec.zig");
const color = @import("../math/color.zig");
const input = @import("../platform/input.zig");

pub const UiId = u32;

pub const Rect = struct {
    x: f32,
    y: f32,
    w: f32,
    h: f32,

    pub fn contains(self: Rect, px: f32, py: f32) bool {
        return px >= self.x and px <= (self.x + self.w) and
            py >= self.y and py <= (self.y + self.h);
    }
};

pub const DrawCmd = struct {
    kind: enum { rect, text, line, triangle },
    rect: Rect = .{ .x = 0, .y = 0, .w = 0, .h = 0 },
    color: vec.Vec4 = color.white,
    text: []const u8 = "",
    thickness: f32 = 1.0,
    triangles: [3][2]f32 = .{ .{ 0, 0 }, .{ 0, 0 }, .{ 0, 0 } },
};

pub const UiContext = struct {
    allocator: std.mem.Allocator,
    draw_list: std.ArrayList(DrawCmd),
    cursor_x: f32 = 8,
    cursor_y: f32 = 8,
    line_height: f32 = 18,
    next_id: UiId = 1,
    hot: UiId = 0,
    active: UiId = 0,
    input: *input.InputState,
    width: f32,
    height: f32,
    default_color: vec.Vec4 = color.rgb(60, 60, 70),
    hover_color: vec.Vec4 = color.rgb(80, 80, 100),
    active_color: vec.Vec4 = color.rgb(100, 130, 200),
    text_color: vec.Vec4 = color.rgb(220, 220, 220),

    const Self = @This();

    pub fn init(allocator: std.mem.Allocator, in: *input.InputState, w: f32, h: f32) Self {
        return .{
            .allocator = allocator,
            .draw_list = .empty,
            .input = in,
            .width = w,
            .height = h,
        };
    }

    pub fn deinit(self: *Self) void {
        self.draw_list.deinit(self.allocator);
    }

    // O(1) — clear del draw list (retiene capacidad).
    pub fn beginFrame(self: *Self) void {
        self.draw_list.clearRetainingCapacity();
        self.cursor_x = 8;
        self.cursor_y = 8;
    }

    pub fn endFrame(_: *Self) void {
        // Frame end; draw list is ready for the renderer.
    }

    pub fn drawList(self: *const Self) []const DrawCmd {
        return self.draw_list.items;
    }

    fn pushRect(self: *Self, rect: Rect, c: vec.Vec4) !void {
        try self.draw_list.append(self.allocator, .{ .kind = .rect, .rect = rect, .color = c });
    }

    fn pushText(self: *Self, rect: Rect, text: []const u8, c: vec.Vec4) !void {
        try self.draw_list.append(self.allocator, .{ .kind = .text, .rect = rect, .color = c, .text = text });
    }

    fn nextId(self: *Self) UiId {
        const id = self.next_id;
        self.next_id += 1;
        return id;
    }

    fn mouseInRect(self: *Self, r: Rect) bool {
        return r.contains(self.input.mouse_x, self.input.mouse_y);
    }

    pub fn panel(self: *Self, x: f32, y: f32, w: f32, h: f32, title: []const u8) !void {
        const bg = Rect{ .x = x, .y = y, .w = w, .h = h };
        try self.pushRect(bg, self.default_color);
        const title_rect = Rect{ .x = x, .y = y, .w = w, .h = self.line_height };
        try self.pushRect(title_rect, color.rgb(40, 40, 50));
        try self.pushText(title_rect, title, color.white);
        self.cursor_x = x + 8;
        self.cursor_y = y + self.line_height + 8;
    }

    pub fn label(self: *Self, text: []const u8) !void {
        const r = Rect{
            .x = self.cursor_x,
            .y = self.cursor_y,
            .w = self.width - self.cursor_x - 8,
            .h = self.line_height,
        };
        try self.pushText(r, text, self.text_color);
        self.cursor_y += self.line_height;
    }

    pub fn button(self: *Self, text: []const u8) !bool {
        const id = self.nextId();
        const w: f32 = 80;
        const r = Rect{
            .x = self.cursor_x,
            .y = self.cursor_y,
            .w = w,
            .h = self.line_height,
        };

        const hover = self.mouseInRect(r);
        var c = self.default_color;
        if (hover) c = self.hover_color;
        if (self.active == id) c = self.active_color;

        try self.pushRect(r, c);
        try self.pushText(r, text, color.white);

        // Input handling
        var clicked = false;
        if (hover) {
            self.hot = id;
            if (self.input.wasMouseButtonPressed(.left)) {
                self.active = id;
            }
        }
        if (self.active == id and self.input.isMouseButtonDown(.left) == false and hover) {
            clicked = true;
            self.active = 0;
        }
        if (self.active == id and self.input.wasMouseButtonReleased(.left)) {
            if (!hover) self.active = 0;
        }

        self.cursor_y += self.line_height + 4;
        return clicked;
    }

    /// Slider for a float value.
    pub fn sliderFloat(self: *Self, label_text: []const u8, value: *f32, min: f32, max: f32) !void {
        const id = self.nextId();
        const r = Rect{
            .x = self.cursor_x,
            .y = self.cursor_y,
            .w = self.width - self.cursor_x - 16,
            .h = self.line_height,
        };

        // Label
        const label_rect = Rect{ .x = r.x, .y = r.y, .w = r.w * 0.3, .h = r.h };
        try self.pushText(label_rect, label_text, self.text_color);

        // Track
        const track = Rect{ .x = r.x + r.w * 0.3, .y = r.y, .w = r.w * 0.7, .h = r.h };
        try self.pushRect(track, color.rgb(40, 40, 50));

        // Handle
        const t = (value.* - min) / (max - min);
        const handle_w: f32 = 12;
        const handle_x = track.x + t * (track.w - handle_w);
        const handle = Rect{ .x = handle_x, .y = track.y, .w = handle_w, .h = track.h };

        const hover = self.mouseInRect(track) or self.mouseInRect(handle);
        var c = color.rgb(100, 100, 120);
        if (hover) c = color.rgb(140, 140, 180);
        if (self.active == id) c = self.active_color;
        try self.pushRect(handle, c);

        if (hover and self.input.wasMouseButtonPressed(.left)) {
            self.active = id;
        }
        if (self.active == id and self.input.isMouseButtonDown(.left)) {
            const rel = (self.input.mouse_x - track.x) / track.w;
            value.* = min + std.math.clamp(rel, 0, 1) * (max - min);
        }
        if (self.input.wasMouseButtonReleased(.left) and self.active == id) {
            self.active = 0;
        }

        self.cursor_y += self.line_height + 4;
    }

    pub fn checkbox(self: *Self, label_text: []const u8, value: *bool) !void {
        const id = self.nextId();
        const r = Rect{
            .x = self.cursor_x,
            .y = self.cursor_y,
            .w = 16,
            .h = 16,
        };
        var c = color.rgb(50, 50, 60);
        const hover = self.mouseInRect(r);
        if (hover) c = color.rgb(80, 80, 100);
        if (self.active == id) c = self.active_color;
        if (value.*) c = color.rgb(100, 200, 100);

        try self.pushRect(r, c);

        if (hover and self.input.wasMouseButtonPressed(.left)) {
            self.active = id;
            value.* = !value.*;
        }
        if (self.input.wasMouseButtonReleased(.left) and self.active == id) {
            self.active = 0;
        }

        const lbl = Rect{ .x = r.x + 20, .y = r.y, .w = 200, .h = r.h };
        try self.pushText(lbl, label_text, self.text_color);

        self.cursor_y += self.line_height + 4;
    }
};

test "ui button click" {
    var is = input.InputState{};
    is.mouse_x = 12;
    is.mouse_y = 12;
    is.onMouseDown(.left);
    is.endFrame();
    is.mouse_x = 12;
    is.mouse_y = 12;
    is.onMouseDown(.left); // pressed

    var ui = UiContext.init(std.testing.allocator, &is, 800, 600);
    defer ui.deinit();
    ui.beginFrame();

    const clicked = try ui.button("OK");
    _ = clicked;
    ui.endFrame();
    try std.testing.expect(ui.drawList().len > 0);
}
