// src/asset/vfs.zig - Virtual File System (PhysicsFS-backed)
//
// Provides transparent asset access: develop with loose files, ship with
// a single .zip / .pak without code changes.
//
// When PhysicsFS is not available, falls back to direct stdio (loose files).
// The API is identical either way.
//
// Usage:
//   try vfs.init(null);
//   defer vfs.shutdown();
//
//   try vfs.mount("assets/", "/", .prepend);
//   try vfs.mount("assets.pak", "/", .append);
//
//   if (vfs.exists("/textures/wall.png")) {
//       var file = try vfs.openRead("/textures/wall.png");
//       defer file.close();
//       const bytes = try file.readAllAlloc(allocator, 4 * 1024 * 1024);
//       defer allocator.free(bytes);
//       // ... use bytes
//   }

// BIG O (startup / carga de assets; no por frame):
//   mount/unmount   : O(1) syscall — una vez por volumen (cold path).
//   exists/info     : O(1) syscall + O(L) copia de la clave, L = bytes del path.
//   openRead/Write   : O(1) syscall + O(L).
//   read/write       : O(bytes) — dominado por I/O, no por CPU.
//   readAllAlloc     : O(bytes) con reallocs O(log₂(bytes/4096)) por crecimiento
//                      geométrico del buffer.

const std = @import("std");

extern "C" fn zigine_vfs_init(argv0: ?[*:0]const u8) bool;
extern "C" fn zigine_vfs_shutdown() void;
extern "C" fn zigine_vfs_stats() VfsStats;
extern "C" fn zigine_vfs_mount(path: [*:0]const u8, mount_point: [*:0]const u8, append: c_int) bool;
extern "C" fn zigine_vfs_unmount(path: [*:0]const u8) bool;
extern "C" fn zigine_vfs_exists(path: [*:0]const u8) bool;
extern "C" fn zigine_vfs_is_directory(path: [*:0]const u8) bool;
extern "C" fn zigine_vfs_file_size(path: [*:0]const u8) i64;
extern "C" fn zigine_vfs_info(path: [*:0]const u8) VfsFileInfoC;
extern "C" fn zigine_vfs_open_read(path: [*:0]const u8) ?*anyopaque;
extern "C" fn zigine_vfs_open_write(path: [*:0]const u8) ?*anyopaque;
extern "C" fn zigine_vfs_close(f: *anyopaque) void;
extern "C" fn zigine_vfs_read(f: *anyopaque, buf: [*]u8, len: u64) i64;
extern "C" fn zigine_vfs_write(f: *anyopaque, buf: [*]const u8, len: u64) i64;
extern "C" fn zigine_vfs_seek(f: *anyopaque, offset: i64) bool;
extern "C" fn zigine_vfs_tell(f: *anyopaque) i64;
extern "C" fn zigine_vfs_eof(f: *anyopaque) bool;

pub const VfsStats = extern struct {
    total_bytes_read: i64,
    total_files_opened: i64,
    total_bytes_allocated: i64,
};

pub const VfsFileInfoC = extern struct {
    exists: bool,
    size: i64,
    is_directory: bool,
};

pub const VfsFileInfo = struct {
    exists: bool,
    size: i64,
    is_directory: bool,
};

pub const MountMode = enum(c_int) {
    prepend = 0, // higher priority
    append = 1, // lower priority
};

pub const VfsError = error{
    NotInitialized,
    PathTooLong,
    FileNotFound,
    OpenFailed,
    ReadFailed,
    WriteFailed,
    SeekFailed,
    OutOfMemory,
};

/// Initialize the VFS. Pass null argv0 if PhysicsFS is not vendored.
pub fn init(argv0: ?[]const u8) VfsError!void {
    var buf: [256]u8 = undefined;
    var ptr: ?[*:0]const u8 = null;
    if (argv0) |s| {
        if (s.len >= buf.len) return error.PathTooLong;
        @memcpy(buf[0..s.len], s);
        buf[s.len] = 0;
        ptr = @ptrCast(&buf);
    }
    if (!zigine_vfs_init(ptr)) return error.NotInitialized;
}

pub fn shutdown() void {
    zigine_vfs_shutdown();
}

pub fn stats() VfsStats {
    return zigine_vfs_stats();
}

/// Mount a directory or archive at `mount_point`.
pub fn mount(path: []const u8, mount_point: []const u8, mode: MountMode) VfsError!void {
    var p_buf: [512]u8 = undefined;
    var m_buf: [512]u8 = undefined;
    if (path.len >= p_buf.len) return error.PathTooLong;
    if (mount_point.len >= m_buf.len) return error.PathTooLong;
    @memcpy(p_buf[0..path.len], path);
    p_buf[path.len] = 0;
    @memcpy(m_buf[0..mount_point.len], mount_point);
    m_buf[mount_point.len] = 0;
    if (!zigine_vfs_mount(@ptrCast(&p_buf), @ptrCast(&m_buf), @intFromEnum(mode))) {
        return error.OpenFailed;
    }
}

pub fn unmount(path: []const u8) VfsError!void {
    var p_buf: [512]u8 = undefined;
    if (path.len >= p_buf.len) return error.PathTooLong;
    @memcpy(p_buf[0..path.len], path);
    p_buf[path.len] = 0;
    _ = zigine_vfs_unmount(@ptrCast(&p_buf));
}

