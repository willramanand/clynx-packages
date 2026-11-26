<*
 stdx::thread::sync: thread identity, affinity guard, spin lock, reader/writer lock,
 counting semaphore, wait group and a uniform scoped `@lock` macro.

 Complements std::thread (Mutex, ConditionVariable, OnceFlag); never replaces it.
 Platform halves of RwLock live in stdx.thread.sync.win32.c3 / stdx.thread.sync.posix.c3.
*>
module stdx::thread::sync;
import std::thread, std::atomic, std::time;

excuse { WRONG_THREAD }

<* Process-unique identity of a thread. Never 0, never reused within one process. *>
typedef ThreadId = ulong;

tlocal ulong current_thread_id @private;
Atomic{ulong} last_thread_id @private;

<*
 Identity of the calling thread. The first call on a thread takes the next value
 from a process-wide counter; later calls read a thread-local cache.

 std `thread::current()` cannot serve here: on Win32 it is a pseudo-handle that
 compares equal on every thread.

 @return "A non-zero id unique to the calling thread for the life of the process."
*>
fn ThreadId current_id() @inline
{
	ulong id = current_thread_id;
	if (@likely(id != 0)) return (ThreadId)id;
	return assign_current_id();
}

fn ThreadId assign_current_id() @private @noinline
{
	// RELAXED: only uniqueness is needed and every RMW on one atomic is totally ordered.
	ulong id = last_thread_id.add(1, RELAXED) + 1;
	current_thread_id = id;
	return (ThreadId)id;
}

<*
 Records the thread that owns some state and checks later callers against it.
 Zero value = unbound: `is_current()` is false and `check()` faults on every thread.
 Bind on the owning thread before the guard is shared with other threads.
*>
struct ThreadGuard
{
	ThreadId owner;
}

<* Make the calling thread the owner. *>
fn void ThreadGuard.bind(&self) @inline
{
	self.owner = current_id();
}

<* @return "True once `bind()` has run." *>
fn bool ThreadGuard.is_bound(&self) @inline => self.owner != (ThreadId)0;

<* @return "True if the calling thread is the bound owner." *>
fn bool ThreadGuard.is_current(&self) @inline => self.owner == current_id();

<*
 Always-on affinity check (also in `--safe=no` builds).

 @return? WRONG_THREAD : "The caller is not the bound owner, or the guard is unbound."
*>
fn void? ThreadGuard.check(&self) @inline
{
	if (@unlikely(self.owner != current_id())) return WRONG_THREAD~;
}

<*
 Safe-build-only affinity assertion. Under `--safe=no` the check is compiled out
 entirely (a bare `assert` would instead become an optimizer assumption, i.e. UB
 when violated). Use `check()` where the check must survive optimized builds.
*>
macro void ThreadGuard.assert_current(&self)
{
	$if env::COMPILER_SAFE_MODE:
		assert(self.is_current(), "ThreadGuard: called off the owning thread");
	$endif
}

<*
 Run `@body` while holding `lockable` exclusively; unlocks on every exit path
 (normal end, `return`, rethrown fault). Works with std `Mutex*`, `SpinLock*`,
 `RwLock*` and anything else with `lock()` / `unlock()`. A `void?` result of
 `lock()` is discarded, matching std `Mutex.@in_lock`.

 @require $defined(lockable.lock()) && $defined(lockable.unlock()) : "lockable needs lock() and unlock()"
*>
macro void @lock(lockable; @body)
{
	(void)lockable.lock();
	defer lockable.unlock();
	@body();
}

<* Spin-wait hint: x86 `pause`, aarch64 `yield`, nothing elsewhere. *>
macro void cpu_relax()
{
	$switch:
		$case env::X86_64 ||| env::X86:
			asm("pause");
		$case env::AARCH64:
			asm("yield");
		$default:
	$endswitch
}

<*
 Bounded backoff for spin loops: `cpu_relax()` for the first SPIN_LIMIT calls,
 then `thread::yield()` so a preempted lock holder can run.
*>
struct Backoff
{
	uint spins;
}

