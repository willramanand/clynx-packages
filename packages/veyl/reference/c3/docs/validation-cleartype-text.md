# ClearType and prototype integration validation

T235–T243 implement V279–V286. The complete optimized Windows checked suite
passes wave `cleartype-prototype-20261112a` with 1,155 selected inputs. The complete
optimized portable unchecked suite passes corrected wave
`cleartype-prototype-20261112b` with 1,156 inputs. Every B snapshot and current
input hash matched before subsequent work began. The staged milestone still
matches every selected input after standard newline normalization. The only
A→B changes are two portable fake-raster/probe files
and their new focused entry; Windows, GPU and compiler-rejection inputs match.
Results are reused only for those unchanged scopes. All 114 distinct canonical
compiler-rejection fixtures pass at the intended diagnostics. The canonical
table and extraction helper hashes match before/after execution; no fixtures
are missing or duplicated. See [result identities](cleartype-text-results.json).

Native focused checks compare ClearType texture bounds and every RGB0 channel
with independent DirectWrite SDK analysis, including four phases and scaled em.
Existing A8/COLR behavior, copied settings, malformed/partial native results,
capacity errors and cleanup are checked. Independent synthetic GPU checks verify
unequal RGB, BGR, opacity, correction, pipeline order, preserved target alpha,
shared sRGB image view and forced feature-disabled admission. Both optimized
checked and unchecked modes reach the full assertion set under Auto (actual
Vulkan) and explicit DirectX12 on the local NVIDIA adapter.

The live actual-glyph oracle passes O1 checked and unchecked, each36frames /
737,280channel comparisons /0mismatches /maximum ideal error1/255. It includes
four bound Tree styled-label cases at1x/1.25x, uses independent SDK RGB/A8 masks,
and closes Tree/App/text/font owners before uploading copied output to the GPU.
767 unequal native RGB texels establish that this is not a grayscale oracle.

Focused Tree tests cover automatic Host policy, unsupported/transparent/settings
fallback, explicit/inherited/default-reset modes, plain/rich/editable/wrapped/
clamped/truncated text, device geometry, full RGBA cache replay, gamma through
opacity, context invalidation and failed-frame authority. Native O0/O1 and
portable O0 checks pass.

The actual prototype passes100production frames in O0 and O1 checked builds:
all16screen/skin/size combinations,1x/1.5x/2x/1x transitions, input/editing/scroll,
async verify/cancel, settings, finite motion/reduced-motion/idle/cancel and cleanup.
Headless execution explicitly verifies retained grayscale fallback; no native
window is opened. Nine example/manifest/build-tool input hashes match before and
after final O1 execution. The executable retains1MiB stack; source identities are
recorded separately because prototype inputs are outside the core wave membership.

Those real screens exposed B586–B590: global metadata64, stale DPI raster keys,
frame-layout32, duplicate snapshot identities and whole-line work64 were all
insufficient. The fixes preserve sprite authority and atomicity: compact flat
metadata, exact content reuse, bounded retained-cache replacement, explicitly
sized text pools, and separately owned whole-line staging. Focused tests cover
exact saturation, retained handles, both atlas rollback paths, native failures,
working pointer stability and large-line admission. Default resource64/256 limits
remain unchanged. Text pool behavior matches the existing checked algorithm;
its parity tooling test passes, as do all 72 tooling tests. New disposable payload
read/write fixtures reject at the intended static guards. B592 corrects an older
synthetic shelf-failure fixture: different glyph IDs had identical copied masks,
so exact content reuse correctly shared their tile. Probe-only unequal mask bytes
restore the intended late-allocation failure without changing production equality.

Source color/compositing remains the documented C3 linear contract, rather than
an encoded Windows swapchain. Existing explicit COLR preference/fallback and
broader source paint closure still require audit; this is not a global parity
claim. No visible compositor, broad font/script, live IME/accessibility, measured
idle CPU/memory, non-Windows execution or release qualification is implied.
Planning remains61%overall/68%Windows, Kit excluded; API coverage is unset.
