// No-stdlib probe checks (M0 step 0.2b, items 1 + 2): built with --use-stdlib=no next to src/**, run in safe and
// --safe=no -O3. Exported as `rhift_nostd_selftest` (static lib → C /MT host + C3 stdlib host link it) and called by
// tests/nostd/main.c3 (no-stdlib exe). Returns the failed-check count; prints one line per failure + a summary.
module rhift_nostd;
import rhift::pal, rhift::core::text, rhift_nostd::ring;

struct Harness
{
	uint run;
	uint failed;
}

fn void Harness.check(&self, bool ok, char[] what)
{
	self.run++;
	if (ok) return;
	self.failed++;
	TextBuf b;
	b.put("nostd FAIL: ");
	b.put(what);
	b.put("\n");
	pal::stderr_write(b.view());
}

// The fault held by an optional expression, else null (stdlib `@catch` equivalent).
macro fault @fault_of(#expr)
{
	if (catch f = #expr) return f;
	return {};
}

// ---------------------------------------------------------------------------------------------------------------
// 1. Language features without the stdlib.
faultdef NEGATIVE, TOO_BIG;

fn int? half_even(int x)
{
	if (x < 0) return NEGATIVE~;
	if (x > 1000) return TOO_BIG~;
	return x / 2;
}

fn int? quarter(int x)
{
	int h = half_even(x)!;  // rethrow
	return half_even(h)!;
}

<*
 @require x >= 0 : "x must be non-negative"
 @ensure return >= x
*>
fn int at_least(int x) => x + 1;

struct Layout
{
	uint version;
	uint size;
	void* next;
	char[3] tag;
	ulong value;
}
$assert Layout::size == 32;
$assert $reflect(Layout.next).offset == 8;
$assert $reflect(Layout.tag).offset == 16;
$assert $reflect(Layout.value).offset == 24;

fn void defer_order(char[] out, usz* len)
{
	defer out[(*len)++] = 'c';
	defer out[(*len)++] = 'b';
	out[(*len)++] = 'a';
}

fn int? defer_on_fault(int* cleanup, bool fail)
{
	defer (catch err) *cleanup += 10;
	defer *cleanup += 1;
	if (fail) return NEGATIVE~;
	return 0;
}

fn int sum(int[] xs)
{
	int s;
	foreach (x : xs) s += x;
	return s;
}

fn void check_language(Harness* h)
{
	h.check(half_even(10)!! == 5, "optional value");
	h.check(@fault_of(half_even(-1)) == NEGATIVE, "optional fault");
	h.check((half_even(5000) ?? -7) == -7, "?? default");
	h.check(@fault_of(quarter(-4)) == NEGATIVE && quarter(40)!! == 10, "rethrow !");
	int? q = quarter(80);
	if (try q) h.check(q == 20, "try unwrap");
	if (catch q) h.check(false, "try unwrap");

	char[4] order;
	usz n;
	defer_order(&order, &n);
	h.check(n == 3 && order[0] == 'a' && order[1] == 'b' && order[2] == 'c', "defer LIFO order");
	int cleanup;
	(void)defer_on_fault(&cleanup, false);
	h.check(cleanup == 1, "defer (catch) skipped on success");
	cleanup = 0;
	(void)defer_on_fault(&cleanup, true);
	h.check(cleanup == 11, "defer (catch) runs on fault");

	int[6] arr = { 1, 2, 3, 4, 5, 6 };
	int[] s = arr[1..3];
	h.check(s.len == 3 && sum(s) == 9 && sum(arr[..]) == 21 && sum(arr[4:2]) == 11, "slices");

	Ring{int} r;
	for (int i = 0; i < 5; i++) r.push(i * i);
	h.check(r.len == ring::CAPACITY{int} && r.pop()!! == 1 && r.pop()!! == 4, "generic module Ring{int}");
	Ring{char} rc;
	h.check(@fault_of(rc.pop()) == ring::EMPTY, "generic module Ring{char} empty fault");

	h.check(at_least(3) == 4, "contract (require/ensure) on valid input");
}

// ---------------------------------------------------------------------------------------------------------------
// 2. PAL (Win32 on this host; the same checks are the conformance suite for every OS module).
struct CountingAllocator
{
	pal::Allocator inner;
	uint allocs;
	uint frees;
	bool misalign;
}

fn void* counting_alloc(void* user, usz size, usz alignment)
{
	CountingAllocator* c = user;
	c.allocs++;
	char* p = c.inner.alloc_fn(c.inner.user, size + (c.misalign ? 1ul : 0ul), alignment);
	return c.misalign && p ? p + 1 : p;
}

fn void counting_free(void* user, void* ptr)
{
	CountingAllocator* c = user;
	c.frees++;
	c.inner.free_fn(c.inner.user, c.misalign ? (char*)ptr - 1 : ptr);
}

fn void check_memory(Harness* h)
{
	pal::Allocator os = pal::os_allocator();
	bool aligned_ok = true;
	for (usz a = 1; a <= pal::MAX_ALIGNMENT; a <<= 1)
	{
		char*? p = pal::mem_alloc(&os, 100, a);
		if (catch p)
		{
			aligned_ok = false;
			continue;
		}
		if ((uptr)p & (a - 1)) aligned_ok = false;
		pal::mem_set(p, 0xAB, 100);
		if (p[0] != 0xAB || p[99] != 0xAB) aligned_ok = false;
		pal::mem_free(&os, p);
	}
	h.check(aligned_ok, "aligned alloc 1..4096 via OS heap");
	h.check(@fault_of(pal::mem_alloc(&os, 16, 3)) == pal::INVALID_ARGUMENT, "alloc rejects non-power-of-two alignment");
	h.check(@fault_of(pal::mem_alloc(&os, 16, 8192)) == pal::INVALID_ARGUMENT, "alloc rejects alignment > max");
	h.check(@fault_of(pal::mem_alloc(&os, 0, 8)) == pal::INVALID_ARGUMENT, "alloc rejects size 0");
	h.check(@fault_of(pal::mem_alloc(&os, usz::max - 8, 16)) == pal::OUT_OF_MEMORY, "alloc size overflow → OOM");

	CountingAllocator c = { .inner = os };
	pal::Allocator hook = { .alloc_fn = &counting_alloc, .free_fn = &counting_free, .user = &c };
	void*? p = pal::mem_alloc(&hook, 64, 64);
	if (try p) pal::mem_free(&hook, p);
	h.check(c.allocs == 1 && c.frees == 1, "allocator callbacks hook point");
	c.misalign = true;
	h.check(@fault_of(pal::mem_alloc(&hook, 64, 64)) == pal::OUT_OF_MEMORY && c.frees == 2,
		"misaligning callback refused + freed");
	// H.2c (R167): a null free_fn is refused before alloc_fn runs and never called by mem_free; mem_free(null) is a no-op.
	c.misalign = false;
	uint allocs0 = c.allocs;
	pal::Allocator no_free = { .alloc_fn = &counting_alloc, .free_fn = null, .user = &c };
	h.check(@fault_of(pal::mem_alloc(&no_free, 64, 64)) == pal::INVALID_ARGUMENT && c.allocs == allocs0,
		"alloc refuses a null free_fn before calling alloc_fn");
	pal::mem_free(&no_free, &c);  // calling the null free_fn would crash the harness
	h.check(c.allocs == allocs0, "mem_free with a null free_fn is a no-op");
	uint frees0 = c.frees;
	pal::mem_free(&hook, null);
	h.check(c.frees == frees0, "mem_free(null) never calls free_fn");
	// H.2e: a null allocator is an explicit INVALID_ARGUMENT / no-op (was a `[&in]` contract: trap / UB).
	pal::Allocator*[1] nil = { null };  // runtime value: a literal null is refused at compile time by the old contract
	pal::mem_free(nil[0], &c);
	h.check(@fault_of(pal::mem_alloc(nil[0], 64, 64)) == pal::INVALID_ARGUMENT, "null allocator refused, never trapped");

	char[16] src = "0123456789abcde";
	char[16] dst;
	pal::mem_copy(&dst, &src, 16);
	pal::mem_move(&dst[2], &dst[0], 8);
	h.check(dst[0] == '0' && dst[2] == '0' && dst[9] == '7' && dst[10] == 'a', "mem_copy / mem_move overlap");
}

fn void check_atomics(Harness* h)
{
	uint v = 5;
	h.check(pal::atomic_fetch_add(&v, 3, SEQ_CST) == 5 && v == 8, "atomic fetch_add");
	h.check(pal::atomic_fetch_sub(&v, 2, ACQ_REL) == 8 && v == 6, "atomic fetch_sub");
	h.check(pal::atomic_cas(&v, 6, 9, ACQ_REL, ACQUIRE) == 6 && v == 9, "atomic cas success");
	h.check(pal::atomic_cas(&v, 6, 1, ACQ_REL, ACQUIRE) == 9 && v == 9, "atomic cas failure leaves value");
	ulong w;
	pal::atomic_store(&w, 0x1_0000_0001ul, RELEASE);
	pal::atomic_fence(SEQ_CST);
	h.check(pal::atomic_load(&w, ACQUIRE) == 0x1_0000_0001ul, "atomic 64-bit load/store");
}

fn void check_sync(Harness* h)
{
	pal::Mutex m;
	m.init();
	m.lock();
	h.check(!m.try_lock(), "mutex try_lock fails while held");
	m.unlock();
	h.check(m.try_lock(), "mutex try_lock succeeds when free");
	m.unlock();
	m.destroy();

	ulong tid = pal::thread_id();
	h.check(tid != 0 && tid == pal::thread_id(), "thread id stable + nonzero");
	ulong token = pal::thread_token();
	h.check(token != 0 && token == pal::thread_token(), "thread token (OS TLS) stable + nonzero");

	ulong t0 = pal::time_now_ns();
	ulong t1 = pal::time_now_ns();
	h.check(t0 != 0 && t1 >= t0, "monotonic ns time");

	pal::Event e;
	if (catch e.init(false))
	{
		h.check(false, "event init");
		return;
	}
	h.check(e.native() != null, "event native handle");
	ulong w0 = pal::time_now_ns();
	h.check(e.wait(2_000_000)!! == TIMEOUT, "event wait times out");
	h.check(pal::time_now_ns() - w0 >= 500_000, "timed wait spans >= 0.5 ms of monotonic time");
	(void)e.signal();
	h.check(e.wait(0)!! == SIGNALED, "auto event signaled");
	h.check(e.wait(0)!! == TIMEOUT, "auto event resets after wait");
	e.destroy();

	pal::Event me;
	if (catch me.init(true))
	{
		h.check(false, "manual event init");
		return;
	}
	(void)me.signal();
	h.check(me.wait(0)!! == SIGNALED && me.wait(pal::WAIT_INFINITE)!! == SIGNALED, "manual event stays signaled");
	(void)me.reset();
	h.check(me.wait(0)!! == TIMEOUT, "manual event reset");
	me.destroy();
}

alias ThreadIdFn = fn uint();

fn void check_libs(Harness* h)
{
	$if $feat(WIN32):
		char* system_lib = "kernel32.dll";
		char* symbol = "GetCurrentThreadId";
	$else
		char* system_lib = "libc.so.6";
		char* symbol = "getpid";
	$endif
	pal::Library? lib = pal::lib_open(system_lib);
	if (catch lib)
	{
		h.check(false, "lib_open system library");
		return;
	}
	void* sym = pal::lib_symbol(lib, symbol);
	h.check(sym != null, "lib_symbol resolves");
	$if $feat(WIN32):
		h.check(sym && ((ThreadIdFn)sym)() == (uint)pal::thread_id(), "symbol call matches PAL thread id");
	$endif
	h.check(pal::lib_symbol(lib, "rhift_no_such_symbol") == null, "lib_symbol missing → null");
	h.check(pal::lib_resident(system_lib), "lib_resident system library → true");
	h.check(!pal::lib_resident("rhift_no_such_library.dll"), "lib_resident missing → false");
	h.check(!pal::lib_resident(null) && !pal::lib_resident(""), "lib_resident null / empty → false");
	pal::lib_close(lib);
	h.check(@fault_of(pal::lib_open("rhift_no_such_library.dll")) == pal::NOT_FOUND, "lib_open missing → NOT_FOUND");
	h.check(@fault_of(pal::lib_open(null)) == pal::INVALID_ARGUMENT, "lib_open null → INVALID_ARGUMENT");
	h.check(@fault_of(pal::lib_open("")) == pal::INVALID_ARGUMENT, "lib_open empty → INVALID_ARGUMENT");
	// Length bound (stack conversion buffer): MAX_PATH_BYTES accepted (not found), one more byte refused.
	char[pal::MAX_PATH_BYTES + 2] name;
	pal::mem_set(&name, 'a', pal::MAX_PATH_BYTES + 1);
	name[pal::MAX_PATH_BYTES + 1] = 0;
	h.check(@fault_of(pal::lib_open(&name)) == pal::INVALID_ARGUMENT, "lib_open over MAX_PATH_BYTES → INVALID_ARGUMENT");
	name[pal::MAX_PATH_BYTES] = 0;
	h.check(@fault_of(pal::lib_open(&name)) == pal::NOT_FOUND, "lib_open at MAX_PATH_BYTES → NOT_FOUND");
	// Relative names resolve against the cwd → refused; absolute paths pass through to the OS.
	char*[7] relative = { "sub/x.dll", "sub\\x.dll", "..\\x.dll", "./x.dll", ".", "..", "C:x.dll" };
	foreach (r : relative)
	{
		h.check(@fault_of(pal::lib_open(r)) == pal::INVALID_ARGUMENT, "lib_open relative → INVALID_ARGUMENT");
	}
	$if $feat(WIN32):
		char* absent = "C:\\rhift_nope\\x.dll";
	$else
		char* absent = "/rhift_nope/x.so";
	$endif
	h.check(@fault_of(pal::lib_open(absent)) == pal::NOT_FOUND, "lib_open absolute missing → NOT_FOUND");
	$if $feat(WIN32):
		char[4] bad_utf8 = { 0xFF, 'a', 0, 0 };
		h.check(@fault_of(pal::lib_open(&bad_utf8)) == pal::INVALID_ARGUMENT, "lib_open invalid UTF-8 → INVALID_ARGUMENT");
	$endif
}

fn void check_text(Harness* h)
{
	TextBuf b;
	b.put("x=");
	b.put_int(-42);
	b.put(" ");
	b.put_hex(0xBEEF);
	h.check(b.view() == "x=-42 0xbeef", "text formatting");
	TextBuf full;
	for (int i = 0; i < 100; i++) full.put("0123456789");
	h.check(full.len == text::TEXT_CAPACITY && full.truncated, "text buffer truncates, never overflows");
	// H.2e: base outside 2 .. 16 prints "?" (was a `@require`: trap in safe builds, `% 0` UB under --safe=no).
	TextBuf odd;
	uint[3] bad_bases = { 0, 1, 17 };  // runtime values (constants are checked at compile time by the old contract)
	foreach (base : bad_bases) odd.put_uint(5, base);
	odd.put_uint(255, 16);
	h.check(odd.view() == "???ff", "put_uint base outside 2 .. 16 -> '?', never trapped");
}

// No-cwd DLL search (gate-driven): run with cwd = a dir holding `rhift_planted.dll`, argv[1] = its absolute path.
// The bare name must not resolve (cwd not searched); the absolute path must (positive control: file loadable).
// Bare lookup first: once loaded, a bare name would match the already-loaded module.
fn uint cwd_check(char* planted_abs)
{
	Harness h;
	$if $feat(WIN32):
		char* bare = "rhift_planted.dll";
	$else
		char* bare = "rhift_planted.so";
	$endif
	h.check(@fault_of(pal::lib_open(bare)) == pal::NOT_FOUND, "lib_open bare name planted in cwd → NOT_FOUND");
	h.check(!pal::lib_resident(planted_abs), "lib_resident before load -> false (and never loads it)");
	bool loaded = false;
	bool resident = false;
	if (try lib = pal::lib_open(planted_abs))
	{
		loaded = true;
		resident = pal::lib_resident(planted_abs) && pal::lib_resident(planted_abs);  // twice: no reference taken
		pal::lib_close(lib);
	}
	h.check(loaded, "lib_open planted absolute path loads");
	h.check(resident, "lib_resident while open -> true");
	h.check(!pal::lib_resident(planted_abs), "lib_resident after the only close -> false (no leaked reference)");
	TextBuf b;
	b.put("nostd cwd: ");
	b.put_uint(h.run);
	b.put(" checks, ");
	b.put_uint(h.failed);
	b.put(" failed\n");
	pal::stderr_write(b.view());
	return h.failed;
}

// Event hooks for host-driven tests (tests/c/posix_event_test.c): the C host owns process state (signals, rlimits),
// these only exercise the PAL. Codes: 0 = as expected, other = the first deviation.
//   wait_timeout: fresh auto event, never signaled, one wait(timeout_ns): 0 TIMEOUT, 1 SIGNALED, 2 fault, 3 init failed.
fn int event_wait_timeout(ulong timeout_ns) @export("rhift_nostd_event_wait_timeout")
{
	pal::Event e;
	if (catch e.init(false)) return 3;
	defer e.destroy();
	WaitResult? r = e.wait(timeout_ns);
	if (catch r) return 2;
	return r == TIMEOUT ? 0 : 1;
}

//   failed_init (two calls): host makes fd creation fail (RLIMIT_NOFILE 0) around `begin` only: init must fault
//   (1 = it succeeded). Host restores the limit (poll itself refuses nfds > RLIMIT_NOFILE, which would mask the
//   guard), then `check`: the fd = -1 sentinel gives native() null, wait (0 and WAIT_INFINITE: poll skips a negative
//   fd and would block forever) and signal fault, destroy (twice) closes nothing. 2 native non-null, 3 / 4 wait did
//   not fault, 5 signal did not.
pal::Event failed_event;

fn int event_failed_init_begin() @export("rhift_nostd_event_failed_init_begin")
{
	if (try failed_event.init(true))
	{
		failed_event.destroy();
		return 1;
	}
	return 0;
}

fn int event_failed_init_check() @export("rhift_nostd_event_failed_init_check")
{
	if (failed_event.native() != null) return 2;
	if (try failed_event.wait(0)) return 3;
	if (try failed_event.wait(pal::WAIT_INFINITE)) return 4;
	if (try failed_event.signal()) return 5;
	failed_event.destroy();
	failed_event.destroy();
	return 0;
}

fn uint selftest() @export("rhift_nostd_selftest")
{
	Harness h;
	check_language(&h);
	check_memory(&h);
	check_atomics(&h);
	check_sync(&h);
	check_libs(&h);
	check_text(&h);
	TextBuf b;
	b.put("nostd selftest: ");
	b.put_uint(h.run);
	b.put(" checks, ");
	b.put_uint(h.failed);
	b.put(" failed\n");
	pal::stderr_write(b.view());
	return h.failed;
}

// ---------------------------------------------------------------------------------------------------------------
// Generic module (generics without the stdlib): fixed-capacity overwrite-oldest ring.
module rhift_nostd::ring <Type>;

const usz CAPACITY = 4;
faultdef EMPTY;

struct Ring
{
	Type[CAPACITY] items;
	usz head;
	usz len;
}

fn void Ring.push(&self, Type value)
{
	self.items[(self.head + self.len) % CAPACITY] = value;
	if (self.len < CAPACITY)
	{
		self.len++;
		return;
	}
	self.head = (self.head + 1) % CAPACITY;
}

fn Type? Ring.pop(&self)
{
	if (!self.len) return EMPTY~;
	Type v = self.items[self.head];
	self.head = (self.head + 1) % CAPACITY;
	self.len--;
	return v;
}