const uint SPIN_LIMIT = 64;

<* Wait one step: spin early, yield the time slice later. *>
fn void Backoff.wait(&self) @inline
{
	if (self.spins < SPIN_LIMIT)
	{
		self.spins++;
		cpu_relax();
		return;
	}
	thread::yield();
}

<*
 Test-and-test-and-set spin lock. Zero value = unlocked; no init/destroy.
 For critical sections shorter than ~100 ns with low contention; prefer std Mutex
 otherwise. Not recursive. Waiters spin up to SPIN_LIMIT times, then yield.
*>
struct SpinLock
{
	Atomic{uint} state;
}

<* Acquire the lock, spinning then yielding until it is free. *>
fn void SpinLock.lock(&self) @inline
{
	if (@likely(self.try_lock())) return;
	spin_lock_contended(self);
}

fn void spin_lock_contended(SpinLock* self) @private @noinline
{
	Backoff backoff;
	while (true)
	{
		// Test with a plain load first: waiters share the line read-only instead of
		// bouncing ownership with failed CAS writes.
		while (self.state.load(RELAXED) != 0) backoff.wait();
		if (self.try_lock()) return;
	}
}

<*
 @return "True if the lock was free and is now held by the caller."
*>
fn bool SpinLock.try_lock(&self) @inline
{
	uint expected = 0;
	// ACQUIRE on success pairs with the RELEASE store in unlock(): the previous
	// holder's critical section happens-before ours.
	return self.state.compare_exchange(&expected, 1, ACQUIRE, RELAXED);
}

<*
 @require self.is_locked() : "SpinLock.unlock() on an unlocked lock"
*>
fn void SpinLock.unlock(&self) @inline
{
	// RELEASE pairs with the ACQUIRE CAS in try_lock(): publishes our writes to the next holder.
	self.state.store(0, RELEASE);
}

<* @return "True while some thread holds the lock (a racy snapshot)." *>
fn bool SpinLock.is_locked(&self) @inline => self.state.load(RELAXED) != 0;

<*
 Reader/writer lock over the native primitive (Win32 SRWLOCK, pthread_rwlock_t).
 Many shared holders or one exclusive holder. Not recursive; no upgrade from shared
 to exclusive. `lock()` / `unlock()` are the exclusive pair, so `sync::@lock(&rw)` works.

 No fairness guarantee: SRWLOCK is unfair (no FIFO, either side can starve under
 sustained load) and glibc's default pthread rwlock prefers readers, so a steady
 stream of readers can starve a writer there.
*>
struct RwLock
{
	NativeRwLock native;
	bool initialized;
}

<*
 @require !self.initialized : "RwLock already initialized"
 @return? thread::INIT_FAILED
*>
fn void? RwLock.init(&self)
{
	self.native.init()!;
	self.initialized = true;
}

<* @return "True between init() and destroy()." *>
fn bool RwLock.is_initialized(&self) @inline => self.initialized;

<*
 Release native resources. The lock must not be held. Safe on a zero value.
*>
fn void RwLock.destroy(&self)
{
	if (!self.initialized) return;
	self.native.destroy();
	*self = {};
}

<* @require self.initialized : "RwLock not initialized" *>
fn void RwLock.lock(&self) @inline => self.native.lock();

<*
 @require self.initialized : "RwLock not initialized"
 @return "True if exclusive ownership was taken without blocking."
*>
fn bool RwLock.try_lock(&self) @inline => self.native.try_lock();

<* @require self.initialized : "RwLock not initialized" *>
fn void RwLock.unlock(&self) @inline => self.native.unlock();

<* @require self.initialized : "RwLock not initialized" *>
fn void RwLock.lock_shared(&self) @inline => self.native.lock_shared();

<*
 @require self.initialized : "RwLock not initialized"
 @return "True if shared ownership was taken without blocking."
*>
fn bool RwLock.try_lock_shared(&self) @inline => self.native.try_lock_shared();

<* @require self.initialized : "RwLock not initialized" *>
fn void RwLock.unlock_shared(&self) @inline => self.native.unlock_shared();

