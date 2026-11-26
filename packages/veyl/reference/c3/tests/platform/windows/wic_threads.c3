// W3B step 1: WIC decode is thread-agnostic. Two native threads decode PNG and
// JPEG concurrently while the main thread injects failures through its own
// thread-local fail_at; atomic live counters must balance afterwards.
module wic_thread_checks;
import image, image_fixtures, platform::windows::wic @public, std::thread, std::atomic, std::io, libc;
alias w = module platform::windows::wic;
const uint ROUNDS = 40;
fn void check(bool value, String message)
{
    if (!value) { io::eprintfn("WIC THREAD CHECK FAILED: %s", message); libc::exit(1); }
}
Atomic{uint} failures;
Atomic{uint} started;
fn bool decodes(image_fixtures::Case test)
{
    image::Decoded? value = image::decode_pixels(test.encoded);
    if (catch error = value) { io::eprintfn("%s worker decode failed: %s", test.name, error); return false; }
    defer value.dispose();
    image::Frame frame = value.frames[0];
    if (frame.size.width != test.width || frame.size.height != test.height || frame.pixels.len != test.pixels.len) return false;
    foreach (i, byte : test.pixels) if (frame.pixels[i] != byte) return false;
    return true;
}
fn int worker(void* data)
{
    started.add(1);
    while (started.load() < 2) thread::yield();
    image_fixtures::Case png = image_fixtures::CASES[0];
    image_fixtures::Case jpeg = image_fixtures::CASES[image_fixtures::CASES.len - 2];
    for (uint i = 0; i < ROUNDS; i++)
    {
        if (!decodes(png)) failures.add(1);
        if (!decodes(jpeg)) failures.add(1);
    }
    return 0;
}
fn void run()
{
    check(!w::live_objects && !w::live_com_scopes, "WIC counters start balanced");
    failures.store(0); started.store(0);
    // Main thread forces a mid-pipeline failure; workers must not observe it.
    w::fail_at = 3;
    thread::Thread first, second;
    first.create(&worker, null)!!; second.create(&worker, null)!!;
    image_fixtures::Case png = image_fixtures::CASES[0];
    uint rejected = 0;
    for (uint i = 0; i < ROUNDS; i++)
    {
        if (catch error = image::decode_pixels(png.encoded)) { if (error == image::DECODE_FAILED) rejected++; continue; }
        check(false, "Main-thread injected failure must reject");
    }
    (void)first.join()!!; (void)second.join()!!;
    w::fail_at = 0;
    check(rejected == ROUNDS, "Main-thread fail_at injects only on its own thread");
    check(failures.load() == 0, "Concurrent worker decodes are unaffected by main-thread fail_at and byte-exact");
    check(!w::live_objects && !w::live_com_scopes, "WIC live object and COM scope counters balanced after two-thread decode");
    // Cancel at every WIC-path checkpoint releases every COM object and scope.
    foreach (test : (image_fixtures::Case[]){png, image_fixtures::CASES[image_fixtures::CASES.len - 2]})
    {
        for (uint at = 1; at <= 6; at++)
        {
            image::Cancel cancel;
            image::cancel_at_poll = at;
            bool cancelled = @catch(image::decode_pixels(test.encoded, {}, &cancel)) == image::CANCELLED;
            image::cancel_at_poll = 0;
            check(cancelled && cancel.poll_count() == at, "WIC decode cancels at each checkpoint");
            check(!w::live_objects && !w::live_com_scopes, "Cancelled WIC decode releases every COM object and scope");
        }
    }
    io::printfn("WIC thread checks passed: 2 workers x %d PNG+JPEG decodes concurrent with main-thread injected failures; counters balanced; cancel at 6 WIC-path checkpoints releases COM", ROUNDS);
}
