# T125 explicitly retained original text layouts

TextLine owns an original private native layout through explicit C3 leases.
Copied source/fonts/options/cluster metadata support stable geometry and wrapper
queries. Font IDs can clear independently; outstanding line owners reject
service closure before mutation. See [API, limits and differences](retained-lines.md).

Actual native checks compare every original m/zero cluster boundary/position/
advance with independent scoped shaping. Caller source mutation changes no
retained bytes. Configured line metrics, caret, hit and selection agree with
independent native queries, while the retained native layout pointer and tracked
owner count remain stable. Original-cluster wrapping runs at normal depth 16.
Typed font-ID runs preserve different calt settings and expected 12/18px advances.
Empty layout and explicit empty-font runs have no fabricated cluster/run. A
supplementary scalar preserves UTF8 boundaries and rejects split-scalar caret
queries. Bad run coverage and hard lines reject before owner publication.

Filling 256 line leases then attempting a fresh native layout exercises actual
successful native staging followed by failed owner admission: every staged
reference closes, and the earlier line remains usable. Explicit primary/policy
pins survive release of every caller source owner and font-cache clear. Original
fallback B geometry remains 18px while AB is 30px. Registry close observes those
line owners. Final line release expires line/source/policy weak identities and
returns tracked native owners to baseline. Borrowed selector copies then expire.

The fake backend independently counts one layout across repeated queries and
checks exact copied source/metadata, alias versus clone/take, weak expiry, foreign/
thread/moved/closed guards, atomic service close and independent font-ID epochs.
Configure and later cluster failures publish no owner. All 64 resource slots and
256 leases are exercised; failed staging closes once and lease reuse recovers.
These synthetic counts establish ownership/query behavior, not native fidelity
or performance. A new compiler fixture rejects generic entity.read copying of
TextLine; ordinary C3 assignment still aliases a lease.

Checked/unchecked focused native and portable suites and 27 tooling tests passed.
The new intended compiler rejection was checked independently and registered as
the 52nd fixture in check.ps1. The complete checked and unchecked runtime entries passed with
112 text/Windows / 951 wgpu ABI facts and 288 defaults. No full 52-fixture
compiler-rejection rerun is claimed: the prior T123 complete 51-fixture pass and
the new isolated rejection remain separately recorded.

No shader/raster algorithm or runtime dependency changes. No new GPU evidence is
claimed, and no project window, presentation, input injection or clipboard
mutation occurs. Frame cache/reuse indices and retained-line painting, full raw
shaped glyph/font facade, provider/generation/reporting/Window services and broad
language/DPI/IME/accessibility/performance/non-Windows qualification remain.
TEXT-08 stays unearned: 52/100 overall, 52/90 Windows (58% rounded), Kit excluded.
The 57 grouped contracts remain partial; audited API coverage is unset.
