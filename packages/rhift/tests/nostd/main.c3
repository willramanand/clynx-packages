// No-stdlib test executable: runs the checks in tests/nostd/checks.c3; exit code = failed-check count.
// `main` is exported by hand: without the stdlib c3c has no main-forwarding macro (no-entry target).
module rhift_nostd_main;
import rhift_nostd;

fn int entry(int argc, char** argv) @export("main") => (int)rhift_nostd::selftest();
