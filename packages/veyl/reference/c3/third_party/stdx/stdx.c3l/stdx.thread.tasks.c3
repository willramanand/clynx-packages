<*
 stdx::thread::tasks: join + first-fault capture over std ThreadPool, and an
 allocation-free `parallel_for`. Not a new pool: work runs on the ThreadPool you pass.

 C3 has no closures: work is a fn pointer plus a `void*` the caller keeps alive until
 the work has finished (`TaskGroup.wait()` returned, or `parallel_for` returned).
*>
module stdx::thread::tasks;
import std::thread, std::atomic, stdx::thread::sync;

<* A task body. A returned fault is captured by the group (first one wins). *>
alias TaskFn = fn void?(void* arg);

<* A `parallel_for` chunk body over indices [begin, end). *>
alias RangeFn = fn void?(sz begin, sz end, void* context);

<* Internal per-spawn record; recycled through the group's free list. *>
struct TaskNode @private
{
	TaskGroup* group;
	TaskFn task;
	void* arg;
	TaskNode* next;
}

<*
 Spawn tasks onto a ThreadPool, then `wait()` for all of them and get the first fault.
 One mutex guards the counter, the first fault and the node free list, so a finished
 task takes it exactly once. Reusable: after `wait()` returns the group accepts new
 spawns and recycles its nodes (no allocation once warmed up).

 Do not call `wait()` from a task running on the same pool when the pool may have no
 free worker for the outstanding tasks (it would wait on queued work forever); use
 `parallel_for` for nested parallelism instead.

 Pool requirements:
 - Spawning from inside a task needs a pool with an unbounded queue
   (`queue_capacity = 0`). With a bounded queue `spawn()` blocks while the queue is
   full; if every worker is a task blocked that way, nothing drains it: deadlock.
 - Shut the pool down with `destroy()` (drains the queue), never `destroy_now()`
   while the group has outstanding tasks: dropped queued tasks never finish, so
   `wait()` hangs forever and their nodes leak.
*>
struct TaskGroup
{
	Allocator allocator;
	ThreadPool* pool;
	Mutex mx;
	ConditionVariable all_done;
	sz outstanding;
	fault first_error;
	TaskNode* free_nodes;
}

<*
 @param [&inout] allocator : "Allocator for task nodes; must outlive the group"
 @param [&inout] pool : "Initialized ThreadPool; must outlive the group"
 @require pool.state != NO_INIT : "ThreadPool not initialized"
 @require !self.mx.is_initialized() : "TaskGroup already initialized"
 @return? thread::INIT_FAILED
*>
fn void? TaskGroup.init(&self, Allocator allocator, ThreadPool* pool)
{
	*self = { .allocator = allocator, .pool = pool };
	self.mx.init()!;
	defer catch self.mx.destroy();
	self.all_done.init()!;
}

<* @return "True between init() and free()." *>
fn bool TaskGroup.is_initialized(&self) @inline => self.mx.is_initialized();

<*
 Free the recycled nodes and the sync objects. Any fault not collected by `wait()`
 is dropped. Safe on a zero value.

 @require !self.is_initialized() || self.pending() == 0 : "tasks still running; call wait() first"
*>
fn void TaskGroup.free(&self)
{
	if (!self.mx.is_initialized()) return;
	TaskNode* node = self.free_nodes;
	while (node)
	{
		TaskNode* next = node.next;
		alloc::free(self.allocator, node);
		node = next;
	}
	self.all_done.destroy();
	self.mx.destroy();
	*self = {};
}

<*
 Queue `task(arg)` on the pool. Blocks only if the pool has a bounded queue that is
 full (std `ThreadPool.add_task`). May be called from inside a task of this group,
 but only on a pool with an unbounded queue (see `TaskGroup`): a bounded queue can
 deadlock once every worker is blocked spawning.

 @param task : "Task body"
 @param [inout] arg : "Passed to task; must stay valid until wait() returns"
 @require self.is_initialized() : "TaskGroup not initialized"
 @require task != null : "task must not be null"
 @return? thread::POOL_SHUTDOWN, thread::POOL_SPAWN_FAILED : "Nothing was queued."
*>
fn void? TaskGroup.spawn(&self, TaskFn task, void* arg = null)
{
	TaskNode* node;
	self.mx.@in_lock()
	{
		node = self.free_nodes;
		if (node) self.free_nodes = node.next;
		self.outstanding++;
	};
	if (!node) node = alloc::new(self.allocator, TaskNode);
	*node = { .group = self, .task = task, .arg = arg };
	if (catch err = self.pool.add_task(&run_task_node, node))
	{
		// Not queued: undo the count and recycle the node.
		finish_node(self, node, {});
		return err~;
	}
}

<*
 Block until every spawned task has finished. Returns the first fault any task
 returned since the previous `wait()` and clears it; the group is reusable after.

 @require self.is_initialized() : "TaskGroup not initialized"
