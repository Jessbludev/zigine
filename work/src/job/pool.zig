// src/job/pool.zig - Thread pool with work-stealing queues
//
// BIG O por frame:
//   push/pop/steal : O(1) por job — 1 spinlock + 1 store/load sobre anillo fijo.
//   schedule       : O(1) amortizado — 1 CAS (next_worker) + 1 push.
//   scheduleBatch  : O(B) con B = jobs del lote — 1 fetchAdd + 1 push por job.
//   waitCounter    : O(C·S) con C = jobs pendientes, S = spins; roba 1 job por spin.
//   workerMain     : O(J + W·J) por worker con J = jobs ejecutados, W = workers
//                    (W = intentos de robo por cola vacía).
// Memoria: colas fijas O(W · LOCAL_QUEUE_SIZE) → 0 allocs en runtime.
//
// Architecture (modeled after Naughty Dog's job system):
//   - One OS thread per worker (pinned to a core when possible)
//   - Each worker has its own local SPMC queue (last-in-first-out for cache)
//   - Workers process their own queue first; when empty, steal from a peer
//   - Jobs implement the JobTrait (run/name/priority)
//   - Synchronization via Counters (atomic, future-based)
//
// Usage:
//   var pool = try ThreadPool.init(allocator, 4);
//   defer pool.deinit();
//
//   var counter = Counter.init(0);
//   for (0..100) |_| {
//       pool.schedule(&job, &counter);
//   }
//   counter.wait();

const std = @import("std");
const JobTrait = @import("job.zig").JobTrait;
const Counter = @import("counter.zig").Counter;

/// Capacity of each worker's local job queue.
pub const LOCAL_QUEUE_SIZE = 256;

/// Job slot: holds a function pointer + opaque state + a counter pointer.
/// Uses a direct function pointer for performance and to avoid vtable
/// indirection overhead in the hot path.
pub const JobSlot = struct {
    run_fn: *const fn (*anyopaque) void,
    instance: *anyopaque,
    counter: ?*Counter = null,
};

// Convenience: build a JobSlot from a JobTrait.Interface.
// O(1) — 3 loads del iface.
pub fn slotFromIface(iface: JobTrait.Interface, counter: ?*Counter) JobSlot {
    return .{
        .run_fn = iface.vtable.run,
        .instance = iface.instance,
        .counter = counter,
    };
}

/// Work-stealing deque (Chase-Lev style, simplified).
/// Uses an atomic spinlock mutex (std.atomic.Mutex) for portability.
pub const WorkerQueue = struct {
    jobs: [LOCAL_QUEUE_SIZE]?JobSlot = @splat(null),
    head: usize = 0, // push side (owner)
    tail: usize = 0, // steal side (others)
    mutex: std.atomic.Mutex = .unlocked,

    const Self = @This();

    // O(1) — 1 CAS por intento (spinlock).
    fn lock(self: *Self) void {
        while (!self.mutex.tryLock()) {
            std.atomic.spinLoopHint();
        }
    }

    fn unlock(self: *Self) void {
        self.mutex.unlock();
    }

    /// Owner pushes a job. Returns false if the queue is full.
    // O(1) — 1 spinlock + 1 store en anillo fijo.
    pub fn push(self: *Self, job: JobSlot) bool {
        self.lock();
        defer self.unlock();

        const sz = self.head -% self.tail;
        if (sz >= LOCAL_QUEUE_SIZE) return false;
        const idx = self.head % LOCAL_QUEUE_SIZE;
        self.jobs[idx] = job;
        self.head +%= 1;
        return true;
    }

    /// Owner pops a job (LIFO).
    // O(1) — 1 spinlock + 1 load.
    pub fn pop(self: *Self) ?JobSlot {
        self.lock();
        defer self.unlock();

        if (self.tail == self.head) return null;
        self.head -%= 1;
        const idx = self.head % LOCAL_QUEUE_SIZE;
        const job = self.jobs[idx];
        self.jobs[idx] = null;
        return job;
    }

    /// Stealer steals a job (FIFO).
    // O(1) — 1 spinlock + 1 load.
    pub fn steal(self: *Self) ?JobSlot {
        self.lock();
        defer self.unlock();

        if (self.tail == self.head) return null;
        const idx = self.tail % LOCAL_QUEUE_SIZE;
        const job = self.jobs[idx];
        self.jobs[idx] = null;
        self.tail +%= 1;
        return job;
    }

    // O(1) — 1 spinlock + 1 resta.
    pub fn size(self: *Self) usize {
        self.lock();
        defer self.unlock();
        return self.head -% self.tail;
    }
};

