// No-stdlib test executable: runs the checks in tests/nostd/checks.c3; exit code = failed-check count.
// `main` is exported by hand: without the stdlib c3c has no main-forwarding macro (no-entry target).
module rhift_nostd_main;
import rhift_nostd;

// argv[1] = planted DLL path → the no-cwd search check instead (tools/check.ps1 runs it from the plant dir).
fn int entry(int argc, char** argv) @export("main")
{
	if (argc > 1) return (int)rhift_nostd::cwd_check(argv[1]);
	return (int)rhift_nostd::selftest();
}
