// src/zigine.zig - Engine root module
//
// Zigine: minimal optimization-oriented game engine
// - Zig 0.16.0 trait-like OOP (comptime-driven, vtable-free where possible)
// - Vulkan 1.3 backend via C++ driver
// - SDL3 platform layer via C++ driver
// - Thread pool with work stealing
// - Frame graph (parallelizable)
// - Zig-native SIMD math (@Vector), GLSL on GPU

pub const core = struct {
    pub const oop = @import("core/oop.zig");
    pub const class = @import("core/class.zig");
    pub const nullable = @import("core/nullable.zig");
    pub const sealed = @import("core/sealed.zig");
    pub const extend = @import("core/extend.zig");
    pub const result = @import("core/result.zig");
    pub const memory = @import("core/memory.zig");
    pub const log = @import("core/log.zig");
    pub const string = @import("core/string.zig");

    // Re-export commonly used names
    pub const DefineTrait = oop.DefineTrait;
    pub const Trait = oop.Trait;
    pub const implStruct = oop.implStruct;
    pub const TypeId = oop.TypeId;
    pub const PolyList = oop.PolyList;
    pub const Nullable = nullable.Nullable;
    pub const some = nullable.some;
    pub const none = nullable.none;
    pub const Sealed = sealed.Sealed;
    pub const when = sealed.when;
    pub const whenOrDefault = sealed.whenOrDefault;
    pub const extendFn = extend.extend;
    pub const Class = class;
    pub const Result = result.Result;
    pub const ScopedAllocator = memory.ScopedAllocator;
    pub const FrameAllocator = memory.FrameAllocator;
    pub const PoolAllocator = memory.PoolAllocator;
    pub const Interner = string.Interner;
    pub const String = string.String;
};

pub const math = struct {
    pub const vec = @import("math/vec.zig");
    pub const mat = @import("math/mat.zig");
    pub const quat = @import("math/quat.zig");
    pub const aabb = @import("math/aabb.zig");
    pub const transform = @import("math/transform.zig");
    pub const color = @import("math/color.zig");

    pub const Vec2 = vec.Vec2;
    pub const Vec3 = vec.Vec3;
    pub const Vec4 = vec.Vec4;
    pub const IVec3 = vec.IVec3;
    pub const Mat4 = mat.Mat4;
    pub const Quat = quat.Quat;
    pub const AABB = aabb.AABB;
    pub const Transform = transform.Transform;
    pub const Color = color.Color;

    pub const vec2 = vec.vec2;
    pub const vec3 = vec.vec3;
    pub const vec4 = vec.vec4;
    pub const ivec3 = vec.ivec3;
    pub const quat_identity = quat.quat_identity;
    pub const quat_from_axis_angle = quat.quat_from_axis_angle;
    pub const quat_from_euler = quat.quat_from_euler;
    pub const quat_slerp = quat.quat_slerp;
    pub const quat_rotate_vec3 = quat.quat_rotate_vec3;
    pub const quat_normalize = quat.quat_normalize;
    pub const mat4_identity = mat.mat4_identity;
    pub const mat4_perspective = mat.mat4_perspective;
    pub const mat4_ortho = mat.mat4_ortho;
    pub const mat4_look_at = mat.mat4_look_at;
    pub const mat4_translate = mat.mat4_translate;
    pub const mat4_scale = mat.mat4_scale;
    pub const mat4_trs = mat.mat4_trs;
    pub const mat4_mul = mat.mat4_mul;
};

pub const job = struct {
    pub const job_mod = @import("job/job.zig");
    pub const pool = @import("job/pool.zig");
    pub const counter = @import("job/counter.zig");

    pub const JobTrait = job_mod.JobTrait;
    pub const FunctionJob = job_mod.FunctionJob;
    pub const JobFn = job_mod.JobFn;
    pub const JobSlot = pool.JobSlot;
    pub const slotFromIface = pool.slotFromIface;
    pub const WorkerQueue = pool.WorkerQueue;
    pub const ThreadPool = pool.ThreadPool;
    pub const Counter = counter.Counter;

    pub const oop = @import("core/oop.zig");
};

pub const platform = struct {
    pub const window = @import("platform/window.zig");
    pub const input = @import("platform/input.zig");
    pub const events = @import("platform/events.zig");

    pub const Window = window.Window;
    pub const WindowDesc = window.WindowDesc;
    pub const InputState = input.InputState;
    pub const KeyCode = input.KeyCode;
    pub const MouseButton = input.MouseButton;
    pub const Event = events.Event;
    pub const EventDispatcher = events.EventDispatcher;
};

