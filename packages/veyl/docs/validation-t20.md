# T20 portable composition-model validation

Windows host, 2026-11-09. This increment implements only the portable value model
for in-progress text composition. It does not enable a native input method.

The focused checks exercise Japanese preedit updates over a reversed selection,
independent presentation data, cancellation without text/history changes, a final
result different from preedit, one-step undo/redo, copied sessions, borrowed input
aliasing, scalar cursors inside graphemes, malformed/multiline text rejection,
full-capacity replacement, exhausted revisions and stale text/selection/revision
or history. Finalization also exercises grapheme merging and an explicit empty
result, which is distinct from cancellation. An embedded captured buffer cannot
be passed as the live model.

`tools/check-portable.ps1` passed normal and `-Unchecked` configurations without
Windows/DirectWrite/wgpu native linkage. `tools/check.ps1 -Headless` passed normal
and unchecked Windows runtime/ABI/default/compile-fail checks, native scalar
decoder checks, offline generator verification and five architecture tests. Final
Windows application/check executables were rebuilt with safety checks enabled.

No native IME messages, preedit widget presentation, candidate positioning, real
IME use, live windows, clipboard interaction or broader platform qualification
was exercised or is claimed complete by this increment.
