// Rhift platform interface (PAL) contract. Core + backends reach the OS only through `rhift::pal`; all
// OS-specific code lives in exactly one `rhift::pal::os` module per OS, selected at compile time by `@feat`
// (src/pal/win32/ = WIN32, src/pal/posix/ = POSIX). Every function below forwards statically to `os::` (no fn
// pointers): an OS module that misses a function fails this file's compile for that target (conformance).
// Built with --use-stdlib=no: no `std::` / `stdx::` anywhere under src/ (gate-checked).
module rhift::pal;
import rhift::pal::os;

// ---------------------------------------------------------------------------------------------------------------
// Faults (internal; ABI entry points map them to RhiftStatus).
faultdef OUT_OF_MEMORY, INVALID_ARGUMENT, OS_ERROR, NOT_FOUND;

// ---------------------------------------------------------------------------------------------------------------
// Opaque OS objects: fixed size + alignment on every OS; each OS module asserts its native object fits.
struct Mutex @align(8) { char[64] opaque; }
struct Event @align(8) { char[16] opaque; }
typedef Library = void*;

$assert Mutex::size == 64 && Mutex::alignment == 8;
$assert Event::size == 16 && Event::alignment == 8;

enum WaitResult : char { SIGNALED, TIMEOUT }

const ulong WAIT_INFINITE = ulong::max;

// ---------------------------------------------------------------------------------------------------------------
// Memory. Allocator = host callback hook point (instance desc, 0.3); default = OS heap. Callbacks get the
// alignment and must honour it (or return null). Rhift never calls the OS heap directly: always via an Allocator.
alias AllocFn = fn void*(void* user, usz size, usz alignment);
alias FreeFn = fn void(void* user, void* ptr);

struct Allocator
{
	AllocFn alloc_fn;
	FreeFn free_fn;
	void* user;
}

const usz MAX_ALIGNMENT = 4096;

fn bool is_valid_alignment(usz alignment) @inline => alignment && alignment <= MAX_ALIGNMENT && !(alignment & (alignment - 1));

<*
 Default allocator: OS heap (HeapAlloc / posix_memalign), aligned.
*>
fn Allocator os_allocator() => { .alloc_fn = &os::heap_alloc_aligned, .free_fn = &os::heap_free_aligned, .user = null };

<*
 Allocate `size` bytes aligned to `alignment` (power of two, <= MAX_ALIGNMENT) through `a` (null `a`: INVALID_ARGUMENT).
*>
fn void*? mem_alloc(Allocator* a, usz size, usz alignment)
{
	if (!a || !size ||!is_valid_alignment(alignment) || !a.alloc_fn || !a.free_fn) return INVALID_ARGUMENT~;
	void* p = a.alloc_fn(a.user, size, alignment);
	if (!p) return OUT_OF_MEMORY~;
	if ((uptr)p & (alignment - 1))
	{
		a.free_fn(a.user, p);  // a callback that ignores alignment is a host bug: refuse, never misuse
		return OUT_OF_MEMORY~;
	}
	return p;
}

fn void mem_free(Allocator* a, void* p)
{
	if (p && a && a.free_fn) a.free_fn(a.user, p);  // null free_fn: mem_alloc never succeeded through `a`
}

// Memory intrinsics: lower to llvm.mem* (inline or a call to the host CRT's memcpy/memset/memmove; Rhift never
// defines those symbols, so a host never sees duplicates).
macro void mem_copy(void* dst, void* src, usz len) => $$memcpy(dst, src, len, false, (usz)0, (usz)0);
macro void mem_move(void* dst, void* src, usz len) => $$memmove(dst, src, len, false, (usz)0, (usz)0);
macro void mem_set(void* dst, char value, usz len) => $$memset(dst, value, len, false, (usz)0);

// ---------------------------------------------------------------------------------------------------------------
// Atomics: C3 builtins, ordering always explicit (no defaults). Ordinals match the LLVM orderings c3c expects.
enum Ordering : int { NOT_ATOMIC, UNORDERED, RELAXED, ACQUIRE, RELEASE, ACQ_REL, SEQ_CST }

