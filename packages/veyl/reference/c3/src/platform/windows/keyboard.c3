module input::keyboard::backend;
import input::keyboard, std::core::mem;
import platform::windows::keyboard @public;
import platform::windows::raw @public;
alias kb = module input::keyboard;
alias win = module platform::windows::keyboard;
fn void? capture(kb::Snapshot* output)
{
    if (!output) return kb::INVALID_LAYOUT~;
    if (!raw::key_text_supported()) return kb::UNAVAILABLE~;
    win::Snapshot* source = mem::new(win::Snapshot); defer mem::free(source);
    if (!win::capture(source)) return kb::PLATFORM_FAILED~;
    win::normalize(source, output)!;
}
