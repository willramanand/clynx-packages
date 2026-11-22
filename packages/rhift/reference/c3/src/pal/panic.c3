// Panic hook. c3c routes every compiler-generated panic (contract, bounds, null, unreachable, `!!`) to
// `panic_fn` (project.json `panicfn`: "rhift::pal::panic::panic_fn"). It logs (debugger + stderr, bounded, no
// allocation), breaks into an attached debugger, then traps. Never touches process-wide handlers (no exception
// filter, no signal handler, no global hook of the host's). c3c requires the parameter type to be named `String`:
// it lives only in this module, which nothing imports (so `String` elsewhere is never ambiguous).
module rhift::pal::panic;
import rhift::pal, rhift::pal::os, rhift::core::text;

typedef String = inline char[];
alias PanicFn = fn void(String message, String file, String function, int line);

PanicFn panic_fn = &panic;
int in_panic;  // 1 once any thread entered panic: a panic while logging (or a second thread) traps at once

fn void panic(String message, String file, String function, int line)
{
	if (pal::atomic_cas(&in_panic, 0, 1, SEQ_CST, SEQ_CST) != 0) pal::trap();
	TextBuf buf;
	buf.put("rhift panic: ");
	buf.put(message);
	buf.put(" (");
	buf.put(file);
	buf.put(":");
	buf.put_int(line);
	buf.put(" in ");
	buf.put(function);
	buf.put(")\n");
	// One message per panic (H.2c): POSIX has no debugger channel (os::debug_write is stderr there), so only Win32
	// writes both.
	$if $feat(WIN32):
	os::debug_write(buf.view());
	$endif
	os::stderr_write(buf.view());
	pal::trap();
}
