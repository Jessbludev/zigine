// src/job/job.zig - Job interface (trait) + Job abstraction
//
// A Job is the unit of work for the ThreadPool. Jobs implement the Job trait
// (run + optionally priority + cancel). The pool steals jobs from other
// workers when its own queue is empty.

const std = @import("std");
const oop = @import("../core/oop.zig");
/// VTable for the Job trait.
pub const JobTrait = oop.DefineTrait(struct {
    run: *const fn (*anyopaque) void,
    name: *const fn (*anyopaque) []const u8,
    priority: *const fn (*anyopaque) u8,
});

/// A simple closure-based job.
pub fn FunctionJob(comptime Ctx: type) type {
    return struct {
        ctx: Ctx,
        func: *const fn (Ctx) void,
        name: []const u8 = "function",

        const Self = @This();

        pub fn run(self: *Self) void {
            self.func(self.ctx);
        }

        pub fn nameFn(self: *Self) []const u8 {
            return self.name;
        }

        pub fn priority(_: *Self) u8 {
            return 0;
        }
    };
}

pub fn FunctionJobImpl(comptime Ctx: type) type {
    return oop.implStruct(JobTrait, FunctionJob(Ctx));
}

/// Lambda-style job creation. Use:
///   var job = try JobFn.create(allocator, ctx, struct { fn run(c: MyCtx) void { ... } }.run);
pub const JobFn = struct {
    pub fn create(
        allocator: std.mem.Allocator,
        ctx: anytype,
        func: anytype,
    ) !*FunctionJob(@TypeOf(ctx)) {
        const Ctx = @TypeOf(ctx);
        const job = try allocator.create(FunctionJob(Ctx));
        job.* = .{ .ctx = ctx, .func = func };
        return job;
    }
};

test "function job runs" {
    const Counter = struct { value: u32 };
    var counter = Counter{ .value = 0 };
    const ctx = &counter;

    const fn_struct = struct {
        fn run(c: *@TypeOf(ctx.*)) void {
            c.value += 1;
        }
    };

    var job = FunctionJob(@TypeOf(ctx)){
        .ctx = ctx,
        .func = fn_struct.run,
    };
    job.run();
    try std.testing.expectEqual(@as(u32, 1), counter.value);

    var impl = FunctionJobImpl(@TypeOf(ctx)).to_interface(&job);
    impl.call("run", .{});
    try std.testing.expectEqual(@as(u32, 2), counter.value);
    try std.testing.expectEqualStrings("function", impl.call("name", .{}));
}