// Orderings LLVM rejects (UB / verifier error) are compile errors here: no RELEASE / ACQ_REL load, no ACQUIRE /
// ACQ_REL store, CAS failure ordering a load ordering no stronger than success; never NOT_ATOMIC / UNORDERED.
macro bool @is_atomic(Ordering $o) @const => $o != Ordering.NOT_ATOMIC && $o != Ordering.UNORDERED;
macro atomic_load(ptr, Ordering $order)
{
	$assert @is_atomic($order) && $order != Ordering.RELEASE && $order != Ordering.ACQ_REL : "atomic_load: invalid ordering";
	return $$atomic_load(ptr, false, $order.ordinal, 0);
}
macro void atomic_store(ptr, value, Ordering $order)
{
	$assert @is_atomic($order) && $order != Ordering.ACQUIRE && $order != Ordering.ACQ_REL : "atomic_store: invalid ordering";
	$$atomic_store(ptr, ($Typeof(*ptr))value, false, $order.ordinal, 0);
}
macro atomic_fetch_add(ptr, value, Ordering $order)
{
	$assert @is_atomic($order) : "atomic_fetch_add: invalid ordering";
	return $$atomic_fetch_add(ptr, ($Typeof(*ptr))value, false, $order.ordinal, $Typeof(*ptr)::size);
}
macro atomic_fetch_sub(ptr, value, Ordering $order)
{
	$assert @is_atomic($order) : "atomic_fetch_sub: invalid ordering";
	return $$atomic_fetch_sub(ptr, ($Typeof(*ptr))value, false, $order.ordinal, $Typeof(*ptr)::size);
}
<*
 Strong CAS; returns the value seen at *ptr (== expected on success).
*>
macro atomic_cas(ptr, expected, desired, Ordering $success, Ordering $failure)
{
	$assert @is_atomic($success) : "atomic_cas: invalid success ordering";
	$assert $failure == Ordering.RELAXED
		|| ($failure == Ordering.ACQUIRE && $success != Ordering.RELAXED && $success != Ordering.RELEASE)
		|| ($failure == Ordering.SEQ_CST && $success == Ordering.SEQ_CST) : "atomic_cas: failure ordering invalid or stronger than success";
	return $$compare_exchange(ptr, ($Typeof(*ptr))expected, ($Typeof(*ptr))desired, false, false, $success.ordinal, $failure.ordinal, 0);
}
macro void atomic_fence(Ordering $order)
{
	$assert $order == Ordering.ACQUIRE || $order == Ordering.RELEASE || $order == Ordering.ACQ_REL || $order == Ordering.SEQ_CST : "atomic_fence: invalid ordering";
	$$fence($order.ordinal);
}

// ---------------------------------------------------------------------------------------------------------------
// Mutex (non-recursive; SRWLOCK / pthread_mutex_t). init before use, destroy after.
fn void Mutex.init(&self) => os::mutex_init(self);
fn void Mutex.destroy(&self) => os::mutex_destroy(self);
fn void Mutex.lock(&self) @inline => os::mutex_lock(self);
fn bool Mutex.try_lock(&self) @inline => os::mutex_try_lock(self);
fn void Mutex.unlock(&self) @inline => os::mutex_unlock(self);

// ---------------------------------------------------------------------------------------------------------------
// Threads + time.
fn ulong thread_id() @inline => os::thread_id();

// Per-thread token (H.1 A5). An OS thread id is reused once its thread exits, so an id check lets a new thread pass
// for a dead one. The token is a process-wide 64-bit counter value taken on a thread's first call and kept in an OS
// TLS slot (TlsAlloc / pthread key): never reissued, never 0. Not compiler `tlocal`: on Linux that pulls
// __tls_get_addr (ld-linux NEEDED). The slot is allocated once, lock-free: racing first callers each allocate, one
// CAS wins, losers free theirs. Never freed after: a token must stay valid while any instance or pool lives, and
// freeing at last instance destroy would race a concurrent first call; cost = one OS TLS slot per loaded Rhift.
uint tls_slot_plus1 @private;   // slot + 1; 0 = none yet
ulong token_counter @private;

<*
 Nonzero token unique to the calling thread for the process lifetime (never reused after the thread exits).
 0 = no token (OS TLS slots exhausted, or the per-thread store failed); callers must refuse, never compare 0s.
*>
fn ulong thread_token()
{
	uint s1 = atomic_load(&tls_slot_plus1, ACQUIRE);
	if (!s1)
	{
		uint fresh;
		if (!os::tls_slot_alloc(&fresh)) return 0;
		uint seen = atomic_cas(&tls_slot_plus1, 0, fresh + 1, ACQ_REL, ACQUIRE);
		if (seen)
		{
			os::tls_slot_free(fresh);  // lost the race: use the winner's
			s1 = seen;
		}
		else
		{
			s1 = fresh + 1;
		}
	}
	uint slot = s1 - 1;
	ulong t = (ulong)(uptr)os::tls_get(slot);
	if (t) return t;
	t = atomic_fetch_add(&token_counter, 1, RELAXED) + 1;
	if (!os::tls_set(slot, (void*)(uptr)t)) return 0;
	return t;
}
<*
 Monotonic nanoseconds (QPC / CLOCK_MONOTONIC); arbitrary epoch, never goes backwards.
