// PAL Win32 implementation (contract: src/pal/pal.c3). The only Rhift code that calls Win32 OS services.
// Externs come from the generated rhift::pal::kernel32 (tools/bindings/win32.py, cl-checked vs the pinned SDK).
module rhift::pal::os @feat(WIN32);
import rhift::pal, rhift::pal::kernel32;

// ---------------------------------------------------------------------------------------------------------------
// Memory: HeapAlloc over-allocates; the raw pointer sits in the word just below the aligned block.
const usz HEADER = void*::size;

fn void* heap_alloc_aligned(void* user, usz size, usz alignment)
{
	usz pad = alignment > HEADER ? alignment : HEADER;
	if (size > usz::max - pad - HEADER) return null;
	void* raw = kernel32::heap_alloc(kernel32::get_process_heap(), 0, size + pad + HEADER);
	if (!raw) return null;
	uptr aligned = ((uptr)raw + HEADER + pad - 1) & ~(uptr)(pad - 1);
	((void**)aligned)[-1] = raw;
	return (void*)aligned;
}

fn void heap_free_aligned(void* user, void* ptr)
{
	if (!ptr) return;
	kernel32::heap_free(kernel32::get_process_heap(), 0, ((void**)ptr)[-1]);
}

// ---------------------------------------------------------------------------------------------------------------
// Mutex = SRWLOCK (pointer-sized, SRWLOCK_INIT = all zero; no destroy needed).
fn void mutex_init(Mutex* m) => pal::mem_set(m, 0, Mutex::size);
fn void mutex_destroy(Mutex* m) {}
fn void mutex_lock(Mutex* m) @inline => kernel32::acquire_srw_lock_exclusive(m);
fn bool mutex_try_lock(Mutex* m) @inline => kernel32::try_acquire_srw_lock_exclusive(m) != 0;
fn void mutex_unlock(Mutex* m) @inline => kernel32::release_srw_lock_exclusive(m);

// ---------------------------------------------------------------------------------------------------------------
fn ulong thread_id() @inline => kernel32::get_current_thread_id();

// Thread-local slot (TlsAlloc index). TLS_OUT_OF_INDEXES = (DWORD)0xFFFFFFFF.
const uint TLS_OUT_OF_INDEXES = 0xFFFF_FFFF;
fn bool tls_slot_alloc(uint* out)
{
	uint i = kernel32::tls_alloc();
	if (i == TLS_OUT_OF_INDEXES) return false;
	*out = i;
	return true;
}
fn void tls_slot_free(uint slot) => (void)kernel32::tls_free(slot);
fn void* tls_get(uint slot) @inline => kernel32::tls_get_value(slot);
fn bool tls_set(uint slot, void* value) @inline => kernel32::tls_set_value(slot, value) != 0;

const ulong NS_PER_S = 1_000_000_000;

fn ulong time_now_ns()
{
	long count;
	long freq;
	kernel32::query_performance_counter(&count);
	kernel32::query_performance_frequency(&freq);
	// 64-bit only (no 128-bit math → no compiler_rt dependency). rem < freq; rem * 1e9 fits while freq < 1.8e10
	// (Windows reports 10 MHz since Win10).
	ulong f = (ulong)freq;
	if (!f) f = 10_000_000;  // H.2e: never divide by a zero frequency (documented never to fail since XP)
	ulong c = (ulong)count;
	return (c / f) * NS_PER_S + (c % f) * NS_PER_S / f;
}

// ---------------------------------------------------------------------------------------------------------------
// Event = Win32 event HANDLE in opaque[0..8].
const uint WAIT_OBJECT_0 = 0;
const uint WAIT_TIMEOUT = 0x102;
const uint INFINITE = 0xFFFF_FFFF;

macro void** handle_of(Event* e) => (void**)&e.opaque;

fn void? event_init(Event* e, bool manual_reset)
{
	pal::mem_set(e, 0, Event::size);
	void* h = kernel32::create_event_w(null, manual_reset ? 1 : 0, 0, null);
	if (!h) return pal::OS_ERROR~;
	*handle_of(e) = h;
}

fn void event_destroy(Event* e)
{
	void** h = handle_of(e);
	if (*h) kernel32::close_handle(*h);
	*h = null;
}

fn void? event_signal(Event* e)
{
	if (!kernel32::set_event(*handle_of(e))) return pal::OS_ERROR~;
}

fn void? event_reset(Event* e)
{
	if (!kernel32::reset_event(*handle_of(e))) return pal::OS_ERROR~;
}

