// Own-panic probe (M0 step 0.2b item 1): a no-stdlib safe build routes compiler-generated panics to
// rhift::pal::panic_fn (project.json `panicfn`). `nostd_panic contract|bounds` must print "rhift panic: ..." to
// stderr and die by trap (0xC000001D / SIGILL); any other exit = fail. The host side (not Rhift) turns off the WER
// dialog on Windows.
// `nostd_panic r` (H.2c): a panic while one is already in progress (in_panic set: a fault while logging, or a second
// thread) must trap at once and print nothing, so the first panic's message stays the only one.
module rhift_nostd_panic;
import rhift::pal, rhift::pal::panic, rhift_nostd_panic::host;

<*
 @require x > 0 : "probe precondition"
*>
fn int positive(int x) => x;

fn int entry(int argc, char** argv) @export("main")
{
	host::quiet_crash_dialogs();
	if (argc < 2) return 2;
	int[4] items;
	int runtime_zero = argc - 2;  // not a constant: the check must happen at runtime
	switch (argv[1][0])
	{
		case 'c': return positive(runtime_zero);
		case 'b': return items[runtime_zero + 4];
		case 'r':
			panic::in_panic = 1;
			return items[runtime_zero + 4];
		default: return 3;
	}
}

// Host-side crash-dialog switch (WER on Windows; nothing on POSIX).
module rhift_nostd_panic::host @if($feat(WIN32));
import rhift::pal::kernel32;

const uint SEM_FAILCRITICALERRORS = 0x1;
const uint SEM_NOGPFAULTERRORBOX = 0x2;

fn void quiet_crash_dialogs() => (void)kernel32::set_error_mode(SEM_FAILCRITICALERRORS | SEM_NOGPFAULTERRORBOX);

module rhift_nostd_panic::host @if(!$feat(WIN32));

fn void quiet_crash_dialogs() {}
