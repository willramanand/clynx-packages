# Stored split/cursor verification

V268/T224 and V269/T225 preserve pinned stored glyph semantics instead of
reshaping prefixes/suffixes. Draft portable checked O1 passes authored ordered,
reordered, signed-width, repeated boundary, zero-decoration, UTF8 and
root/style/cursor capacity/lifetime cases. Native/independent SDK-mask GPU
checks pass from frozen1104-input wave stored-line-split-cursor-20261112a.
Complete native checked and portable unchecked O1 entries pass; explicit
ownership/thread guards stay enabled. All67 tooling tests pass.

The existing12 styled pixel cases and their tolerances stay intact. All18
frames/552,960 channel comparisons pass with0 mismatches; max ideal error1/255
and unchanged interval bounds. NVIDIA RTX5090/621.14, observed backend enum6;
no native window. Six new
foreground reassembly cases compare direct fragments and incremental cursor
pieces against whole-line SDK masks/origins for fractional narrow-font,
actual GSUB ligatures and flat COLR. Original/fragment/cursor native owners close
before copied packets render; mask/Atlas reuse is asserted. Native tests also
check physical object counts, actual captured glyph identities/positions,
UTF8 continuation rejection and checked owning-thread/font-reset lifetimes.
Synthetic visually reordered fixtures exercise the source sequential fallback;
this is not broad complex-script or native bidi qualification.

B569 records the growing live portable command exceeding the Windows argument
limit. The runner now uses the same project-relative source paths as frozen
checks and explicitly enters their root; the actual full live portable draft
passes. Native paragraph-only extras are explicitly unavailable on fragments,
as documented in stored-line-transforms.md. No reshaped substitute or native
paragraph geometry qualification is claimed.

Planning remains61%overall/68%Windows; TEXT-09 still needs remaining full text
service/application integration. Kit excluded from new work; existing legacy
test membership is unchanged. Broad platform/typography/IME/accessibility and
performance qualification remain open, including T220 visible idle and memory.

All captured bytes and current project inputs match the manifest. Every
executable retains1MiB stack reserve; binary, manifest and compiler hashes are
in [structured results](stored-line-transforms-results.json). External OS/SDK,
compiler/registry dependencies and GPU driver remain environmental.
API inventory passes:96 pinned sources/5177 lexical items/83 reviewed mappings;
semantic coverage remains unset. Wider emoji/glyph payload parity stays open.

Reproduce with a new named tools/freeze-check-wave.ps1 snapshot, then
tools/check-runtime.ps1 -Wave <manifest>, tools/check-portable.ps1 -Unchecked
-Wave <manifest> and tools/check-styled-line-pixels.ps1 -Wave <manifest>.
