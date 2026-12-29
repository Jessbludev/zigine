// src/platform/events.zig - Event dispatch (observer pattern, trait-based)

const std = @import("std");
const oop = @import("../core/oop.zig");

pub const Event = struct {
    kind: enum {
        window_resize,
        window_close,
        key,
        mouse,
        focus,
    },
    a: u32 = 0,
    b: u32 = 0,
    c: u32 = 0,
    d: u32 = 0,
};

pub const EventListener = oop.DefineTrait(struct {
    on_event: *const fn (*anyopaque, *const Event) bool,
});

pub const EventDispatcher = struct {
    listeners: std.ArrayList(EventListener.Interface),
    allocator: std.mem.Allocator,

    const Self = @This();

    pub fn init(allocator: std.mem.Allocator) Self {
        return .{ .listeners = .empty, .allocator = allocator };
    }

    pub fn deinit(self: *Self) void {
        self.listeners.deinit(self.allocator);
    }

    pub fn add(self: *Self, listener: EventListener.Interface) !void {
        try self.listeners.append(self.allocator, listener);
    }

    pub fn dispatch(self: *Self, ev: *const Event) void {
        for (self.listeners.items) |l| {
            if (l.call("on_event", .{ev})) break; // stop if consumed
        }
    }
};

const TestListener = struct {
    received: *u32,
    pub fn onEvent(self: *TestListener, ev: *const Event) bool {
        _ = ev;
        self.received.* += 1;
        return false;
    }
};

const TestListenerImpl = oop.implStruct(EventListener, TestListener);

test "event dispatcher" {
    var dispatcher = EventDispatcher.init(std.testing.allocator);
    defer dispatcher.deinit();

    var count: u32 = 0;
    var l = TestListener{ .received = &count };
    try dispatcher.add(TestListenerImpl.to_interface(&l));

    const ev = Event{ .kind = .key };
    dispatcher.dispatch(&ev);
    dispatcher.dispatch(&ev);

    try std.testing.expectEqual(@as(u32, 2), count);
}
