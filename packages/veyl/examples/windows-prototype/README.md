# Waypoint Windows prototype

Build with `./tools/build-prototype.ps1`. Run `./tools/run-prototype.ps1 -Headless`
for window-free layout, interaction, background-work and cleanup checks. Run
`./tools/run-prototype.ps1` to open the native app.

Overview, Library, Activity and Settings share one app-owned model. Search filters
the sample library; preparing a sample computes checksums over embedded content
on real background workers. Opening a sample changes the in-app preview/activity.
These actions do not install or launch external applications.

Use Tab/Shift+Tab and Enter/Space, Ctrl+F to search, Ctrl+1–4 to navigate, and F6 to
switch between the Glacier and Copper palettes. Escape closes the native app.
The app uses installed Windows fonts and generated original artwork, without Kit.
The session explicitly owns its text service and binds it before creating the
Tree. Built-in labels use retained glyph painting. The session samples Windows
text-rendering settings once and refreshes renderer capability before rebuilding;
unsupported renderers use grayscale glyphs. Headless mode has no renderer and
exercises that same grayscale fallback without creating a window.
The toolbar uses native minimize, maximize/restore and fullscreen controls.
Reduced motion replaces the changing progress-bar width with a static track;
background verification and its numeric progress continue.
Navigation and library selection colors ease to their new state over180ms;
verification progress eases over120ms. These finite transitions use the shared
Timeline/frame scheduler and advance only after successful native presentation.
Reduced motion applies static endpoints immediately. Completed or cancelled
transitions leave no recurring idle frame requests.
Settings can open a native folder picker and an information prompt. The chosen
folder is a session-only preference; sample verification does not write into it.
The export action selects a destination with the native save dialog; it writes
no file. Selection, cancellation and errors appear in Settings.
Dialogs are synchronous and modal. A valid active window on the calling thread
is used when available, with a parentless fallback; no window owner is retained.
Headless mode never opens dialogs or invokes shell operations.

The executable declares PerMonitorV2 awareness at startup. Monitor density is
applied to fresh text masks and final drawing geometry; layout, fonts, editing,
scrolling and hit testing stay in logical pixels. Headless checks include
96→144→192→96 DPI transitions and the device caret boundary. Initial client size
is 1160×780 logical pixels; the native minimum remains 440×520 device pixels.
The manifest belongs to this executable and does not change an embedding host.
The native loop supplies a scoped scene-preparation callback during window
move/resize. It applies fresh monitor density/client extent before painting;
unchanged and minimized preparation stays idle. Headless mode exercises that
actual preparation path at1x/1.5x/2x and returns to the original layout. The
16ms modal timer is a fallback; live drag/display smoothness remains unqualified.

This is a runnable framework workbench, not full Windows parity. Network services,
real package installation, persisted preferences, full accessibility and broader
IME/DPI/platform qualification remain separate work.
