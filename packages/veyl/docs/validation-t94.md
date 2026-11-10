# T94: desktop Host and native multi-window routing

Windows x64, 2026-11-10. Shared retained windows now have private native renderer
ownership, routed polling, explicit per-target key decisions and scene
presentation through `gpui::desktop::Host`. The real driver and two-window example
compile. Interactive windows/GPU presentation remain unrun for this milestone.

`tests/unit/desktop.c3` injects private fake operations into the actual Host and
retained Tree/Taffy path. It checks source-preserving native open failure and
successful transfer, exact batch identities/fairness, other-window input during
pending keys, KEY_PENDING, foreign/duplicate acknowledgments and native failure
retaining a ticket. Actual CPU scenes reach two targets. Clean trees skip rebuild;
false/fault presentations retry. Resize, zero/restored viewports, one bounded wait
and other-window wake rescans execute. Driver callbacks cannot close an active
Host or render/remove an active target. Poll faults expire busy guards. Direct
and native removal release matching renderer/root/Tree owners, leaving others
live. Host close keeps its registry tombstone in caller-owned storage after
freeing scratch state, so later checked rejection does not read freed heap
registry memory. Host storage must still outlive all handle access.

`tests/platform/windows/multi_window_packets.c` includes the production native
adapter with fake queue/dispatch/translation/wait/keyboard functions. It creates
no native windows or real input. The first negative regression reproduced polling
B translating A's key before A could receive its decision ticket. HWND-filtered
PeekMessage fixes that path. A second reproduced WM_DESTROY clearing the HWND and
the next iteration selecting the entire thread queue; stopping when that window
closes fixes it. Queue order, independent text/close, pending keys, foreign
acknowledgments and thread quit are checked.

The implementation follows the documented [PeekMessageW HWND filter](https://learn.microsoft.com/en-us/windows/win32/api/winuser/nf-winuser-peekmessagew)
and existing [MsgWaitForMultipleObjectsEx wait](https://learn.microsoft.com/en-us/windows/win32/api/winuser/nf-winuser-msgwaitformultipleobjectsex).
No upstream Rust implementation text is newly copied. Existing GPUI attribution
and Apache-2.0 notice remain. Compiler fixes, queue regressions and the closed
registry lifetime correction are recorded in SPEC.md.

Portable optimized checked/unchecked suites pass. Windows
`tools/check.ps1 -Headless` passes generated/data/ABI checks, seven tooling tests,
the new full-adapter fake queue check, existing fake native checks, actual
DirectWrite/WIC CPU checks, checked/unchecked suites and 42 intended compile-time
rejections. Final application/check binaries are rebuilt checked, including
`--multi`/`--multi-smoke`; neither command ran.

No native windows, injected input, clipboard interoperability or GPU presentation
ran. Keyboard snapshot remains read-only. Live multi-window routing, Unicode
titles on screen, monitor DPI, full Window/AppContext services, accessibility/real
IME, per-view caches and broad performance/release/platform qualification remain.
macOS/Linux adapters and execution remain incomplete. C3 runtime checks do not
imply memory safety, implicit copy/destructor hooks or compiler-enforced moves.
