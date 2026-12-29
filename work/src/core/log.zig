// src/core/log.zig - Leveled logging with categories

const std = @import("std");

pub const Level = enum(u3) {
    trace = 0,
    debug = 1,
    info = 2,
    warn = 3,
    err = 4,
    fatal = 5,
};

pub var min_level: Level = .info;

pub fn setLevel(l: Level) void {
    min_level = l;
}

pub fn trace(comptime fmt: []const u8, args: anytype) void {
    log(.trace, fmt, args);
}
pub fn debug(comptime fmt: []const u8, args: anytype) void {
    log(.debug, fmt, args);
}
pub fn info(comptime fmt: []const u8, args: anytype) void {
    log(.info, fmt, args);
}
pub fn warn(comptime fmt: []const u8, args: anytype) void {
    log(.warn, fmt, args);
}
pub fn err(comptime fmt: []const u8, args: anytype) void {
    log(.err, fmt, args);
}
pub fn fatal(comptime fmt: []const u8, args: anytype) noreturn {
    log(.fatal, fmt, args);
    @panic("fatal error");
}

pub fn log(level: Level, comptime fmt: []const u8, args: anytype) void {
    if (@intFromEnum(level) < @intFromEnum(min_level)) return;

    const prefix = switch (level) {
        .trace => "[T]",
        .debug => "[D]",
        .info => "[I]",
        .warn => "[W]",
        .err => "[E]",
        .fatal => "[F]",
    };

    std.debug.print("{s} " ++ fmt ++ "\n", .{prefix} ++ args);
}

test "level filtering" {
    const saved = min_level;
    defer min_level = saved;

    setLevel(.warn);
    log(.info, "this should not print", .{});
    log(.err, "this should print", .{});
}
