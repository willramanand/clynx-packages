# T139 read-only display snapshot evidence

V174 adds copied display snapshots and private Windows enumeration, monitor info,
resource scale and current-awareness queries. It never sets DPI awareness or
creates windows. The native adapter latches callback errors even when an injected
enumerator ignores a stop request; partial snapshots never publish.

Focused native checked/unchecked runs passed 39 independent SDK facts, fake native
callback/HRESULT/UTF16/scale/enum/capacity failures and actual read-only enumeration
compared against independent native queries. The observed desktop had two monitors
and awareness tag zero, unchanged before/after capture. This is focused evidence,
not broad topology/hotplug/Window-DPI qualification. A selected synthetic-provider
checked run also passed. Final integrated Windows runtime and portable core
checks passed in both checked and optimized modes against the 531-input frozen
wave `displays-integrated-20261111a`.

Value tests cover negative coordinates, bounds/work areas, exact/overflow monitor
capacity, empty/missing/duplicate primary, names/scales, stale/foreign snapshot IDs,
atomic chunks/name copies and value copies surviving later captures. The new
shcore link is explicit. No native window/presentation/input/clipboard mutation.
WINDOW-03 remains partial and the fixed planning score stays 52% overall /
58% Windows, Kit excluded.
