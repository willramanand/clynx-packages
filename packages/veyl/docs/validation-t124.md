# T124 exact family aliases and Windows UI-font snapshot

The public borrowed-string helper matches pinned GPUI's exact current/legacy
virtual-family mapping. Windows expands those logical strings through a single
private conversion for file membership, primary face/metrics, whole/range layout
and per-character fallback mappings. Logical Font/cache identities remain copied
C3 values. Alias and concrete spellings may have separate cached IDs.
See [API and documented differences](text-system.md#family-aliases-and-windows-ui-font).

Actual read-only Windows UI discovery matches the concrete installed family's
metrics/advance. An injected private read-only query then supplies the original
project metric family. File membership accepts the logical selector, retained
em bounds/advance remain 18/20px at 20px, and actual shaping agrees. Whole-label
and mixed-font-range raster geometry and every coverage byte match an
independently selected concrete family. Range caret geometry and a responsive
three-row Frame agree. All membership/face/layout/metric/Frame uses share one
copied snapshot query.

An original sparse B source selected through the UI alias also supplies actual
native per-character fallback mapping and the expected AB width of 30px. Alias
selection, cached queries and every staged native owner return to baseline.
No external font is redistributed.

Failure probes cover read-only query failure, empty family, malformed UTF16 and
control characters, all producing a stable copied Segoe UI snapshot. A complete
32-unit native field is bounded without a trailing read. Valid Unicode converts
to copied UTF8. Six independent SDK facts add LOGFONT size/alignment/family
location/field size, query action and strict conversion flag: 112 text/Windows
facts now execute. Pure tests cover both current/legacy alias pairs, supplied
system name, empty supplied system and exact unchanged/case-sensitive names.

Verification completed successfully:

- `tools/check-text-system.ps1`, checked/unchecked: actual aliases, native
  ownership/resolution/metrics and 112 independent text/Windows SDK facts.
- `tools/check-portable.ps1`, checked/unchecked: complete portable core/UI,
  pure aliases and synthetic cache/lifetime regressions.
- `tools/check-typography.ps1`, checked/unchecked: actual broader typography,
  original fonts/features/fallbacks/wrap/paragraph/color/overflow regressions.
- `tools/check-runtime.ps1`, checked/unchecked: complete manifest runtime entry,
  112 text/Windows / 951 wgpu ABI facts and 288 wgpu defaults.
- All 27 tooling tests and `tools/bindings/dwrite.py --check`.

`tools/check-runtime.ps1` runs the complete manifest C3 test entry with private
native packet mocks and SDK facts, without rebuilding the example application.
Checked/unchecked outputs are separate. It does not run tooling or intended
compiler rejections; the complete `tools/check.ps1 -Headless` T123 run records
those unchanged ownership rejection checks separately. Native window/input and
GPU smoke remain separate. No shader or row-raster algorithm changes, and no new
GPU evidence is inferred for this increment.

The process snapshot does not track live font/preference changes. Strict malformed
family handling differs from pinned Rust's lossy conversion. Retained line/
wrapper/provider/generation/reporting services, Window/TextStyle and broad
language/DPI/IME/accessibility/performance/non-Windows qualification remain.
TEXT-08 stays unearned: 52/100 overall and 52/90 Windows (58% rounded), Kit excluded.
The 57 grouped contracts remain partial; audited API coverage is unset.