pub fn exists(path: []const u8) bool {
    var buf: [512]u8 = undefined;
    if (path.len >= buf.len) return false;
    @memcpy(buf[0..path.len], path);
    buf[path.len] = 0;
    return zigine_vfs_exists(@ptrCast(&buf));
}

pub fn isDirectory(path: []const u8) bool {
    var buf: [512]u8 = undefined;
    if (path.len >= buf.len) return false;
    @memcpy(buf[0..path.len], path);
    buf[path.len] = 0;
    return zigine_vfs_is_directory(@ptrCast(&buf));
}

pub fn fileSize(path: []const u8) i64 {
    var buf: [512]u8 = undefined;
    if (path.len >= buf.len) return -1;
    @memcpy(buf[0..path.len], path);
    buf[path.len] = 0;
    return zigine_vfs_file_size(@ptrCast(&buf));
}

pub fn info(path: []const u8) VfsFileInfo {
    var buf: [512]u8 = undefined;
    if (path.len >= buf.len) return .{ .exists = false, .size = -1, .is_directory = false };
    @memcpy(buf[0..path.len], path);
    buf[path.len] = 0;
    const c = zigine_vfs_info(@ptrCast(&buf));
    return .{
        .exists = c.exists,
        .size = c.size,
        .is_directory = c.is_directory,
    };
}

/// Opaque file handle.
pub const File = struct {
    handle: *anyopaque,

    const Self = @This();

    pub fn close(self: *Self) void {
        zigine_vfs_close(self.handle);
    }

    pub fn read(self: *Self, buf: []u8) VfsError!usize {
        const n = zigine_vfs_read(self.handle, buf.ptr, buf.len);
        if (n < 0) return error.ReadFailed;
        return @intCast(n);
    }

    pub fn write(self: *Self, buf: []const u8) VfsError!usize {
        const n = zigine_vfs_write(self.handle, buf.ptr, buf.len);
        if (n < 0) return error.WriteFailed;
        return @intCast(n);
    }

    pub fn seek(self: *Self, offset: i64) VfsError!void {
        if (!zigine_vfs_seek(self.handle, offset)) return error.SeekFailed;
    }

    pub fn tell(self: *Self) i64 {
        return zigine_vfs_tell(self.handle);
    }

    pub fn eof(self: *Self) bool {
        return zigine_vfs_eof(self.handle);
    }

    /// Read up to `max_size` bytes into a freshly allocated buffer.
    pub fn readAllAlloc(self: *Self, allocator: std.mem.Allocator, max_size: usize) VfsError![]u8 {
        // Try to grow buffer as needed.
        var buf = try allocator.alloc(u8, 4096);
        var total: usize = 0;
        while (true) {
            if (total == buf.len) {
                if (buf.len * 2 > max_size) {
                    if (buf.len < max_size) {
                        buf = try allocator.realloc(buf, max_size);
                    } else {
                        return error.OutOfMemory;
                    }
                } else {
                    buf = try allocator.realloc(buf, buf.len * 2);
                }
            }
            const n = try self.read(buf[total..]);
            if (n == 0) break;
            total += n;
        }
        return allocator.realloc(buf, total) catch buf[0..total];
    }
};

pub fn openRead(path: []const u8) VfsError!File {
    var buf: [512]u8 = undefined;
    if (path.len >= buf.len) return error.PathTooLong;
    @memcpy(buf[0..path.len], path);
    buf[path.len] = 0;
    const h = zigine_vfs_open_read(@ptrCast(&buf)) orelse return error.FileNotFound;
    return .{ .handle = h };
}

pub fn openWrite(path: []const u8) VfsError!File {
    var buf: [512]u8 = undefined;
    if (path.len >= buf.len) return error.PathTooLong;
    @memcpy(buf[0..path.len], path);
    buf[path.len] = 0;
    const h = zigine_vfs_open_write(@ptrCast(&buf)) orelse return error.OpenFailed;
    return .{ .handle = h };
}

/// Convenience: read entire file into freshly allocated buffer.
pub fn readEntireFile(allocator: std.mem.Allocator, path: []const u8) VfsError![]u8 {
    var f = try openRead(path);
    defer f.close();
    return f.readAllAlloc(allocator, 64 * 1024 * 1024);
}

// -----------------------------------------------------------------------------
// Tests
// -----------------------------------------------------------------------------

const testing = std.testing;

test "vfs init + shutdown" {
    try init(null);
    defer shutdown();
    const s = stats();
    try testing.expectEqual(@as(i64, 0), s.total_bytes_read);
}

test "vfs path too long" {
    try init(null);
    defer shutdown();
    var long_buf: [600]u8 = undefined;
    @memset(&long_buf, 'a');
    const long_path = long_buf[0..];
    const result = mount(long_path, "/", .prepend);
    try testing.expectError(error.PathTooLong, result);
}

test "vfs file info on non-existent" {
    try init(null);
    defer shutdown();
    const i = info("nonexistent_file_for_zigine_test.txt");
    try testing.expect(!i.exists);
    try testing.expectEqual(@as(i64, -1), i.size);
}