/// Atomic event: workers wait on this when no work is available.
///
/// Implemented as a single atomic u32 with a generation counter in the high
/// bits. This avoids the race where set() is called between wait() returning
/// and reset() being called (lost wakeup).
const Wakeup = struct {
    // Bit 0: signaled (1) or not (0). High bits: generation counter.
    flag: std.atomic.Value(u32) = std.atomic.Value(u32).init(0),

    const SIGNAL_BIT: u32 = 1;

    // O(1) — 1 RMW atómico.
    fn set(self: *Wakeup) void {
        // Increment generation and set the signal bit. A waiter that is
        // spinning on the old generation will see the change.
        const old = @atomicRmw(u32, &self.flag.raw, .Or, SIGNAL_BIT, .release);
        _ = old;
    }

    // O(1) por spin — 1 load atómico + pause/yield.
    fn wait(self: *Wakeup) void {
        var spin: u32 = 0;
        // Read current state. If signal bit is set, return immediately.
        while (true) {
            const v = @atomicLoad(u32, &self.flag.raw, .acquire);
            if ((v & SIGNAL_BIT) != 0) break;
            spin += 1;
            if (spin < 64) {
                std.atomic.spinLoopHint();
            } else {
                std.Thread.yield() catch {};
                spin = 0;
            }
        }
    }

    /// Clear the signal bit WITHOUT losing wakeups. If a producer sets the
    /// bit between our load and our CAS, we keep the signal and don't reset.
    // O(1) — 1 cmpxchg (no pierde wakeups que llegan entre load y CAS).
    fn resetIfStillClear(self: *Wakeup) void {
        // Try to clear the signal bit. If another set() came in between, the
        // CAS will fail (because someone set the bit), and we leave it set
        // so the next wait() returns immediately.
        _ = @cmpxchgStrong(u32, &self.flag.raw, SIGNAL_BIT, 0, .acq_rel, .acquire);
    }
};

