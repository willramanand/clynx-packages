# T163 retained styled glyph rendering

The650-input immutable `styled-glyph-line-20261111a` wave passes complete native
and portable O1 suites with compiler safety enabled and disabled. Both independent
GPU runs pass12 representative frames /368,640 channels with zero mismatches,
maximum ideal distance1/255 and propagated interval span7; the established
precision oracle is unchanged. Manifest SHA256:
`c64ba7942ec2f5d467cdce27bb6cdd6d3e09ab8613ff5ddd54c90d26aab3c315`.

Copied styled operations combine original/forced glyphs, per-glyph foreground,
backgrounds, underline/strike and existing flat-COLR layers. Paint-time line height,
alignment/reference width and source partial-ligature/zero-width/background
endpoint arithmetic have authored native/synthetic cases. Packets survive source
closure; glyph handles remain Atlas identity/epoch checked. Background-only
preparation avoids raster/upload and remains usable after Atlas reset.

Raster-cache/Atlas/caller publication and Scene visible-count changes are staged.
Existing lazy original Draw/font metadata caches may populate independently.
Focused optimized native/synthetic and independent SDK mask/origin GPU evidence
covers representative fractional, forced, fallback, features, combining, palette,
recolor/translation/clip and late-failure/lifetime cases. The changed verification
script entrypoint tooling test and all58 relevant tooling tests pass. The
compiler-rejection suite was not rerun for these copied values; previous ownership
guards remain unchanged.

Wrapping, custom underline callbacks, broader color formats and exhaustive
phase/scale/platform matrices remain. No window/input/clipboard interaction or
broad IME/accessibility/performance qualification is claimed. Fixed planning
progress remains54% overall /60% Windows, Kit excluded; API coverage remains unset.
