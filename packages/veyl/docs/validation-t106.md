# T106: parsed/raster cache over named SVG providers

Executed 2026-11-11 on Windows x64. Cache keys use copied canonical asset names,
exact output sizes and explicit color/alpha mode. Source/document/image owners
are independent checked leases. External registries retain their existing storage
lifetime requirements; the cache never closes them. No native dependency or shader
code changes. Selected source/render contracts remain pinned to T104/T105 GPUI
references; the bounded C3 cache and resource-admission policy are original.

Portable checked and optimized unchecked suites execute the actual resvg kernel.
Tests verify hit image identity with distinct leases, one parsed document shared
across three size/mode variants, one source/parse attempt for those variants,
unchanged entries/recency after missing or malformed sources, and registry closure
guards while cached owners exist. Invalidation drops all variants and parsed state;
returned images survive cache close independently. Native parsed-document counters
return to their baseline after cleanup.

Separate limits exercise raster eviction while retaining parsed data, document
eviction with all paired images, and document LRU refresh on an image hit. Images
held by callers remain readable after eviction; weak references expire after the
last independent owner retires. Full image/document registries, caller output-lease
failure and hit-clone exhaustion preserve entries/LRU, release unpublished parsed
trees/raster resources and permit retry. Source-pin failure and invalid limits keep
the cache unopened. Address/thread/mode/size/clock guards and closure after empty
external stores close execute in both build modes.

Typed provider callbacks attempt lookup/invalidate/clear/close/stats reentry and
receive CACHE_BUSY. A staged provider fault publishes no cache entry. Changed
provider bytes do not affect a hit; explicit invalidation loads the new blue image
while prior red snapshots remain unchanged. Cache disposal marks its closed
tombstone before the last provider model disposer runs. An Element image frame
finishes with copied RGBA pixels and unchanged hit behavior after both the caller
and cache owners retire during frame admission.

The explicit offscreen GPU tool passes **45 frames / 1,352,064 channel comparisons**
in checked and unchecked builds on NVIDIA GeForce RTX 5090, reported driver 621.14,
Vulkan backend enum 6. Three named cached SVG frames cover color, alpha+tint+clip
and a repeated color hit. Their counters show one source/parse attempt, two raster
attempts and one hit. They compare rendered pixels with CPU raster bytes; the
existing CPU vector fixtures independently check SVG interpretation. T103's
UNORM8-factor precision envelope is retained, including a maximum 6/255 deviation
from ideal dark RGB. No native window, surface, presentation or input injection.

Windows headless checks pass checked/unchecked runtime suites, both cache runner
registrations, 13 tooling tests, 50 intended compile-time rejections (including
generic cache copies), existing generated/data/ABI checks and final checked builds.
No broad platform, timing, memory, idle, IME or accessibility qualification runs.

The fixed checklist's SVG/icon-rendering-and-providers category now has parsed
static assets, named embedded/custom sources and reusable raster output through
real CPU/GPU execution. This earns RENDER-06 without changing weights or scope:
**49% overall / 54% Windows** (49/90 shared/Windows points), Kit excluded. It does
not close the full SVG/Asset/Window APIs: generic async tasks, App dependencies,
DPI/supersampling, remaining SVG content and other platforms remain partial.
