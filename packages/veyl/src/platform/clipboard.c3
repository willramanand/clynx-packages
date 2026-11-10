module platform::clipboard;
import platform;
excuse { UNAVAILABLE, INVALID_TEXT, CAPACITY, PLATFORM_FAILED, WRONG_THREAD }
const LIMIT = 8192;
alias ReadFn = fn sz?(char[] output);
alias WriteFn = fn void?(String value);
struct Service { ReadFn reader; WriteFn writer; uint thread; }
fn sz? Service.read(self, char[] output)
{
    if (!self.reader) return UNAVAILABLE~;
    if (self.thread != platform::thread_id()) return WRONG_THREAD~;
    return self.reader(output);
}
fn void? Service.write(self, String value)
{
    if (!self.writer) return UNAVAILABLE~;
    if (self.thread != platform::thread_id()) return WRONG_THREAD~;
    self.writer(value)!;
}
// system() is supplied by the selected platform. The service owns no resources;
// native clipboard/memory locks exist only for the duration of each operation.
