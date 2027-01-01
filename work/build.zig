// build.zig - Zigine build script (Zig 0.17.1 API)
// Game engine: Zig core + C++ drivers/utils
const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{
        .preferred_optimize_mode = .ReleaseFast,
    });

    // --- Engine module (the framework itself) ---
    const engine_mod = b.addModule("zigine", .{
        .root_source_file = b.path("src/zigine.zig"),
        .target = target,
        .optimize = optimize,
    });

    // --- C++ utility library (stb_image wrapper + mesh loader) ---
    const cpp_utils_mod = b.createModule(.{
        .target = target,
        .optimize = optimize,
    });
    cpp_utils_mod.addIncludePath(b.path("cpp/third_party"));
    cpp_utils_mod.addIncludePath(b.path("cpp/utils"));
    cpp_utils_mod.addCSourceFiles(.{
        .files = &.{
            "cpp/utils/image_loader.cpp",
            "cpp/utils/mesh_loader.cpp",
            "cpp/drivers/vfs_driver.cpp",
        },
        .flags = &.{
            "-std=c++20",
            "-Wall",
            "-Wextra",
            "-Wno-unused-parameter",
            "-fno-exceptions",
            "-fno-rtti",
        },
    });
    cpp_utils_mod.link_libcpp = true;
    const cpp_utils = b.addLibrary(.{
        .name = "zigine_utils",
        .root_module = cpp_utils_mod,
        .linkage = .static,
    });
    b.installArtifact(cpp_utils);

    // --- Vulkan driver (C++) + VMA ---
    const vk_driver_mod = b.createModule(.{
        .target = target,
        .optimize = optimize,
    });
    vk_driver_mod.addIncludePath(b.path("cpp/third_party/vulkan/include"));
    vk_driver_mod.addIncludePath(b.path("cpp/third_party"));
    vk_driver_mod.addIncludePath(b.path("cpp/drivers"));
    vk_driver_mod.addCSourceFiles(.{
        .files = &.{
            "cpp/drivers/vulkan_driver.cpp",
            "cpp/drivers/vma_impl.cpp",
            "cpp/drivers/vma_allocator.cpp",
        },
        .flags = &.{
            "-std=c++20",
            "-Wall",
            "-Wextra",
            "-Wno-unused-parameter",
            "-Wno-unused-variable",
            "-fno-exceptions",
            "-fno-rtti",
            "-DVMA_IMPLEMENTATION",
            "-DVK_NO_PROTOTYPES",
        },
    });
    vk_driver_mod.link_libcpp = true;
    const vulkan_driver = b.addLibrary(.{
        .name = "zigine_vkdriver",
        .root_module = vk_driver_mod,
        .linkage = .static,
    });
    b.installArtifact(vulkan_driver);

    // --- SDL3 platform driver (C++) ---
    const sdl_mod = b.createModule(.{
        .target = target,
        .optimize = optimize,
    });
    sdl_mod.addIncludePath(b.path("cpp/third_party/SDL3/include"));
    sdl_mod.addIncludePath(b.path("cpp/drivers"));
    sdl_mod.addCSourceFiles(.{
        .files = &.{
            "cpp/drivers/sdl_driver.cpp",
        },
        .flags = &.{
            "-std=c++20",
            "-Wall",
            "-Wextra",
            "-Wno-unused-parameter",
            "-fno-exceptions",
            "-fno-rtti",
        },
    });
    sdl_mod.link_libcpp = true;
    const sdl_driver = b.addLibrary(.{
        .name = "zigine_sdldriver",
        .root_module = sdl_mod,
        .linkage = .static,
    });
    b.installArtifact(sdl_driver);

    // --- Main executable: editor demo ---
    const exe_mod = b.createModule(.{
        .root_source_file = b.path("src/main.zig"),
        .target = target,
        .optimize = optimize,
    });
    exe_mod.addImport("zigine", engine_mod);
    const exe = b.addExecutable(.{
        .name = "zigine_editor",
        .root_module = exe_mod,
    });
    exe_mod.linkLibrary(cpp_utils);
    exe_mod.linkLibrary(vulkan_driver);
    exe_mod.linkLibrary(sdl_driver);
    // Vulkan and SDL3 linking is handled inside the C++ drivers via
    // __has_include. When the libs are not present system-wide, the drivers
    // fall back to stubs (null backend, headless mode).
    exe_mod.link_libcpp = true;
    exe.win32_manifest = null;
    b.installArtifact(exe);

    // --- Run step ---
    const run_cmd = b.addRunArtifact(exe);
    run_cmd.step.dependOn(b.getInstallStep());
    run_cmd.addPassthruArgs();
    const run_step = b.step("run", "Run the editor demo");
    run_step.dependOn(&run_cmd.step);

    // --- Rotating cube example ---
    const example_mod = b.createModule(.{
        .root_source_file = b.path("examples/rotating_cube.zig"),
        .target = target,
        .optimize = optimize,
    });
    example_mod.addImport("zigine", engine_mod);
    const example_exe = b.addExecutable(.{
        .name = "rotating_cube",
        .root_module = example_mod,
    });
    example_mod.linkLibrary(cpp_utils);
    example_mod.linkLibrary(vulkan_driver);
    example_mod.linkLibrary(sdl_driver);
    example_mod.link_libcpp = true;
    example_exe.win32_manifest = null;
    b.installArtifact(example_exe);

    const run_example_cmd = b.addRunArtifact(example_exe);
    run_example_cmd.step.dependOn(b.getInstallStep());
    run_example_cmd.addPassthruArgs();
    const run_example_step = b.step("run-rotating-cube", "Run the rotating cube example");
    run_example_step.dependOn(&run_example_cmd.step);

    // --- Math + OOP + Jobs tests ---
    const tests_mod = b.createModule(.{
        .root_source_file = b.path("tests/all_tests.zig"),
        .target = target,
        .optimize = .Debug,
        .pic = true,
    });
    tests_mod.addImport("zigine", engine_mod);
    tests_mod.linkLibrary(cpp_utils);
    tests_mod.linkLibrary(vulkan_driver);
    tests_mod.linkLibrary(sdl_driver);
    tests_mod.link_libcpp = true;
    const tests = b.addTest(.{
        .root_module = tests_mod,
    });
    const run_tests = b.addRunArtifact(tests);
    const test_step = b.step("test", "Run unit tests");
    test_step.dependOn(&run_tests.step);

    // --- HMF: lector y transcodificador KTX2 ---
    const hmf_mod = b.createModule(.{ .root_source_file = b.path("src/asset/hmf/hmf.zig"), .target = target, .optimize = .Debug });
    const ktx2_mod = b.createModule(.{ .root_source_file = b.path("src/asset/hmf/ktx2.zig"), .target = target, .optimize = .Debug, .link_libc = true, .link_libcpp = true });
    ktx2_mod.addIncludePath(b.path("src/asset/hmf/vendor/basisu/transcoder"));
    for ([_][]const u8{ "ktx2_shim.cpp", "vendor/basisu/transcoder/basisu_transcoder.cpp", "vendor/basisu/zstd/zstddeclib.c" }) |src| {
        ktx2_mod.addCSourceFile(.{ .file = b.path(b.fmt("src/asset/hmf/{s}", .{src})), .flags = &.{ "-fno-strict-aliasing", "-fno-sanitize=undefined", "-DNDEBUG", "-w" } });
    }
    for ([_]*std.Build.Module{ hmf_mod, ktx2_mod }) |m| test_step.dependOn(&b.addRunArtifact(b.addTest(.{ .root_module = m })).step);

    // --- Tests de src/gen/ (MCP-Material) ---
    // Artefacto aparte y raiz en src/gen_test_root.zig: ver el comentario de ese fichero.
    // Sin esto, los 7 tests de src/gen/texture/generator_test.zig no se ejecutan nunca.
    const gen_tests_mod = b.createModule(.{
        .root_source_file = b.path("src/gen_test_root.zig"),
        .target = target,
        .optimize = .Debug,
        .pic = true,
    });
    const gen_tests = b.addTest(.{
        .root_module = gen_tests_mod,
    });
    const run_gen_tests = b.addRunArtifact(gen_tests);
    test_step.dependOn(&run_gen_tests.step);

    // --- MCP-Material: zigine-gen CLI (generador procedural) ---
    // Aislado del módulo del engine: solo necesita src/gen, no los drivers.
    // Raiz en src/zigine.zig, NO en src/gen/mod.zig: gen/ necesita ver core/ y scene/,
    // y un modulo con raiz en src/gen/ no puede importar hacia arriba.
    const gen_lib_mod = b.createModule(.{
        .root_source_file = b.path("src/zigine.zig"),
        .target = target,
        .optimize = optimize,
    });
    const gen_exe_mod = b.createModule(.{
        .root_source_file = b.path("tools/gen_main.zig"),
        .target = target,
        .optimize = optimize,
    });
    gen_exe_mod.addImport("zigine", gen_lib_mod);
    const gen_exe = b.addExecutable(.{
        .name = "zigine-gen",
        .root_module = gen_exe_mod,
    });
    b.installArtifact(gen_exe);

    const run_gen_cmd = b.addRunArtifact(gen_exe);
    run_gen_cmd.step.dependOn(b.getInstallStep());
    run_gen_cmd.addPassthruArgs();
    const gen_step = b.step("gen", "Run zigine-gen (MCP-Material CLI)");
    gen_step.dependOn(&run_gen_cmd.step);

    // --- Big-O bench (tamila-bigo): p50/p99 de las operaciones de coste ---
    // Siempre ReleaseFast: en debug todo es 10-50x mas lento y las
    // conclusiones no se transfieren (ver skill references/measurement.md).
    // El engine se importa como modulo aparte con ReleaseFast para que el
    // bench no mida una build Debug del código medido.
    const bench_engine_mod = b.createModule(.{
        .root_source_file = b.path("src/zigine.zig"),
        .target = target,
        .optimize = .ReleaseFast,
    });
    const bench_mod = b.createModule(.{
        .root_source_file = b.path("src/bench/bigo_bench.zig"),
        .target = target,
        .optimize = .ReleaseFast,
    });
    bench_mod.addImport("zigine", bench_engine_mod);
    const bench_exe = b.addExecutable(.{
        .name = "bigo-bench",
        .root_module = bench_mod,
    });
    // Fuera del install por defecto: falta src/bench/bigo_bench.zig.

    const run_bench_cmd = b.addRunArtifact(bench_exe);
    run_bench_cmd.step.dependOn(b.getInstallStep());
    run_bench_cmd.addPassthruArgs();
    const bench_step = b.step("bench", "Run Big-O bench (ReleaseFast, p50/p99)");
    bench_step.dependOn(&run_bench_cmd.step);

    // --- Shader compilation step (offline; uses glslangValidator if available) ---
    const shaders_step = b.step("shaders", "Compile GLSL shaders to SPIR-V (requires glslangValidator)");
    const shader_files = [_][]const u8{
        "shaders/basic.vert",
        "shaders/basic.frag",
        "shaders/grid.vert",
        "shaders/grid.frag",
        "shaders/line.vert",
        "shaders/line.frag",
    };
    inline for (shader_files) |shader| {
        const out_path = b.fmt("zig-out/shaders/bin/{s}.spv", .{
            shader[0 .. shader.len - 5], // strip .vert/.frag/.comp
        });
        const cmd = b.addSystemCommand(&.{
            "glslangValidator",
            "-V",
            "--target-env",
            "vulkan1.3",
            "-o",
            out_path,
            shader,
        });
        shaders_step.dependOn(&cmd.step);
    }
}
