// Original checked private ABI around GPUI's pinned ICU segmentation choice.
// ICU4X retains its Unicode license; see native/text/pin.json and notices.
use icu_segmenter::LineSegmenter;
use std::{panic::{catch_unwind, AssertUnwindSafe}, slice};
const MAX_BYTES: usize = 2048;

#[no_mangle]
pub extern "C" fn ptah_text_abi() -> u32 { 1 }

#[no_mangle]
pub unsafe extern "C" fn ptah_text_breaks(
    input: *const u8, length: usize, output: *mut u32, capacity: usize, count: *mut u32,
) -> u32 {
    if count.is_null() || length>MAX_BYTES || (length>0 && input.is_null()) {
        return 1;
    }
    catch_unwind(AssertUnwindSafe(|| {
        let bytes=if length==0 { &[] } else { slice::from_raw_parts(input,length) };
        let text=match std::str::from_utf8(bytes) { Ok(s)=>s, Err(_)=>return 1 };
        let segmenter=LineSegmenter::new_for_non_complex_scripts(Default::default());
        let needed=segmenter.segment_str(text).count();
        if capacity<needed || (needed>0 && output.is_null()) { return 2; }
        // Capacity and all input validation precede any caller-visible writes.
        for (i,offset) in segmenter.segment_str(text).enumerate() {
            output.add(i).write(offset as u32);
        }
        count.write(needed as u32);
        0
    })).unwrap_or(3)
}
