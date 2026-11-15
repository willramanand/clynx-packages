// PAL POSIX implementation (contract: src/pal/pal.c3). Compile-checked for linux-x64 only (gate cross-compile)
// until a Linux CI exists; layouts below are linux-x64 glibc/musl (asserted where the C3 side relies on them).
// Externs are hand-declared (libc / libdl / pthread C functions) → layout-check them with cc on the first Linux CI.
// macOS (MoltenVK) needs its own wait object (no eventfd) → own module when Darwin lands.
module rhift::pal::os @feat(POSIX);
import rhift::pal;

extern fn int posix_memalign(void** out, usz alignment, usz size) @cname("posix_memalign");
extern fn void free(void* ptr) @cname("free");

extern fn int pthread_mutex_init(void* m, void* attr) @cname("pthread_mutex_init");
extern fn int pthread_mutex_destroy(void* m) @cname("pthread_mutex_destroy");
extern fn int pthread_mutex_lock(void* m) @cname("pthread_mutex_lock");
extern fn int pthread_mutex_trylock(void* m) @cname("pthread_mutex_trylock");
extern fn int pthread_mutex_unlock(void* m) @cname("pthread_mutex_unlock");
extern fn ulong pthread_self() @cname("pthread_self");

struct Timespec { long tv_sec; long tv_nsec; }
extern fn int clock_gettime(int clock, Timespec* ts) @cname("clock_gettime");

struct PollFd { int fd; short events; short revents; }
extern fn int eventfd(uint initval, int flags) @cname("eventfd");
extern fn int poll(PollFd* fds, ulong nfds, int timeout_ms) @cname("poll");
extern fn sz read(int fd, void* buf, usz count) @cname("read");
extern fn sz write(int fd, void* buf, usz count) @cname("write");
extern fn int close(int fd) @cname("close");
extern fn int* errno_location() @cname("__errno_location");  // glibc + musl

extern fn void* dlopen(char* file, int mode) @cname("dlopen");
extern fn void* dlsym(void* handle, char* name) @cname("dlsym");
extern fn int dlclose(void* handle) @cname("dlclose");

const usz PTHREAD_MUTEX_SIZE = 40;  // linux-x64
$assert PTHREAD_MUTEX_SIZE <= Mutex::size;
$assert Timespec::size == 16 && PollFd::size == 8;

const int CLOCK_MONOTONIC = 1;
const int EFD_CLOEXEC = 0x80000;
const int EFD_NONBLOCK = 0x800;
const short POLLIN = 1;
const int EINTR = 4;
const int RTLD_NOW = 2;
const int RTLD_LOCAL = 0;

// ---------------------------------------------------------------------------------------------------------------
fn void* heap_alloc_aligned(void* user, usz size, usz alignment)
{
	void* p;
	usz a = alignment < void*::size ? void*::size : alignment;
	if (posix_memalign(&p, a, size)) return null;
	return p;
}

fn void heap_free_aligned(void* user, void* ptr) => free(ptr);

// ---------------------------------------------------------------------------------------------------------------
fn void mutex_init(Mutex* m)
{
	pal::mem_set(m, 0, Mutex::size);
	pthread_mutex_init(m, null);
}
fn void mutex_destroy(Mutex* m) => (void)pthread_mutex_destroy(m);
fn void mutex_lock(Mutex* m) @inline => (void)pthread_mutex_lock(m);
fn bool mutex_try_lock(Mutex* m) @inline => pthread_mutex_trylock(m) == 0;
fn void mutex_unlock(Mutex* m) @inline => (void)pthread_mutex_unlock(m);

// ---------------------------------------------------------------------------------------------------------------
fn ulong thread_id() @inline => pthread_self();

fn ulong time_now_ns()
{
	Timespec ts;
	clock_gettime(CLOCK_MONOTONIC, &ts);
	return (ulong)ts.tv_sec * 1_000_000_000 + (ulong)ts.tv_nsec;
}

