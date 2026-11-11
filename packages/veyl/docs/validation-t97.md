# T97: bundled font files and checked source identity

Executed 2026-11-10 on Windows x64. `FontRegistry`/`FontFile` own immutable copied
font input through a private DirectWrite 5 in-memory collection. Explicit
clone/take/release and weak upgrades follow the existing main-thread lease model.
Copied Font selectors borrow checked source identities; callers retain an owner.
Scoped native layouts pin owners until all native format/layout/collection
references have been released. No system-wide font installation or UI is involved.

Original deterministic TrueType fixtures are generated using only Python's
standard library. Both use `GPUI-C3-TestFont`, but A/B advances differ (600 versus
900 units at 1000 units/em). These are original rectangle glyphs, not redistributed
system or design-system fonts. Exact bytes and whole-font checksums have tooling
regressions. See Microsoft's [OpenType table reference](https://learn.microsoft.com/en-us/typography/opentype/spec/otff).

Portable checked/unchecked execution uses an explicit fixture-only fake provider
for ownership/admission. It checks copied names, short-buffer atomicity, absent
families, clone versus assignment, take, weak expiration, slot reuse, moved/closed/
thread guards, empty/oversized/malformed input and lease-full publication cleanup.
This does not imply native font parsing in the portable backend. The same unit
suite executes through the real DirectWrite provider in Windows checks.

Native CPU checks load caller-owned bytes then erase/free them, verify 24 versus
36 pixel advances for `AB` at 20px, find actual nonzero raster coverage, confirm
same-family source-specific cache entries with shared text bytes, and compare
caret/hit/selection geometry. Repeated malformed file attempts balance tracked
COM acquisitions/releases. A native layout survives caller-owner retirement via
its explicit temporary pin. After layout closure, stale selectors reject even
already-cached glyph runs; source reload gets a different key. A missing custom
primary cannot silently use installed Arial, and failed/stale frames preserve
previous committed identity and selected editor geometry.

`tools/check.ps1 -Headless` passes generated SDK bindings/data, ten tooling
regressions, 30 DirectWrite SDK facts, existing WIC/wgpu ABI checks, checked and
unchecked execution, 44 intended compile-time rejections, and final checked
application/check builds. A new negative fixture rejects generic entity-read
copying of an owned FontFile. Portable checked/unchecked suites also pass.

Windows SDK dwrite.h/_1/_2/_3 identities and most-derived overloaded method slots
are pinned in [dwrite-bindings.json](dwrite-bindings.json). The implementation
follows Microsoft's [in-memory loader ownership contract](https://learn.microsoft.com/en-us/windows/win32/api/dwrite_3/nf-dwrite_3-idwriteinmemoryfontfileloader-createinmemoryfontfilereference)
(null owner copies bytes) and [custom font collection construction](https://learn.microsoft.com/en-us/windows/win32/directwrite/custom-font-sets-win10).

This earns TEXT-03 on the planning checklist: 47/100 overall (47%) and 47/90
Windows/shared milestones (52% rounded). Kit and future non-GPUI product layers
remain excluded. The exported-symbol audit remains incomplete, percentage unset.
Multi-file packs, production design fonts, richer typography, other OS text
backends, live font/IME/window/DPI review, accessibility and broad performance
qualification remain open. No GPU presentation or input injection ran.
