# T17 editable-element validation

Headless Windows x64, 2026-11-09. Interactive typing, visual review and post-move
GPU smoke remain pending user computer availability.

The application builds with a typed editor entity, explicit heap store/controller,
ordered-event dispatch and staged controller/entity publication. Component checks
cover focused text action, Space not activating a button, model insertion,
stale-text rejection until rebuild, click caret, captured drag selection, clipped
highlight, aborted committed-hit-source preservation, blur/disable cancellation,
empty-line visible caret and invalid description selection rejection.

Long-line checks use the full 2048-byte editor capacity, retain caret reveal, and
map hits near the end of the scrolled text. A 5000-pixel field uses several bounded
atlas tiles without duplicating cached text bytes. CPU quad checks reject adjacent
tile overlap and validate the entire scene's UV/pixel requirements. An aborted
shrink preserves committed horizontal hit offsets.

`tools/check.ps1 -Headless` passed safe/unchecked Windows checks, generated-source
and ABI checks, native decoder checks, all compile-fail fixtures and five tooling/
architecture regressions. Portable core/UI checks passed in both compiler safety
modes. Final executables were rebuilt with compiler checks enabled.

These checks verify CPU geometry and native DirectWrite calls; they are not visual
or GPU sampling evidence. Clipboard was added in T18; caret blinking, grapheme/bidi movement, multiline/IME,
accessibility and broad performance/platform qualification remain open.
