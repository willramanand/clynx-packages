# T126 explicit unwrapped frame line cache

The LineCache owner adapts selected pinned current/previous map and usage rules,
with independent TextLine clones, bounded storage and typed cache/font/frame
indices. See [API, ownership and source differences](line-cache.md).

Actual native checks identify the exact original retained resource across
current and previous hits, without another native reference set. Original calt
feature selectors retain separate 18/12px results; C3 line options produce a
separate 53px/30px line. Range reuse promotes unused feature lines and appends
already promoted usage; truncation affects usage rather than map ownership.
An external original line remains usable after cache closure.

After all caller font owners release and the parent font epoch clears, lazy
cache refresh retires cache-only line weak identities while an external original
line still supplies native geometry. Old indices and FontIds reject. A selector
pinned by an old independent line can admit a fresh font epoch and new cached
native layout. Final cache/line/service releases return every tracked native
owner to baseline.

The fake backend independently counts two native-layout admissions across exact,
canonical-run, previous and repeated range hits. It exercises usage truncation,
unused retirement, independent cache closure and parent close rejection. Foreign/
stale/font-epoch/thread/moved/closed guards execute. Both 32-entry frame maps and
all 128 usage positions reach inclusive bounds. Usage/entry capacity errors leave
maps/logs unchanged. A full usage log still permits a current hit.

Native configure failure publishes no entry. Exhausting line leases rejects a
previous promotion clone without moving its cache owner. With exactly one lease
left, new layout admission succeeds and return-clone allocation fails: staged
layout disposal preserves both maps and usage. No partial entry is published.
These synthetic counts establish cache/ownership behavior, not native fidelity
or measured performance.

Focused native/portable suites and complete manifest runtime entries passed in
checked and optimized unchecked builds, including 112 text/Windows / 951 wgpu ABI
facts and 288 defaults. All 27 tooling checks passed. The new LineCache generic
entity-read rejection was verified independently and registered as fixture 53.
No full 53-fixture rerun is claimed: prior complete 51-fixture T123 and isolated
TextLine T125 rejection evidence remain separately recorded.

No new native ABI, shader, raster algorithm or dependency changes. No new GPU
execution is claimed; no project window, presentation, clipboard mutation or input
injection occurs. Wrapped cache, force-width glyph adjustment, retained-line
paint, full glyph/provider/generation/reporting/Window services and broad language/
DPI/IME/accessibility/performance/non-Windows qualification remain. TEXT-08 stays
unearned: 52/100 overall, 52/90 Windows (58% rounded), Kit excluded. The 57 grouped
contracts remain partial; audited API coverage is unset.