<* Run `@body` holding the lock shared; released on every exit path. *>
macro void RwLock.@read(&self; @body)
{
	self.lock_shared();
	defer self.unlock_shared();
	@body();
}

<* Run `@body` holding the lock exclusively; released on every exit path. *>
macro void RwLock.@write(&self; @body)
{
	self.lock();
	defer self.unlock();
	@body();
}

<*
 Counting semaphore (Mutex + ConditionVariable). `release` adds permits,
 `acquire` takes one, blocking while none are available.
*>
struct Semaphore
{
	Mutex mx;
	ConditionVariable cv;
	uint permits;
	uint waiters;   // threads blocked in acquire / acquire_timeout (under mx)
}

<*
 @param permits : "Initial number of available permits"
 @require !self.mx.is_initialized() : "Semaphore already initialized"
 @return? thread::INIT_FAILED
*>
fn void? Semaphore.init(&self, uint permits = 0)
{
	*self = { .permits = permits };
	self.mx.init()!;
	defer catch self.mx.destroy();
	self.cv.init()!;
}

<* @return "True between init() and destroy()." *>
fn bool Semaphore.is_initialized(&self) @inline => self.mx.is_initialized();

<* Release resources. No thread may be waiting. Safe on a zero value. *>
fn void Semaphore.destroy(&self)
{
	if (!self.mx.is_initialized()) return;
	self.cv.destroy();
	self.mx.destroy();
	*self = {};
}

<* @require self.is_initialized() : "Semaphore not initialized" *>
fn void Semaphore.acquire(&self)
{
	self.mx.@in_lock()
	{
		if (self.permits == 0)
		{
			self.waiters++;
			defer self.waiters--;
			while (self.permits == 0) self.cv.wait(&self.mx);
		}
		self.permits--;
	};
}

<*
 @require self.is_initialized() : "Semaphore not initialized"
 @return "True if a permit was taken without blocking."
*>
fn bool Semaphore.try_acquire(&self)
{
	self.mx.@in_lock()
	{
		if (self.permits == 0) return false;
		self.permits--;
		return true;
	};
}

<*
 Take a permit, waiting at most `timeout` (monotonic clock). A zero or negative
 timeout behaves like `try_acquire`.

 @param timeout : "Maximum time to wait"
 @require self.is_initialized() : "Semaphore not initialized"
 @return? thread::WAIT_TIMEOUT : "No permit became available in time."
*>
fn void? Semaphore.acquire_timeout(&self, Duration timeout)
{
	Clock deadline = deadline_after(timeout);
	self.mx.@in_lock()
	{
		if (self.permits == 0)
		{
			self.waiters++;
			defer self.waiters--; // also on the WAIT_TIMEOUT exit, still under the lock
			while (self.permits == 0)
			{
				wait_until_deadline(&self.cv, &self.mx, deadline)!;
			}
		}
		self.permits--;
	};
}

<*
 Add `count` permits and wake waiters.

 @param count : "Permits to add"
 @require self.is_initialized() : "Semaphore not initialized"
 @require count > 0 : "count must be positive"
*>
fn void Semaphore.release(&self, uint count = 1)
{
	self.mx.@in_lock()
	{
		// Always on (also --safe=no): overflow is a caller bug, and the check is one
		// compare under a lock we already hold.
		if (@unlikely(self.permits > uint::max - count)) abort("Semaphore permit overflow");
		self.permits += count;
		if (count == 1)
		{
			self.cv.signal();
		}
		else
		{
			self.cv.broadcast();
		}
	};
}

<*
 @require self.is_initialized() : "Semaphore not initialized"
 @return "Currently available permits (a snapshot)."
*>
fn uint Semaphore.available(&self)
{
	self.mx.@in_lock()
	{
		return self.permits;
	};
}

<*
 @require self.is_initialized() : "Semaphore not initialized"
 @return "Threads currently blocked in acquire() / acquire_timeout() (a snapshot)."
*>
fn uint Semaphore.waiting(&self)
{
	self.mx.@in_lock()
	{
		return self.waiters;
	};
}