fn WaitResult? event_wait(Event* e, ulong timeout_ns) => handle_wait(*handle_of(e), timeout_ns);

fn void handle_close(void* h)
{
	if (h) kernel32::close_handle(h);
}

fn WaitResult? handle_wait(void* h, ulong timeout_ns)
{
	if (!h) return pal::INVALID_ARGUMENT~;
	uint ms = INFINITE;
	if (timeout_ns != pal::WAIT_INFINITE)
	{
		ulong rounded = timeout_ns / 1_000_000 + (timeout_ns % 1_000_000 ? 1ul : 0ul);
		ms = rounded >= INFINITE ? INFINITE - 1 : (uint)rounded;
	}
	switch (kernel32::wait_for_single_object(h, ms))
	{
		case WAIT_OBJECT_0: return SIGNALED;
		case WAIT_TIMEOUT: return TIMEOUT;
		default: return pal::OS_ERROR~;
	}
}

fn void* event_native(Event* e) @inline => *handle_of(e);

// ---------------------------------------------------------------------------------------------------------------
// Dynamic libraries: UTF-8 → UTF-16 on the stack, LoadLibraryExW with the safe search set.
const uint CP_UTF8 = 65001;
const uint MB_ERR_INVALID_CHARS = 0x8;
const uint LOAD_LIBRARY_SEARCH_DEFAULT_DIRS = 0x1000;

// `X:\...` / `X:/...` or UNC / device (`\\...`); a rooted `\x` is drive-relative → not absolute.
fn bool path_is_absolute(char* n)
{
	bool drive = ((n[0] | 0x20) >= 'a' && (n[0] | 0x20) <= 'z') && n[1] == ':' && (n[2] == '\\' || n[2] == '/');
	return drive || (n[0] == '\\' && n[1] == '\\');
}

// UTF-8 `name` (<= MAX_PATH_BYTES) -> NUL-terminated UTF-16 in `wide`; false on an invalid or too-long name.
fn bool widen(char* name, ushort[pal::MAX_PATH_BYTES + 1]* wide) @private
{
	if (!name) return false;
	usz len = 0;
	while (name[len])
	{
		if (++len > pal::MAX_PATH_BYTES) return false;
	}
	int n = kernel32::multi_byte_to_wide_char(CP_UTF8, MB_ERR_INVALID_CHARS, name, (int)len, wide, (int)pal::MAX_PATH_BYTES);
	if (n <= 0) return false;
	(*wide)[n] = 0;
	return true;
}

fn Library? lib_open(char* name)
{
	ushort[pal::MAX_PATH_BYTES + 1] wide;
	if (!widen(name, &wide)) return pal::INVALID_ARGUMENT~;
	void* h = kernel32::load_library_ex_w(&wide, null, LOAD_LIBRARY_SEARCH_DEFAULT_DIRS);
	if (!h) return pal::NOT_FOUND~;
	return (Library)h;
}

const uint GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT = 0x2;

fn bool lib_resident(char* name)
{
	ushort[pal::MAX_PATH_BYTES + 1] wide;
	if (!widen(name, &wide)) return false;
	void* h;
	return kernel32::get_module_handle_ex_w(GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT, &wide, &h) != 0 && h;
}

fn void sleep_ms(uint ms) => kernel32::sleep(ms);

fn void* lib_symbol(Library lib, char* name) => lib && name ? kernel32::get_proc_address((void*)lib, name) : null;

fn void lib_close(Library lib)
{
	if (lib) kernel32::free_library((void*)lib);
}

// ---------------------------------------------------------------------------------------------------------------
// Debug output (bounded chunks, NUL-terminated on the stack).
const usz CHUNK = 256;
const uint STD_ERROR_HANDLE = (uint)-12;

fn void debug_write(char[] text)
{
	char[CHUNK + 1] buf;
	while (text.len)
	{
		usz n = text.len < CHUNK ? text.len : CHUNK;
		pal::mem_copy(&buf, text.ptr, n);
		buf[n] = 0;
		kernel32::output_debug_string_a(&buf);
		text = text[n..];
	}
}

fn void stderr_write(char[] text)
{
	void* h = kernel32::get_std_handle(STD_ERROR_HANDLE);
	if (!h || h == (void*)uptr::max) return;
	while (text.len)
	{
		uint written;
		uint n = text.len > 0x4000_0000 ? 0x4000_0000 : (uint)text.len;
		if (!kernel32::write_file(h, text.ptr, n, &written, null) || !written) return;
		text = text[written..];
	}
}

fn bool debugger_present() => kernel32::is_debugger_present() != 0;
