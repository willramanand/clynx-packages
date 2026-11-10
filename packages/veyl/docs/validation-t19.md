# T19 grapheme-editing validation

Headless Windows host, 2026-11-09. Unicode 17.0.0, UAX #29 revision 47 pinned.

The original C3 extended-grapheme implementation passed all 766 official
GraphemeBreakTest cases. Tables are generated from 1386 grapheme, 473 Indic and
156 extended-pictographic property intervals. Source hashes and license are
retained; generation/checking needs no network after explicit setup.

Editing checks cover combining-accent selection rejection, whole-cluster movement
and deletion, emoji families, flag parity, Indic conjuncts, snapping native scalar
hits, insertion merging with a trailing mark or between emoji, and undo restoring
the pre-merge boundary. Field checks exercise navigation across an accent cluster
and a joined family. Existing aliasing, transactional failure, history, clipboard
mock and lifetime checks remain active.

`tools/check.ps1 -Headless` passed safe and unchecked Windows builds, focused
runtime/ABI/default/compile-fail checks, offline generator verification and five
architecture tests. The final Windows application/check executables were rebuilt
with safety checks enabled. `tools/check-portable.ps1` passed both normal and
`-Unchecked` configurations without Windows/DirectWrite/wgpu native linkage.
No UI/clipboard interaction, live IME, GPU smoke, visual bidi navigation, word
tailoring, font coverage or broader platform/performance qualification claimed.