*>
fn void? TaskGroup.wait(&self)
{
	fault err;
	self.mx.@in_lock()
	{
		while (self.outstanding > 0) self.all_done.wait(&self.mx);
		err = self.first_error;
		self.first_error = {};
	};
	if (err) return err~;
}

<*
 @require self.is_initialized() : "TaskGroup not initialized"
 @return "Tasks spawned and not yet finished (a snapshot)."
*>
fn sz TaskGroup.pending(&self)
{
	self.mx.@in_lock()
	{
		return self.outstanding;
	};
}

fn void run_task_node(void* arg) @private
{
	TaskNode* node = arg;
	fault err;
	if (catch e = node.task(node.arg)) err = e;
	finish_node(node.group, node, err);
}

<*
 Record `err`, recycle `node`, drop the count and wake waiters, all under one lock.
 Nothing touches `group` after the unlock: a waiter can only return (and free the
 group) after re-acquiring the mutex, i.e. after this unlock has released it.
*>
fn void finish_node(TaskGroup* group, TaskNode* node, fault err) @private
{
	group.mx.@in_lock()
	{
		if (err && !group.first_error) group.first_error = err;
		node.next = group.free_nodes;
		group.free_nodes = node;
		if (--group.outstanding == 0) group.all_done.broadcast();
	};
}

// --- parallel_for ---------------------------------------------------------------------
//
// Helpers are queued on the pool with an encoded (slot, generation) argument instead of a
// pointer to the caller's stack frame. The slot table is static, so a helper that only
// starts after `parallel_for` returned (pool busy, or nested call from a worker) finds a
// newer generation or a closed slot and exits without touching the caller's frame.
// The caller never waits for queued helpers, only for helpers that already entered, and
// those are running: no deadlock from inside a worker, no lost-wakeup dependency on the
// pool, no heap allocation.
//
// Slot word layout: [ generation : 46 | CLAIMED : 1 | OPEN : 1 | active helpers : 16 ].

const uint SLOT_BITS @private = 6;
const uint SLOT_COUNT @private = 1 << SLOT_BITS;
const ulong ACTIVE_MASK @private = 0xFFFF;
const ulong OPEN @private = 1 << 16;
const ulong CLAIMED @private = 1 << 17;
const uint GEN_SHIFT @private = 18;
// Generation bits that survive the trip through a `void*` argument (all 46 on 64-bit).
const ulong ARG_GEN_MASK @private = (ulong)(uptr::max >> SLOT_BITS);
// Bound on `count`. Every participant (caller + at most ACTIVE_MASK helpers) does at most
// one claim past the end, so `next` peaks below grain * (chunks + participants)
// <= 2 * count + count * (ACTIVE_MASK + 1) < 2^47 * (2^16 + 3) < 2^64: no wrap.
const ulong MAX_COUNT @private = 1ul << 47;

struct ForJob @private
{
	Atomic{ulong} next;      // next unclaimed index
	Atomic{bool} failed;     // set once a chunk faulted: stop claiming
	ulong count;
	ulong grain;
	RangeFn body;
	void* context;
	SpinLock error_lock;
	fault first_error;
}

struct ForSlot @private
{
	Atomic{ulong} word;
	ForJob* job;             // written while CLAIMED && !OPEN, read only by entered helpers
	char[48] pad;            // one slot per cache line
}

ForSlot[SLOT_COUNT] for_slots @private @align(64);

<*
 Run `body` over [0, count) in chunks of `grain` indices, on the calling thread plus up
 to `pool.max_threads` pool workers. Returns when every claimed chunk has finished.
 Allocation-free; safe to call from inside a pool task (nested parallel_for), because
 the caller runs chunks itself and never waits for helpers still in the pool queue.

 Chunks run concurrently and in no particular order. After the first fault no new
 chunks start, so some indices may never run; that fault is returned.
 If the pool rejects helpers (shut down, bounded queue full, spawn failure) the caller
 runs the remaining chunks itself.

 @param [&inout] pool : "Initialized ThreadPool supplying helper threads"
 @param count : "Number of indices"
 @param body : "Chunk body, called with [begin, end)"
 @param [inout] context : "Passed to every body call"
 @param grain : "Indices per chunk; 0 = count / (4 * pool.max_threads), min 1"
 @require pool.state != NO_INIT : "ThreadPool not initialized"
 @require body != null : "body must not be null"
 @require count >= 0 && grain >= 0 : "count and grain must not be negative"
 @require (ulong)count < MAX_COUNT : "count too large (index overshoot must not wrap)"
