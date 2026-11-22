// Vulkan backend helpers: VkResult → RhiftStatus, version packing, C strings, bounded failure logging.
module rhift::backend::vulkan;
import rhift, rhift::core::text, rhift::backend::vulkan::gen;

fn uint version_core(uint v) @inline => v & ~(0x7u << 29 | 0xFFFu);  // drop variant + patch: 1.x.0 compares
fn uint version_minor(uint v) @inline => (v >> 12) & 0x3FF;

fn char[] cstr(char* s) => cstr_bounded(s, (usz)-1);

fn char[] cstr_bounded(char* s, usz max)
{
	usz n;
	while (n < max && s[n]) n++;
	return s[:n];
}

<*
 Byte-wise equality (slice `==` lowers to memcmp, which the isolation backstop refuses outside the PAL).
*>
fn bool str_eq(char[] a, char[] b)
{
	if (a.len != b.len) return false;
	for (usz i = 0; i < a.len; i++) if (a[i] != b[i]) return false;
	return true;
}

fn int status_of(gen::VkResult r)
{
	switch (r)
	{
		case gen::VK_SUCCESS: return rhift::STATUS_OK;
		case gen::VK_ERROR_OUT_OF_HOST_MEMORY:
		case gen::VK_ERROR_OUT_OF_DEVICE_MEMORY:
		case gen::VK_ERROR_TOO_MANY_OBJECTS:
		case gen::VK_ERROR_FRAGMENTATION:
		case gen::VK_ERROR_OUT_OF_POOL_MEMORY:
		case gen::VK_ERROR_FRAGMENTED_POOL: return rhift::STATUS_OUT_OF_MEMORY;
		// H.1 C9: a lost surface reads as OUT_OF_DATE; rhift.h swapchain_resize: a resize to the window's current size
		// still OUT_OF_DATE = destroy + recreate the swapchain (the new one makes a new surface). A window another API /
		// swapchain owns is the host's argument error.
		case gen::VK_ERROR_SURFACE_LOST_KHR: return rhift::STATUS_OUT_OF_DATE;
		case gen::VK_ERROR_NATIVE_WINDOW_IN_USE_KHR: return rhift::STATUS_INVALID_ARG;
		case gen::VK_ERROR_LAYER_NOT_PRESENT:
		case gen::VK_ERROR_EXTENSION_NOT_PRESENT:
		case gen::VK_ERROR_FEATURE_NOT_PRESENT:
		case gen::VK_ERROR_INCOMPATIBLE_DRIVER:
		case gen::VK_ERROR_INITIALIZATION_FAILED: return rhift::STATUS_UNSUPPORTED;
		case gen::VK_ERROR_DEVICE_LOST: return rhift::STATUS_LOST;
		default: return rhift::STATUS_INTERNAL;
	}
}

<*
 H.3j: VK_SUCCESS with a null out-handle breaks the driver contract (a null dispatchable handle crashes the loader's
 next trampoline; a null counted one skips its destroy, so live_children / allocation / sampler counts drift). made()
 turns it into this code, so the call's own failure path runs: fail() logs ERROR, status_of() maps it to INTERNAL.
*>
const gen::VkResult NULL_HANDLE_ON_SUCCESS = -0x5248_0001;

fn gen::VkResult made(gen::VkResult r, bool have) @inline => r == gen::VK_SUCCESS && !have ? NULL_HANDLE_ON_SUCCESS : r;

fn void say(Log* log, uint level, char[] a, char[] b = "", char[] c = "")
{
	TextBuf t;
	t.put("rhift vulkan: ");
	t.put(a);
	t.put(b);
	t.put(c);
	log.line(level, t.view());
}

fn void say_version(Log* log, uint level, char[] a, uint version, char[] b)
{
	TextBuf t;
	t.put("rhift vulkan: ");
	t.put(a);
	t.put("1.");
	t.put_uint(version_minor(version));
	t.put(b);
	log.line(level, t.view());
}

<*
 Log "<what> failed (VkResult n)"; returns the mapped status. ERROR, except the results the host caused or recovers from
 (OUT_OF_DATE: lost surface; INVALID_ARG: window in use): WARNING (H.2d: a host's window mistake is not an rhift error).
*>
fn int fail(Log* log, char[] what, gen::VkResult r)
{
	int status = status_of(r);
	TextBuf t;
	t.put("rhift vulkan: ");
	t.put(what);
	if (r == NULL_HANDLE_ON_SUCCESS)
	{
		t.put(" returned VK_SUCCESS with a null handle (driver contract)");
	}
	else
	{
		t.put(" failed (VkResult ");
		t.put_int(r);
		t.put(")");
	}
	bool host = status == rhift::STATUS_OUT_OF_DATE || status == rhift::STATUS_INVALID_ARG;
	log.line(host ? rhift::LOG_WARNING : rhift::LOG_ERROR, t.view());
	return status;
}
