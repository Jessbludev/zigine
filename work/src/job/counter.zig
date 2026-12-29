// src/job/counter.zig - Atomic counter for job synchronization
//
// BIG O: wait/waitTimeout son O(C·S) con C = valor del contador, S = spins
// (roba 1 decremento por spin); increment/decrement/get son O(1) atómicos.
//
// A Counter is the primary sync primitive for jobs:
//   - increment when scheduling N jobs
//   - decrement when each completes
//   - wait() blocks until 0

const std = @import("std");

pub const Counter = struct {
    value: std.atomic.Value(i64),

    const Self = @This();

    pub fn init(initial: i64) Self {
        return .{ .value = std.atomic.Value(i64).init(initial) };
    }

    pub fn increment(self: *Self) void {
        _ = self.value.fetchAdd(1, .seq_cst);
    }

    pub fn decrement(self: *Self) void {
        _ = self.value.fetchSub(1, .seq_cst);
    }

    pub fn get(self: *Self) i64 {
        return self.value.load(.seq_cst);
    }

    pub fn isZero(self: *Self) bool {
        return self.get() == 0;
    }

    /// Spin-wait until value reaches zero. Yields CPU between checks.
    // O(C·S) con C = valor inicial del contador, S = spins — 1 load por spin.
    pub fn wait(self: *Self) void {
        var spin: u32 = 0;
        while (self.get() > 0) {
            spin += 1;
            if (spin < 16) {
                std.atomic.spinLoopHint();
            } else {
                std.Thread.yield() catch {};
                spin = 0;
            }
        }
    }

    /// Wait with timeout in nanoseconds. Returns true if zero reached.
    // O(C·S) acotado por el timeout — 1 load + 1 clock por spin.
    pub fn waitTimeout(self: *Self, ns: u64) bool {
        const start = std.time.milliTimestamp();
        var spin: u32 = 0;
        while (self.get() > 0) {
            const elapsed_ms = std.time.milliTimestamp() - start;
            if (@as(u64, @intCast(elapsed_ms)) >= (ns + 999_999) / 1_000_000) return false;
            spin += 1;
            if (spin < 16) {
                std.atomic.spinLoopHint();
            } else {
                std.Thread.yield() catch {};
                spin = 0;
            }
        }
        return true;
    }
};

test "counter increment/decrement" {
    var c = Counter.init(0);
    c.increment();
    c.increment();
    try std.testing.expectEqual(@as(i64, 2), c.get());
    c.decrement();
    try std.testing.expectEqual(@as(i64, 1), c.get());
}

test "counter wait returns immediately when zero" {
    var c = Counter.init(0);
    c.wait();
    try std.testing.expect(c.isZero());
}

test "counter waitTimeout returns false when not zero" {
    var c = Counter.init(1);
    const reached = c.waitTimeout(1_000_000); // 1ms
    try std.testing.expect(!reached);
}