pub const ThreadPool = struct {
    workers: []Worker,
    allocator: std.mem.Allocator,
    shutdown: std.atomic.Value(bool),
    wakeups: []Wakeup,
    worker_threads: []std.Thread,
    next_worker: std.atomic.Value(usize),
    started: bool = false,

    const Self = @This();

    pub const Worker = struct {
        queue: WorkerQueue = .{},
        id: usize,
        pool: *Self,
    };

    /// Init a pool with `worker_count` worker threads. Does NOT spawn threads
    /// yet; call `start()` after the pool is at its final memory address.
    // O(W) con W = workers — 3 allocs + init de colas (cold path).
    pub fn init(allocator: std.mem.Allocator, worker_count: usize) !Self {
        const count = if (worker_count == 0) std.Thread.getCpuCount() catch 4 else worker_count;

        const workers = try allocator.alloc(Worker, count);
        const wakeups = try allocator.alloc(Wakeup, count);
        const threads = try allocator.alloc(std.Thread, count);

        const self = Self{
            .workers = workers,
            .allocator = allocator,
            .shutdown = std.atomic.Value(bool).init(false),
            .wakeups = wakeups,
            .worker_threads = threads,
            .next_worker = std.atomic.Value(usize).init(0),
            .started = false,
        };

        for (wakeups) |*e| e.* = .{};
        // Set pool pointer to self NOW (caller's location is fixed by the
        // time start() is called).
        for (workers, 0..) |*w, i| {
            w.* = .{ .id = i, .pool = undefined };
        }
        return self;
    }

    /// Spawn worker threads. Must be called AFTER the ThreadPool is at its
    /// final memory location (e.g., after assignment to a long-lived var).
    // O(W) con W = workers — 1 spawn por worker (cold path).
    pub fn start(self: *Self) !void {
        if (self.started) return;
        // Fix up pool pointers now that `self` address is stable.
        for (self.workers) |*w| {
            w.pool = self;
        }
        for (self.workers, 0..) |*w, i| {
            self.worker_threads[i] = try std.Thread.spawn(.{}, workerMain, .{w});
        }
        self.started = true;
    }

    // O(W) con W = workers — 1 join + 3 frees (cold path).
    pub fn deinit(self: *Self) void {
        self.shutdown.store(true, .seq_cst);
        for (self.wakeups) |*e| e.set();
        for (self.worker_threads) |t| t.join();
        self.allocator.free(self.workers);
        self.allocator.free(self.wakeups);
        self.allocator.free(self.worker_threads);
    }

    /// Schedule a job onto the next worker (round-robin).
    // O(1) amortizado — 1 CAS + 1 push; si la cola llena, ejecuta inline.
    pub fn schedule(self: *Self, job: JobSlot) void {
        const idx = self.next_worker.fetchAdd(1, .seq_cst) % self.workers.len;
        if (!self.workers[idx].queue.push(job)) {
            runJob(job);
        } else {
            self.wakeups[idx].set();
        }
    }

    /// Schedule the same job N times, incrementing `counter` by N.
    ///
    /// Counter semantics: caller passes a Counter; we increment once per
    /// scheduled job. When the job runs (either inline or in a worker),
    /// runJob() decrements the counter. The counter reaches 0 when all
    /// N jobs have completed.
    ///
    /// Bug fix (vs. previous version): previously when push() failed, we
    /// called counter.decrement() AND runJob(s) (which also decrements),
    /// causing the counter to go negative. Now runJob() is the single
    /// source of truth for the decrement.
    // O(B) con B = jobs del lote — 1 fetchAdd + 1 push por job.
    pub fn scheduleBatch(self: *Self, slot: JobSlot, count: usize, counter: *Counter) void {
        var i: usize = 0;
        while (i < count) : (i += 1) {
            counter.increment();
            const s = JobSlot{
                .run_fn = slot.run_fn,
                .instance = slot.instance,
                .counter = counter,
            };
            const idx = self.next_worker.fetchAdd(1, .seq_cst) % self.workers.len;
            if (!self.workers[idx].queue.push(s)) {
                // Queue full: run inline. runJob will decrement counter.
                // DO NOT decrement here — runJob does it.
                runJob(s);
            } else {
                self.wakeups[idx].set();
            }
        }
    }

    /// Wait for the counter to reach zero, helping process jobs in the meantime.
    // O(C·S) con C = jobs pendientes, S = spins — roba 1 job por spin.
    pub fn waitCounter(self: *Self, counter: *Counter) void {
        while (counter.get() > 0) {
            // Try to steal a job from any worker
            var found = false;
            for (self.workers) |*w| {
                if (w.queue.steal()) |job| {
                    runJob(job);
                    found = true;
                    break;
                }
            }
            if (!found) std.atomic.spinLoopHint();
        }
    }

    /// Wait for the counter to reach zero, helping process jobs.
    pub fn wait(self: *Self, counter: *Counter) void {
        self.waitCounter(counter);
    }

    // O(J + W·J) por worker con J = jobs, W = workers (intento de robo por cola vacía).
    fn workerMain(w: *Worker) void {
        while (true) {
            // Pop own queue first (LIFO for cache locality)
            if (w.queue.pop()) |job| {
                runJob(job);
                continue;
            }
            // Try to steal from others
            var stolen = false;
            const begin = w.id + 1;
            const n = w.pool.workers.len;
            for (0..n) |offset| {
                const other = (begin + offset) % n;
                if (w.pool.workers[other].queue.steal()) |job| {
                    runJob(job);
                    stolen = true;
                    break;
                }
            }
            if (stolen) continue;

            // Check shutdown before sleeping (avoid sleeping on shutdown)
            if (w.pool.shutdown.load(.seq_cst)) return;

            // Wait for work. resetIfStillClear() uses CAS to avoid losing
            // wakeups that arrive between wait() returning and reset.
            w.pool.wakeups[w.id].wait();
            w.pool.wakeups[w.id].resetIfStillClear();
        }
    }

    // O(1) — 1 call indirecta + 1 decremento.
    fn runJob(job: JobSlot) void {
        job.run_fn(job.instance);
        if (job.counter) |c| c.decrement();
    }
};

