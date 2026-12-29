// src/render/shader.zig - Shader module loading (SPIR-V or GLSL)
//
// GLSL source -> SPIR-V compilation is done offline via `zig build shaders`
// (uses glslangValidator). The engine loads SPIR-V at runtime.

const std = @import("std");

pub const ShaderStage = enum {
    vertex,
    fragment,
    compute,
    geometry,
    tessellation_control,
    tessellation_eval,
};

pub const ShaderLanguage = enum {
    glsl,
    hlsl,
    spirv,
};

pub const ShaderSource = struct {
    language: ShaderLanguage,
    stage: ShaderStage,
    source: []const u8, // file path or inlined source
    entry_point: []const u8 = "main",
};

pub const ShaderModule = struct {
    handle: usize = 0,
    stage: ShaderStage,
    entry_point: []const u8,
    bytecode: []const u8 = &.{},

    pub fn fromFile(path: []const u8, stage: ShaderStage, allocator: std.mem.Allocator) !ShaderModule {
        const bytecode = try std.fs.cwd().readFileAlloc(allocator, path, 4 * 1024 * 1024);
        return .{
            .handle = 0,
            .stage = stage,
            .entry_point = "main",
            .bytecode = bytecode,
        };
    }
};

test "shader source defaults" {
    const s = ShaderSource{
        .language = .glsl,
        .stage = .vertex,
        .source = "basic.vert",
    };
    try std.testing.expectEqualStrings("main", s.entry_point);
}
