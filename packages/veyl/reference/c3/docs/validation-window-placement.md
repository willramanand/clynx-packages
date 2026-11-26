# Initial placement evidence

T217 / V260 / B539 / B540 adds typed startup placement and current restore-bound
queries. The initial native test first fails because the old protocol rejects
the maximized startup bit. After implementation, an old chrome test exposes its
assumption that never-shown hidden fullscreen mutates geometry immediately. The
corrected checks assert staged normal bounds, then fullscreen on first show.

The SDK fake suite executes actual creation/control code for shown maximized and
fullscreen startup, original client restore coordinates/extent, hidden deferral,
single-application repeated show, activate, restore overriding pending state,
fullscreen failure/retry and private flag/fact admission. A suppressed-size case
checks the final fullscreen client snapshot directly. Existing control and
custom-chrome/DPI/frame/fullscreen restoration suites run alongside it. These
tests create fake windows only; no desktop window is shown or activated.

Portable value and Host tests pass copied restore rectangles/tags, checked
accessors, invalid tags/empty geometry, startup intent forwarding and actual
hidden-window query projection. Native Renderer and Host getters reuse existing
checked ownership, state services and coordinate conversion boundaries.

Complete native checked and portable unchecked O1 entries pass against final
immutable wave `window-placement-20261112b` (1,089 project inputs). All frozen
and current project input hashes match. Both executables retain the default
1 MiB stack reservation. The earlier `a` snapshot predates the query projection
helpers and is not final evidence for those helpers.

| Entry | SHA-256 |
|---|---|
| Windows checked O1 | `71bde4c6224df4ef28b4a219ef49fcf1e1f6acb4ee0d5d0465c324f6a5e9079b` |
| Portable unchecked O1 | `477a4724d4231ada3a59888e0ac287bdda7522842fa25218bbee0a69fbfa595e` |
 No visible startup,
snap, multi-monitor movement or broad DPI/IME/accessibility/performance
qualification is established by these checks.

This completes the scoped implementation gaps previously listed for WINDOW-03:
native options, chrome, fullscreen, read-only displays and DPI transport. Its
evidence also includes T139, retained-density interaction checks, T215 movement
policy and T216 background requests/renderer policy. Live multi-window/render/
input and monitor qualification remain separately unearned under WINDOW-05.
The fixed denominator and weights stay unchanged; API coverage remains unset.
All 67 tooling tests pass, as do the updated progress-ledger test and API
inventory check (76 reviewed mappings).

WINDOW-03 is earned for the implemented/executed native API and transport scope.
Evidence: `validation-history.md#validation-t139`, `validation-history.md#validation-t167-t169`,
`validation-windows-interaction.md`, `validation-windows-movable.md`,
`validation-window-backgrounds.md` and this report. WINDOW-05 stays unearned;
visible placement, multi-window interaction, monitor movement/DPI and snap are
still unqualified. The unchanged 100/90 planning denominator now yields 61%
overall and 68% Windows (61/90); this is not API coverage or release readiness.
