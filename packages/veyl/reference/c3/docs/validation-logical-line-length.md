# Stored logical line length

T223/V267 adapts pinned GPUI `ShapedLine::len` and `with_len` from
`crates/gpui/src/text_system/line.rs`, commit
f0d896f2c18a543335eb155f729d36b624695591, Zed Industries, Apache-2.0.
The source copies layout fields/runs and overrides only len, preserving text
and decorations. C3 returns an independently checked owner rather than
consuming an implicit Arc value. Logical uint length is separate from unchanged
physical UTF8 bounds; assignment does not retain ownership.

Views explicitly pin their root layout and flatten view chains. Native layout,
forced glyph positions, source bytes, width, fonts, styles and decoration spans
stay unchanged. Physical glyph indices may exceed reported length. Source
stored-glyph search precedes logical-length end fallback, including its
exactly-one-byte special case. Caret/selection and copy_text retain physical
source bounds. Lazy raster fills/commits use the root cache so both original-first
and view-first painting preserve immutable masks and Atlas keys.

Verified checks:

- Complete Windows native runtime, O1 safe=yes, frozen E,1098 inputs. Authored
  native fonts cover unchanged original/forced glyphs and captured physical
  resources after source release/font reset.
- Complete portable runtime, O1 safe=no, frozen C. Synthetic checks cover
  ordinary geometry, zero/max logical lengths, independent alias/clone/weak
  lifecycle, flattened roots, checked shutdown and object/lease rollback for
  raw/styled publication.
- Independent styled GPU comparison, O1 safe=yes, frozen D:12 representative
  frames,368,640 channel comparisons,0 mismatches. Existing authored geometry,
  independent SDK masks, interval tolerances and integer-translation reuse
  assertion stay intact. Both original-first and view-first lazy cache fills
  run, including forced/features/fallback/COLR/combining, alignment, backgrounds,
  decoration, recolor, clip and use after source closure. NVIDIA RTX5090/621.14,
  observed backend enum6. No native window.
- 67 tooling tests and API inventory check:96 sources,5177 lexical items,
  78 reviewed mappings. Semantic coverage remains unset.

All binaries retain1MiB stack reserve. Every frozen byte and final E input was
hash checked. Portable C compilation inputs are identical in E. D differs from
E only in the native glyph-query fixture, which is outside the standalone GPU
entry. Production implementations are identical across C/D/E. Project inputs
are frozen; external OS/SDK/compiler/registry dependencies and driver remain
environmental. Binary/manifest/source hashes are in
[structured results](logical-line-length-results.json).

Initial checks caught two fixture assumptions and one implementation issue.
B566 expected terminal fallback at an existing glyph origin; pinned search
correctly returns the glyph first. B568 assumed fixed glyph origins replace
the original final cluster advance; lifetime verification now compares original
caret geometry before/after release/reset. B567 was an actual duplicate-raster
issue: the existing Atlas reuse assertion rejected independent view caches.
Root-owned staging/commit fixes it without weakening the pixel oracle.

Reproduction uses `tools/freeze-check-wave.ps1` followed by
`tools/check-runtime.ps1 -Wave <manifest>`,
`tools/check-portable.ps1 -Unchecked -Wave <manifest>` and
`tools/check-styled-line-pixels.ps1 -Wave <manifest>`.

Cursor/split, wider port closure and broad typography/platform/IME/accessibility
qualification remain separate. T220 visible-idle verification and memory
reductions remain open. Planning stays61%overall/68%Windows; Kit excluded from
new work and existing legacy test membership unchanged.
