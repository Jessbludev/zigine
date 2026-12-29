// src/render/pipeline.zig - Graphics pipeline descriptor

const std = @import("std");

pub const Topology = enum {
    point_list,
    line_list,
    line_strip,
    triangle_list,
    triangle_strip,
    triangle_fan,
};

pub const PolygonMode = enum {
    fill,
    line,
    point,
};

pub const CullMode = enum {
    none,
    front,
    back,
    front_and_back,
};

pub const CompareOp = enum {
    never,
    less,
    equal,
    less_or_equal,
    greater,
    not_equal,
    greater_or_equal,
    always,
};

pub const BlendOp = enum {
    add,
    subtract,
    reverse_subtract,
    min,
    max,
};

pub const BlendFactor = enum {
    zero,
    one,
    src_color,
    one_minus_src_color,
    dst_color,
    one_minus_dst_color,
    src_alpha,
    one_minus_src_alpha,
    dst_alpha,
    one_minus_dst_alpha,
};

pub const VertexBinding = struct {
    binding: u32,
    stride: u32,
    input_rate: enum { vertex, instance },
};

pub const VertexAttribute = struct {
    location: u32,
    binding: u32,
    format: enum { r32_sfloat, rg32_sfloat, rgb32_sfloat, rgba32_sfloat, rg32_uint },
    offset: u32,
};

pub const PipelineDesc = struct {
    vertex_shader: []const u8,
    fragment_shader: []const u8,
    topology: Topology = .triangle_list,
    polygon_mode: PolygonMode = .fill,
    cull_mode: CullMode = .back,
    front_face: enum { ccw, cw } = .ccw,
    depth_test: bool = true,
    depth_write: bool = true,
    depth_compare: CompareOp = .less,
    blend_enable: bool = false,
    src_color_blend: BlendFactor = .src_alpha,
    dst_color_blend: BlendFactor = .one_minus_src_alpha,
    color_blend_op: BlendOp = .add,
    vertex_bindings: []const VertexBinding = &.{},
    vertex_attributes: []const VertexAttribute = &.{},
    push_constants_size: u32 = 0,
};

pub const Pipeline = struct {
    handle: usize = 0,
    desc: PipelineDesc,
};

test "pipeline defaults" {
    const p = PipelineDesc{
        .vertex_shader = "basic.vert",
        .fragment_shader = "basic.frag",
    };
    try std.testing.expectEqual(Topology.triangle_list, p.topology);
    try std.testing.expect(p.depth_test);
}