*>
fn void? parallel_for(ThreadPool* pool, sz count, RangeFn body, void* context = null, sz grain = 0)
{
	if (count == 0) return;
	sz threads = pool.max_threads;
	if (grain == 0) grain = max(count / (4 * threads), (sz)1);
	grain = min(grain, count); // also bounds index overshoot in run_chunks
	sz chunks = count / grain + (count % grain != 0 ? 1 : 0);
	if (chunks == 1) return body(0, count, context);

	ForJob job = { .count = (ulong)count, .grain = (ulong)grain, .body = body, .context = context };
	ForSlot* slot = claim_slot(&job);
	if (!slot)
	{
		// Every slot busy (deeply nested / very many concurrent callers): run serially.
		run_chunks(&job);
		if (job.first_error) return job.first_error~;
		return;
	}
	ulong gen = slot.word.load(RELAXED) >> GEN_SHIFT;
	uptr slot_index = (uptr)(slot - &for_slots[0]);
	void* ticket = (void*)((((uptr)gen & (uptr)ARG_GEN_MASK) << SLOT_BITS) | slot_index);

	// Entered helpers are counted in the 16-bit ACTIVE field: never queue more.
	sz helpers = min(threads, chunks - 1, (sz)ACTIVE_MASK);
	for (sz i = 0; i < helpers; i++)
	{
		// try_add_task never blocks: a full bounded queue just means fewer helpers.
		if (catch pool.try_add_task(&for_helper, ticket)) break;
	}
	run_chunks(&job);
	close_slot(slot);
	if (job.first_error) return job.first_error~;
}

<* @return "A claimed, open slot publishing `job`, or null if every slot is in use." *>
fn ForSlot* claim_slot(ForJob* job) @private
{
	uint start = (uint)((ulong)sync::current_id() % SLOT_COUNT);
	for (uint i = 0; i < SLOT_COUNT; i++)
	{
		ForSlot* slot = &for_slots[(start + i) % SLOT_COUNT];
		ulong word = slot.word.load(RELAXED);
		if (word & (CLAIMED | OPEN | ACTIVE_MASK)) continue;
		// ACQUIRE pairs with the previous owner's RELEASE store in close_slot(): its
		// reads of `slot.job` happen-before our overwrite.
		if (!slot.word.compare_exchange(&word, word | CLAIMED, ACQUIRE, RELAXED)) continue;
		slot.job = job;
		// RELEASE pairs with the helpers' ACQUIRE CAS on entry: `slot.job` and every
		// field of *job are visible to any helper that enters.
		slot.word.store(word | CLAIMED | OPEN, RELEASE);
		return slot;
	}
	return null;
}

<*
 Close the slot and wait for the helpers that already entered. The caller spin-waits
 (cpu_relax, then thread::yield via Backoff) rather than blocking: by now it has run
 out of chunks to claim, so each entered helper is finishing at most one chunk. A very
 long chunk keeps the caller yielding for that chunk's duration.
*>
fn void close_slot(ForSlot* slot) @private
{
	// Clear OPEN: from here no helper can enter. Every helper that did enter is already
	// counted in the word (its increment precedes this RMW in modification order).
	slot.word.and(~OPEN, RELAXED);
	Backoff backoff;
	// ACQUIRE pairs with each helper's RELEASE decrement: everything the helpers did
	// (chunk side effects, first_error) happens-before parallel_for returns.
	ulong word;
	while ((word = slot.word.load(ACQUIRE)) & ACTIVE_MASK) backoff.wait();
	// Bump the generation and free the slot. RELEASE pairs with the next claimer's ACQUIRE CAS.
	slot.word.store(((word >> GEN_SHIFT) + 1) << GEN_SHIFT, RELEASE);
}

fn void for_helper(void* ticket) @private
{
	uptr bits = (uptr)ticket;
	ForSlot* slot = &for_slots[(uint)(bits & (SLOT_COUNT - 1))];
	ulong gen = (ulong)(bits >> SLOT_BITS);
	ulong word = slot.word.load(RELAXED);
	while (true)
	{
		// Stale ticket (slot reused) or caller already closed: never touch the job.
		if (((word >> GEN_SHIFT) & ARG_GEN_MASK) != gen || !(word & OPEN)) return;
		// ACQUIRE pairs with claim_slot's RELEASE store that opened the slot.
		if (slot.word.compare_exchange(&word, word + 1, ACQUIRE, RELAXED)) break;
	}
	run_chunks(slot.job);
	// RELEASE pairs with close_slot's ACQUIRE load: our chunk work is published to the caller.
	slot.word.sub(1, RELEASE);
}

fn void run_chunks(ForJob* job) @private
{
	// Claims need only atomicity (RELAXED): chunk inputs were published before helpers
	// entered, chunk outputs are published by the helper's RELEASE decrement.
	while (!job.failed.load(RELAXED))
	{
		// Each participant overshoots `count` by at most one claim; see MAX_COUNT for why
		// `next` cannot wrap.
		ulong begin = job.next.add(job.grain, RELAXED);
		if (begin >= job.count) return;
		ulong end = min(begin + job.grain, job.count);
		if (catch err = job.body((sz)begin, (sz)end, job.context))
		{
			sync::@lock(&job.error_lock)
			{
				if (!job.first_error) job.first_error = err;
			};
			job.failed.store(true, RELAXED);
			return;
		}
	}
}
