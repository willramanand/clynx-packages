// Alignment-free reads of host bytes (H.1 A1). Host memory carries no alignment promise the library may rely on: a
// typed load (`*(uint*)p`) at a misaligned address is a safe-mode trap (abort) and UB in optimized builds. Every
// scalar read of host-supplied bytes goes through these; structs / arrays are copied with pal::mem_copy first.
module rhift::core::bytes;

<*
 Little-endian u32 at `p` (any alignment).
*>
fn uint load_u32_le(char* p) @inline => (uint)p[0] | (uint)p[1] << 8 | (uint)p[2] << 16 | (uint)p[3] << 24;
