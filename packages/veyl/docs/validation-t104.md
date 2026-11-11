# T104: parsed static SVGs and tinted vector icons

Executed 2026-11-11 on Windows x64. The private SVG kernel uses resvg/usvg 0.46.0
and tiny-skia 0.11.4 from pinned GPUI's dependency lock. All 37 selected registry
packages are exact-version/checksum locked. Source identities and license notice
hashes are retained in native/svg/pin.json; imported notices preserve exact bytes.
An explicit bootstrap fetched five missing pinned archives into the project-local
cache; ordinary builds remain offline and application startup downloads nothing.
The original C3 wrapper shares GPUI's ExactSize raster pattern, preserving upstream
Apache attribution. It adds no Kit code or integration into Helios.

Public C3 Registry/Document/WeakDocument ownership uses explicit clone/take/release
and checked upgrades. Native packets/pointers stay in render/svg; a typed private
Vector seam separates them from the asset API. Source XML is needed only during
parse. COLOR raster returns straight-alpha sRGB RGBA images, explicitly converted
from premultiplied native pixels; ALPHA preserves antialiased coverage with white
RGB for existing image tint. Exact sizes, private ABI version/size, source/node/
nesting and finite-scale bounds validate before publication. Unsupported elements
and nonlocal hrefs reject according to the [static subset](svg-assets.md).

Portable checked and optimized unchecked execution uses the actual native kernel.
Independent anchors check a half-alpha #804020 rectangle, transparent exteriors,
nonuniform exact-size scaling, 96-DPI point units, gradients, circles with clip
paths, antialiased edges, even-odd holes and local use/translate. Caller mutation
does not change parsed geometry. Clones, alias rejection, take, weak retirement,
slot reuse, thread/moved/closed guards, malformed UTF8/XML, unsupported content,
input/node/depth limits, lease/object/target-image capacity, finite-scale overflow
and successful retry execute. A private native allocation counter verifies parsed
document retirement and cleanup after failed registry admission. Rust operations
contain ordinary panics at the FFI boundary; process-aborting allocation failures
are not claimed recoverable.

Element tests exercise existing picture fit/corners and copied atlas bytes after
document/source retirement. Failed SVG frames preserve committed scene and exact
element identities. CustomContext.sprite checks phase before owner access,
translates local coordinates once, copies atlas pixels and respects paint rollback;
explicitly adopted payloads release cloned images through existing reverse cleanup.

The actual GPU pixel tool now passes **44 frames / 1,321,344 channel comparisons**
in checked and unchecked builds. Two added SVG frames test COLOR and ALPHA output,
tinting, clipping, alpha blending and image upload after source image retirement.
The adapter reports NVIDIA GeForce RTX 5090, driver 621.14, Vulkan enum 6. Precision
bounds and the maximum 6/255 ideal dark-RGB deviation retain the T103 documented
UNORM8 factor envelope; alpha is checked independently. GPU upload compares
against CPU raster bytes; CPU vector anchors separately check SVG interpretation.
No native window, surface, presentation or desktop input runs.

Windows `tools/check.ps1 -Headless` covers generated/data/ABI checks, 13 tooling
regressions, 46 intended compile-time rejections, checked/unchecked runtime checks
and final checked builds. Both SVG modules are invoked by the Windows and portable
runners; a focused tooling check guards their registration. Existing 951 wgpu ABI
facts, 288 descriptor defaults and DirectWrite/WIC checks remain unchanged.

Planning estimates remain **48% overall / 53% Windows**, Kit excluded. Static SVG
rendering advances partial RENDER-06; named provider/cache services and the full
SVG facade remain open, so no full checklist point is added. Live/DPI, broad visual/
performance/IME/accessibility and macOS/Linux qualification remain unexecuted.
