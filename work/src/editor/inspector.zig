// src/editor/inspector.zig - Scene inspector UI panel

const std = @import("std");
const ui_mod = @import("ui.zig");
const vec = @import("../math/vec.zig");

pub const Inspector = struct {
    target_name: []const u8 = "",
    pos_x: f32,
    pos_y: f32,
    pos_z: f32,
    rot_y: f32 = 0,
    scale: f32 = 1.0,
    visible: bool = true,
    fps: f32 = 60.0,
    draw_calls: u32 = 0,
    triangles: u32 = 0,

    const Self = @This();

    pub fn draw(self: *Self, ui: *ui_mod.UiContext) !void {
        try ui.panel(self.pos_x, self.pos_y, 300, 200, "Inspector");
        try ui.label(self.target_name);
        try ui.sliderFloat("Position X", &self.pos_x, -10, 10);
        try ui.sliderFloat("Position Y", &self.pos_y, -10, 10);
        try ui.sliderFloat("Position Z", &self.pos_z, -10, 10);
        try ui.sliderFloat("Rotation Y", &self.rot_y, 0, 6.2831853);
        try ui.sliderFloat("Scale", &self.scale, 0.1, 5.0);
        try ui.checkbox("Visible", &self.visible);
    }

    pub fn drawStats(self: *Self, ui: *ui_mod.UiContext, x: f32, y: f32) !void {
        try ui.panel(x, y, 220, 100, "Stats");
        var buf: [128]u8 = undefined;
        const fps_str = try std.fmt.bufPrint(&buf, "FPS: {d:.1}", .{self.fps});
        try ui.label(fps_str);
        const dc_str = try std.fmt.bufPrint(&buf, "Draws: {d}", .{self.draw_calls});
        try ui.label(dc_str);
        const tr_str = try std.fmt.bufPrint(&buf, "Tris: {d}", .{self.triangles});
        try ui.label(tr_str);
    }
};

test "inspector defaults" {
    const ins = Inspector{ .pos_x = 0, .pos_y = 0, .pos_z = 0 };
    try std.testing.expect(ins.visible);
    try std.testing.expectEqual(@as(f32, 1.0), ins.scale);
}