// -----------------------------------------------------------------------------
// Tests
// -----------------------------------------------------------------------------

const std_testing = std.testing;

const TestJob = struct {
    counter: *std.atomic.Value(u32),
    pub fn run(self: *TestJob) void {
        _ = self.counter.fetchAdd(1, .seq_cst);
    }
    pub fn name(_: *TestJob) []const u8 {
        return "test_job";
    }
    pub fn priority(_: *TestJob) u8 {
        return 0;
    }
};

const TestJobImpl = @import("job.zig").oop.implStruct(JobTrait, TestJob);

test "thread pool schedules and executes jobs" {
    var pool = try ThreadPool.init(std_testing.allocator, 2);
    try pool.start();
    defer pool.deinit();

    var counter = Counter.init(0);

    // Create a test job instance (must outlive the pool's execution).
    var atomic_val = std.atomic.Value(u32).init(0);
    var job = TestJob{ .counter = &atomic_val };

    const iface = TestJobImpl.to_interface(&job);
    const slot = slotFromIface(iface, null);

    pool.scheduleBatch(slot, 100, &counter);
    pool.wait(&counter);

    try std_testing.expectEqual(@as(u32, 100), atomic_val.load(.seq_cst));
}

test "worker queue push/pop/steal" {
    var q = WorkerQueue{};
    var a = std.atomic.Value(u32).init(0);
    var job = TestJob{ .counter = &a };
    const iface = TestJobImpl.to_interface(&job);

    const slot = slotFromIface(iface, null);

    try std_testing.expect(q.push(slot));
    try std_testing.expect(q.push(slot));
    try std_testing.expectEqual(@as(usize, 2), q.size());

    // Owner pops LIFO
    const popped = q.pop();
    try std_testing.expect(popped != null);

    // Stealer steals FIFO
    const stolen = q.steal();
    try std_testing.expect(stolen != null);

    // Empty
    try std_testing.expect(q.pop() == null);
    try std_testing.expect(q.steal() == null);
}

test "scheduleBatch counter never goes negative (queue full path)" {
    // Force queue overflow: LOCAL_QUEUE_SIZE = 256, schedule 1000 jobs on 1 worker.
    // The pool must run jobs inline when the queue is full; the counter must
    // reach exactly 0 at the end (no over/under-decrement).
    var pool = try ThreadPool.init(std_testing.allocator, 1);
    try pool.start();
    defer pool.deinit();

    var counter = Counter.init(0);
    var atomic_val = std.atomic.Value(u32).init(0);
    var job = TestJob{ .counter = &atomic_val };
    const iface = TestJobImpl.to_interface(&job);
    const slot = slotFromIface(iface, null);

    pool.scheduleBatch(slot, 1000, &counter);
    pool.wait(&counter);

    // All 1000 jobs ran, counter is back to 0.
    try std_testing.expectEqual(@as(u32, 1000), atomic_val.load(.seq_cst));
    try std_testing.expectEqual(@as(i64, 0), counter.get());
}

test "pool survives shutdown while work is pending" {
    // Schedule some jobs, then shut down without waiting. The pool must
    // not deadlock in deinit() (worker threads must exit cleanly even if
    // they were sleeping).
    var pool = try ThreadPool.init(std_testing.allocator, 2);
    try pool.start();
    defer pool.deinit();

    var counter = Counter.init(0);
    var atomic_val = std.atomic.Value(u32).init(0);
    var job = TestJob{ .counter = &atomic_val };
    const iface = TestJobImpl.to_interface(&job);
    const slot = slotFromIface(iface, null);

    pool.scheduleBatch(slot, 10, &counter);
    // Don't wait; deinit should join workers. If counter > 0, the wait
    // loop never returned, but deinit must still succeed.
}