// ---------------------------------------------------------------------------------------------------------------
// Event = eventfd (non-blocking) in opaque[0..4] + manual-reset flag in opaque[4]. Auto-reset: a successful
// wait consumes the count (read); manual-reset: poll only, reset() reads it down.
struct EventState { int fd; bool manual; }
$assert EventState::size <= Event::size;

macro EventState* state_of(Event* e) => (EventState*)&e.opaque;

fn void? event_init(Event* e, bool manual_reset)
{
	pal::mem_set(e, 0, Event::size);
	state_of(e).fd = -1;  // never fd 0 (stdin): a failed init must not close / expose it
	int fd = eventfd(0, EFD_CLOEXEC | EFD_NONBLOCK);
	if (fd < 0) return pal::OS_ERROR~;
	*state_of(e) = { .fd = fd, .manual = manual_reset };
}

fn void event_destroy(Event* e)
{
	EventState* s = state_of(e);
	if (s.fd >= 0) close(s.fd);
	s.fd = -1;
}

fn void? event_signal(Event* e)
{
	ulong one = 1;
	if (write(state_of(e).fd, &one, ulong::size) != ulong::size) return pal::OS_ERROR~;
}

fn void? event_reset(Event* e)
{
	ulong count;
	read(state_of(e).fd, &count, ulong::size);  // EAGAIN = already reset
}

fn WaitResult? event_wait(Event* e, ulong timeout_ns)
{
	EventState* s = state_of(e);
	if (s.fd < 0) return pal::OS_ERROR~;  // poll skips negative fds: an infinite wait would never return
	ulong start = time_now_ns();
	while (true)
	{
		int ms = -1;
		if (timeout_ns != pal::WAIT_INFINITE)
		{
			ulong spent = time_now_ns() - start;
			if (spent >= timeout_ns && timeout_ns) return TIMEOUT;
			ulong left = timeout_ns - (spent < timeout_ns ? spent : timeout_ns);
			ulong rounded = left / 1_000_000 + (left % 1_000_000 ? 1ul : 0ul);
			ms = rounded > 0x7FFF_FFFF ? 0x7FFF_FFFF : (int)rounded;
		}
		PollFd p = { .fd = s.fd, .events = POLLIN };
		int r = poll(&p, 1, ms);
		if (r == 0) return TIMEOUT;
		if (r < 0)
		{
			if (*errno_location() == EINTR) continue;  // signal: poll again with the remaining time
			return pal::OS_ERROR~;
		}
		if (s.manual) return SIGNALED;
		ulong count;
		if (read(s.fd, &count, ulong::size) == ulong::size) return SIGNALED;
		// another waiter consumed it: wait again for the rest of the timeout
	}
}

// fd as a pointer-sized int; null when not initialised (fd -1).
fn void* event_native(Event* e) @inline
{
	int fd = state_of(e).fd;
	return fd < 0 ? null : (void*)(uptr)fd;
}

// ---------------------------------------------------------------------------------------------------------------
fn bool path_is_absolute(char* n) => n[0] == '/';

fn Library? lib_open(char* name)
{
	if (!name || !name[0]) return pal::INVALID_ARGUMENT~;  // dlopen("") would return the main program
	usz len = 0;
	while (name[len])
	{
		if (++len > pal::MAX_PATH_BYTES) return pal::INVALID_ARGUMENT~;
	}
	void* h = dlopen(name, RTLD_NOW | RTLD_LOCAL);
	if (!h) return pal::NOT_FOUND~;
	return (Library)h;
}

fn void* lib_symbol(Library lib, char* name) => lib && name ? dlsym((void*)lib, name) : null;

fn void lib_close(Library lib)
{
	if (lib) dlclose((void*)lib);
}

// ---------------------------------------------------------------------------------------------------------------
const int STDERR_FD = 2;

fn void stderr_write(char[] text)
{
	while (text.len)
	{
		sz n = write(STDERR_FD, text.ptr, text.len);
		if (n <= 0) return;
		text = text[(usz)n..];
	}
}

fn void debug_write(char[] text) => stderr_write(text);

fn bool debugger_present() => false;