<*
 Counts outstanding work; `wait` blocks until the count returns to zero.
 Reusable: once the count is zero, `add` may start a new round.
*>
struct WaitGroup
{
	Mutex mx;
	ConditionVariable cv;
	sz outstanding;
}

<*
 @require !self.mx.is_initialized() : "WaitGroup already initialized"
 @return? thread::INIT_FAILED
*>
fn void? WaitGroup.init(&self)
{
	*self = {};
	self.mx.init()!;
	defer catch self.mx.destroy();
	self.cv.init()!;
}

<* @return "True between init() and destroy()." *>
fn bool WaitGroup.is_initialized(&self) @inline => self.mx.is_initialized();

<* Release resources. No thread may be waiting. Safe on a zero value. *>
fn void WaitGroup.destroy(&self)
{
	if (!self.mx.is_initialized()) return;
	self.cv.destroy();
	self.mx.destroy();
	*self = {};
}

<*
 @param count : "Units of work to add"
 @require self.is_initialized() : "WaitGroup not initialized"
 @require count > 0 : "count must be positive"
*>
fn void WaitGroup.add(&self, sz count = 1)
{
	self.mx.@in_lock()
	{
		self.outstanding += count;
	};
}

<*
 Mark one unit done; wakes every waiter when the count reaches zero. The decrement
 happens under the mutex, so a waiter cannot return (and free the group) before
 this call has released it.

 @require self.is_initialized() : "WaitGroup not initialized"
*>
fn void WaitGroup.done(&self)
{
	self.mx.@in_lock()
	{
		// Always on (also --safe=no): an unmatched done() is a caller bug that would
		// otherwise wrap the count and hang every waiter. One compare under our lock.
		if (@unlikely(self.outstanding == 0)) abort("WaitGroup.done() without matching add()");
		if (--self.outstanding == 0) self.cv.broadcast();
	};
}

<* @require self.is_initialized() : "WaitGroup not initialized" *>
fn void WaitGroup.wait(&self)
{
	self.mx.@in_lock()
	{
		while (self.outstanding > 0) self.cv.wait(&self.mx);
	};
}

<*
 @param timeout : "Maximum time to wait (monotonic clock)"
 @require self.is_initialized() : "WaitGroup not initialized"
 @return? thread::WAIT_TIMEOUT : "Work was still pending when the timeout passed."
*>
fn void? WaitGroup.wait_timeout(&self, Duration timeout)
{
	Clock deadline = deadline_after(timeout);
	self.mx.@in_lock()
	{
		while (self.outstanding > 0)
		{
			wait_until_deadline(&self.cv, &self.mx, deadline)!;
		}
	};
}

<*
 @require self.is_initialized() : "WaitGroup not initialized"
 @return "Outstanding units of work (a snapshot)."
*>
fn sz WaitGroup.pending(&self)
{
	self.mx.@in_lock()
	{
		return self.outstanding;
	};
}

fn Clock deadline_after(Duration timeout) @private @inline
{
	Clock now = clock::now();
	if (timeout <= time::DURATION_ZERO) return now;
	// Saturate instead of wrapping: to_nano() saturates at long::max, and the sum
	// must not pass FAR_FUTURE (long::max) either.
	long nano = (long)timeout.to_nano();
	if (nano >= (long)clock::FAR_FUTURE - (long)now) return clock::FAR_FUTURE;
	return now + (NanoDuration)nano;
}

<*
 One bounded wait on `cv`. Returns WAIT_TIMEOUT once `deadline` has passed; otherwise
 waits (possibly waking spuriously) and returns so the caller re-checks its predicate.
*>
fn void? wait_until_deadline(ConditionVariable* cv, Mutex* mx, Clock deadline) @private
{
	Clock now = clock::now();
	if (now >= deadline) return thread::WAIT_TIMEOUT~;
	Duration left = (deadline - now).to_duration();
	// Native waits have millisecond granularity and truncate; never pass 0 or the
	// loop would spin until the deadline.
	if (left < time::MS) left = time::MS;
	(void)cv.wait_timeout(mx, left);
}
