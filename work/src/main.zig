// src/main.zig - Editor entry point
//
// Demonstrates the full mini-engine: Vulkan backend (or null fallback),
// SDL3 window, scene with rotating cube, immediate-mode editor UI.

const std = @import("std");
const zigine = @import("zigine");
const oop = zigine.core;
const math = zigine.math;
const job = zigine.job;
const platform = zigine.platform;
const render = zigine.render;
const scene = zigine.scene;
const editor = zigine.editor;

pub fn main() !void {
    var gpa_state = std.heap.DebugAllocator(.{}){};
    defer _ = gpa_state.deinit();
    const allocator = gpa_state.allocator();

    oop.log.info("Zigine {d}.{d}.{d} starting...", .{
        zigine.version.major,
        zigine.version.minor,
        zigine.version.patch,
    });

    // Init thread pool
    var pool = try job.ThreadPool.init(allocator, 0); // 0 = use CPU count
    try pool.start();
    defer pool.deinit();

    // Init renderer (null backend for now; Vulkan requires GPU)
    var renderer = render.Renderer.init(.{
        .width = 1280,
        .height = 720,
        .vsync = true,
        .clear_color = math.color.rgb(15, 15, 25),
    });

    // Init input
    var input_state = platform.InputState{};

    // Init UI
    var ui = editor.UiContext.init(allocator, &input_state, 1280, 720);
    defer ui.deinit();

    // Init scene
    var sc = scene.Scene.init(allocator);
    defer sc.deinit();
    const root = try sc.createNode("root", null);
    const cube_node = try sc.createNode("cube", root);
    _ = cube_node;

    // Init inspector
    var inspector = editor.Inspector{
        .pos_x = 0,
        .pos_y = 0,
        .pos_z = -5,
        .target_name = "Cube",
    };

    // Init mesh
    var cube_mesh = try scene.Mesh.cube(allocator);
    defer cube_mesh.deinit();

    // Init camera
    var camera = scene.Camera{};
    camera.aspect = 1280.0 / 720.0;
    camera.transform.translation = math.vec.vec3(0, 0, 5);

    // Main loop (headless demo: just run N frames and print stats)
    const max_frames = 60;
    var frame: u32 = 0;
    while (frame < max_frames) : (frame += 1) {
        if (!renderer.beginFrame()) {
            oop.log.err("beginFrame failed", .{});
            break;
        }

        // Update camera
        camera.transform.translation = math.vec.vec3(inspector.pos_x, inspector.pos_y, inspector.pos_z + 5);

        // Update cube transform (rotate)
        const t: f32 = @as(f32, @floatFromInt(frame)) * 0.1;
        if (sc.node(root)) |_| {
            if (sc.node(2)) |cn| {
                cn.local.rotation = math.quat.quat_from_axis_angle(math.vec.vec3(0, 1, 0), t + inspector.rot_y);
                cn.local.scale = math.vec.vec3(inspector.scale, inspector.scale, inspector.scale);
            }
        }

        // Build UI
        ui.beginFrame();
        try inspector.draw(&ui);
        try inspector.drawStats(&ui, 1280 - 230, 8);

        renderer.endFrame();
        input_state.endFrame();
    }

    // Print stats
    const stats = renderer.backend.stats();
    oop.log.info("Final stats: FPS={d:.1} draws={d}", .{ stats.fps, stats.draw_calls });

    oop.log.info("Demo finished after {d} frames (headless mode)", .{max_frames});
}
