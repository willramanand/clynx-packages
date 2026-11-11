# T145 independent physical-glyph raster evidence

V179 adds exact-capacity query/fill of caller-owned A8 masks and ordered copied
linear-color/foreground layers. The implementation reuses original physical
Face3 references and new Factory3 grayscale analysis without another layout Draw,
reopening or reshaping. Public and native staging use scoped heap scratch; no
owning/native pointers escape in output.

Focused synthetic checks passed checked and optimized `-O1`. An independently
written native oracle also passed checked and optimized runs. It uses its own
SDK structs, GUID, literal method slots, recommendation/analysis calls and color
transfer, comparing every returned layer bound/color/mask byte. The fixture
matrix covers original COLR A/AB, both palettes and current foreground, same-face
mono B, space/.notdef/fallback/negative bearing, four horizontal phases and
fractional scale. Fourteen injected native failures and a 65-layer stream preserve
caller output and native reference balance. Exact/short output capacities, late
alpha failure, malformed metadata, 64-layer/2048×1024/8MiB limits, clear/clone/
source/thread/stale lifetimes and copied output after line closure execute.

Independent SDK C++ compilation with warnings as errors and 139 C/C3 facts pass,
including the inherited-overload dispatches for Face3 recommendation and Factory3
analysis. Generated declarations pass no-write verification. B403/B405 record
mechanical typing/fixture fixes. B408 records clearing packet receiver storage
through `*self` so transferred/closed buffers clear exactly once.

The 553-input frozen `glyph-raster-routing-20261111a` wave passed complete Windows
and portable suites in both checked and optimized modes.
All 64 tooling tests and the complete 58-fixture frozen compiler-rejection section
passed. No native window, input injection or clipboard mutation was used.

This uses the established C3 linear-color/A8 model. Source BGRA/system gamma,
ClearType RGB, dilation, bitmap/SVG/COLR paint-tree raster, typed atlas upload,
force-width, Window text services and broad platform/font/GPU qualification remain.
Fixed progress remains 52% overall / 58% Windows, Kit excluded; API coverage unset.
