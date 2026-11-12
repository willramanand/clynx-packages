# Remaining Windows options contracts

Reference: GPUI f0d896f2c18a543335eb155f729d36b624695591, `crates/gpui/src/platform.rs` and `crates/gpui_windows/src/window.rs`/`events.rs`. The reviewed Windows window source SHA256 is `f57b35718272a6feb67a49fd7a044eea3785605ceb6bcefbd7fc5fa54c649ca9`. This is a scoped source review, not a full exported-API audit or executed desktop qualification.

Current copied Options/State and services implement normal/dialog/popup kinds, show/focus, resizing/minimizing, title/client bounds/minimum sizes, display selection, state queries, controls/fullscreen restoration and requested stock cursors. Client chrome has copied regions and independently accepted dark/corner/frame-color requests. Host density normalization and modal repaint are implemented; live monitor movement remains unqualified.

Specific remaining source distinctions prevent awarding full WINDOW-03 from those implementations alone:

- Windows consumes `is_movable` when resolving custom drag/minimize/maximize hit regions. C3 Options currently has no corresponding policy. Preserve exact source fallback behavior rather than treating the flag as a blanket OS prohibition.
- `set_background_appearance` has five native modes: opaque, transparent, blurred, Mica and Mica Alt. Current FrameAppearance supplies dark/corner/frame colors only. These native GPUI background requests belong to port scope; the future product's own richer blur/rendering layer remains separate. OS acceptance and visual effect must be reported separately.
- Source WindowBounds construction/high-level initial maximized/fullscreen placement needs an explicit facade mapping against the existing separate C3 creation/control steps. C3 client-pixel/embedding bounds policy differs deliberately from source logical bounds. This review does not label every cross-platform WindowOptions field as supported on Windows.

Source Windows rejects AnchoredPopup and does not implement native outbound drag. macOS-only titlebar/P3/tab grouping and X11-only icon fields must not be invented as working Windows behavior. Inactive/low-power/thermal frame policy belongs to remaining scheduler/device policy, not proof of these native controls.

Next implementation contracts should use typed copied values, private SDK packets and explicit lifetime/error handling. Native background/service tests can use fake SDK adapters without changing the user's desktop. Visible composition, DPI, multi-window and release qualification remain separate.