*>
fn ulong time_now_ns() @inline => os::time_now_ns();
<*
 Sleep the calling thread about `ms` milliseconds (Sleep / poll; a signal may end it early). For bounded backoff
 where no wait object exists; never a substitute for waiting on one.
*>
fn void sleep_ms(uint ms) => os::sleep_ms(ms);

// ---------------------------------------------------------------------------------------------------------------
// Wait objects (fence waits, waitable swapchain export). Auto-reset unless `manual_reset`.
fn void? Event.init(&self, bool manual_reset) => os::event_init(self, manual_reset);
fn void Event.destroy(&self) => os::event_destroy(self);
fn void? Event.signal(&self) => os::event_signal(self);
fn void? Event.reset(&self) => os::event_reset(self);
<*
 Wait up to `timeout_ns` (WAIT_INFINITE = forever; rounded up to the OS tick unit).
*>
fn WaitResult? Event.wait(&self, ulong timeout_ns) => os::event_wait(self, timeout_ns);
<*
 OS handle for APIs that signal it directly (HANDLE for ID3D12Fence::SetEventOnCompletion; eventfd on POSIX).
*>
fn void* Event.native(&self) @inline => os::event_native(self);
<*
 Foreign OS wait handle (Windows HANDLE another API made, e.g. a DXGI frame-latency waitable object): wait up to
 `timeout_ns` (as Event.wait; a successful wait on a semaphore takes one count) / close it. POSIX: OS_ERROR / no-op.
*>
fn WaitResult? handle_wait(void* handle, ulong timeout_ns) => os::handle_wait(handle, timeout_ns);
fn void handle_close(void* handle) => os::handle_close(handle);

// ---------------------------------------------------------------------------------------------------------------
// Dynamic libraries. `name` is NUL-terminated UTF-8, <= MAX_PATH_BYTES: either a bare file name (searched in the
// application dir + system dirs, never the cwd: no DLL planting) or an absolute path. Relative paths (any `/`, `\`
// or `:`, or `.` / `..`) are refused: they would resolve against the cwd (`C:x.dll` is drive-relative).
const usz MAX_PATH_BYTES = 1024;

fn Library? lib_open(char* name)
{
	if (!name || !name[0]) return INVALID_ARGUMENT~;
	usz len = 0;
	bool separator = false;
	while (name[len])
	{
		if (name[len] == '/' || name[len] == '\\' || name[len] == ':') separator = true;
		if (++len > MAX_PATH_BYTES) return INVALID_ARGUMENT~;
	}
	bool dots = name[0] == '.' && (len == 1 || (len == 2 && name[1] == '.'));
	if ((separator || dots) && !os::path_is_absolute(name)) return INVALID_ARGUMENT~;
	return os::lib_open(name);
}
fn void* lib_symbol(Library lib, char* name) => os::lib_symbol(lib, name);
fn void lib_close(Library lib) => os::lib_close(lib);
<*
 True while the library `name` (as lib_open; same name rules, invalid -> false) is still mapped in this process,
 whoever holds it. Never loads it and never changes its reference count (GetModuleHandleExW UNCHANGED_REFCOUNT;
 dlopen RTLD_NOLOAD + dlclose). A snapshot: another thread may load / unload it right after.
*>
fn bool lib_resident(char* name)
{
	if (!name || !name[0]) return false;
	usz len = 0;
	while (name[len])
	{
		if (++len > MAX_PATH_BYTES) return false;
	}
	return os::lib_resident(name);
}

// ---------------------------------------------------------------------------------------------------------------
// Debug output. debug_write → debugger (OutputDebugStringA / stderr on POSIX); stderr_write → process stderr
// (panic path + test hosts only; a library never writes stderr otherwise). Both bounded, never allocate.
fn void debug_write(char[] text) => os::debug_write(text);
fn void stderr_write(char[] text) => os::stderr_write(text);

// ---------------------------------------------------------------------------------------------------------------
// Trap (explicit abort; also the tail of the panic hook in src/pal/panic.c3).
<*
 Break into an attached debugger, then terminate via an illegal instruction (exit 0xC000001D / SIGILL).
*>
fn void trap()
{
	if (os::debugger_present()) $$breakpoint();
	$$trap();
}