pub const render = struct {
    pub const backend = @import("render/backend.zig");
    pub const device = @import("render/device.zig");
    pub const swapchain = @import("render/swapchain.zig");
    pub const pipeline = @import("render/pipeline.zig");
    pub const buffer = @import("render/buffer.zig");
    pub const image = @import("render/image.zig");
    pub const frame_graph = @import("render/frame_graph.zig");
    pub const renderer = @import("render/renderer.zig");
    pub const shader = @import("render/shader.zig");
    pub const vma = @import("render/vma.zig");

    pub const BackendType = backend.BackendType;
    pub const BackendInfo = backend.BackendInfo;
    pub const FrameStats = backend.FrameStats;
    pub const NullBackend = backend.NullBackend;
    pub const Renderer = renderer.Renderer;
    pub const FrameGraph = frame_graph.FrameGraph;
    pub const Pipeline = pipeline.Pipeline;
    pub const PipelineDesc = pipeline.PipelineDesc;
    pub const Buffer = buffer.Buffer;
    pub const BufferDesc = buffer.BufferDesc;
    pub const Image = image.Image;
    pub const Swapchain = swapchain.Swapchain;
    pub const VmaAllocator = vma.Allocator;
    pub const VmaError = vma.VmaError;
    pub const VmaStats = vma.Stats;
    pub const VmaBufferCreateInfo = vma.BufferCreateInfo;
    pub const VmaBufferInfo = vma.BufferInfo;
    pub const VmaImageCreateInfo = vma.ImageCreateInfo;
    pub const VmaImageInfo = vma.ImageInfo;
    pub const MemoryUsage = vma.MemoryUsage;
};

pub const scene = struct {
    pub const scene_mod = @import("scene/scene.zig");
    pub const node = @import("scene/node.zig");
    pub const camera = @import("scene/camera.zig");
    pub const mesh = @import("scene/mesh.zig");
    pub const transform = @import("scene/transform.zig");

    pub const Scene = scene_mod.Scene;
    pub const Node = node.Node;
    pub const NodeId = node.NodeId;
    pub const Camera = camera.Camera;
    pub const Mesh = mesh.Mesh;
};

pub const asset = struct {
    pub const pipeline = @import("asset/pipeline.zig");
    pub const image_loader = @import("asset/image_loader.zig");
    pub const mesh_loader = @import("asset/mesh_loader.zig");
    pub const vfs = @import("asset/vfs.zig");

    pub const AssetCache = pipeline.AssetCache;
    pub const ImageData = image_loader.ImageData;
    pub const Vfs = vfs;
    pub const VfsError = vfs.VfsError;
    pub const VfsFile = vfs.File;
    pub const VfsStats = vfs.VfsStats;
    pub const VfsFileInfo = vfs.VfsFileInfo;
    pub const MountMode = vfs.MountMode;
};

pub const editor = struct {
    pub const ui = @import("editor/ui.zig");
    pub const inspector = @import("editor/inspector.zig");

    pub const UiContext = ui.UiContext;
    pub const Inspector = inspector.Inspector;
};

/// MCP-Material: pipeline de generacion procedural (texturas, heightmaps, glTF).
/// Re-exportado aqui para que el CLI y el engine compartan un solo modulo raiz.
pub const gen = struct {
    pub const mod = @import("gen/mod.zig");
    pub const texture = mod.texture;
    pub const nodes = mod.nodes;
    pub const heightmap = mod.heightmap;
    pub const gltf = mod.gltf;
    pub const fastnoise = mod.fastnoise;
    pub const import = mod.import;
    pub const joint_table = mod.joint_table;

    // Convenience re-exports (single import path for callers)
    pub const SkinnedVertex = mod.SkinnedVertex;
    pub const ImportedMesh = mod.ImportedMesh;
    pub const JointIndex = mod.JointIndex;
    pub const NodeMap = mod.NodeMap;
    pub const buildJointTable = mod.buildJointTable;
    pub const verifyJointBijection = mod.verifyJointBijection;
};

pub const version = struct {
    pub const major: u32 = 0;
    pub const minor: u32 = 5;
    pub const patch: u32 = 4;
    pub const zig_target = "0.17.1";
};

test {
    _ = @import("core/oop.zig");
    _ = @import("core/class.zig");
    _ = @import("core/nullable.zig");
    _ = @import("core/sealed.zig");
    _ = @import("core/extend.zig");
    _ = @import("core/result.zig");
    _ = @import("core/memory.zig");
    _ = @import("core/log.zig");
    _ = @import("core/string.zig");
    _ = @import("math/vec.zig");
    _ = @import("math/mat.zig");
    _ = @import("math/quat.zig");
    _ = @import("math/aabb.zig");
    _ = @import("math/transform.zig");
    _ = @import("math/color.zig");
    _ = @import("job/pool.zig");
    _ = @import("job/job.zig");
    _ = @import("job/counter.zig");
    _ = @import("platform/window.zig");
    _ = @import("platform/input.zig");
    _ = @import("render/frame_graph.zig");
    _ = @import("asset/vfs.zig");
    _ = @import("render/vma.zig");
    _ = @import("scene/scene.zig");
    _ = @import("asset/pipeline.zig");
    _ = @import("editor/ui.zig");
    _ = @import("gen/mod.zig");
}
pub const hmf = @import("asset/hmf/hmf.zig");
