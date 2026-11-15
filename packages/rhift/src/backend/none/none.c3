// NONE backend: no GPU. Objects exist only as handle-table slots, so every ABI check (descs, handles, threads) runs
// with nothing below it (tests, ABI fuzzing). The core calls these hooks where a real backend creates / frees
// native objects.
module rhift::backend::none;
import rhift::core::handle;

fn int device_open(Slot* device) => 0;
fn void device_close(Slot* device) {}
