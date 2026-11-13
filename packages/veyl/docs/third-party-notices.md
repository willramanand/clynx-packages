# Third-party notices

The T87 layout conversion and device-pixel rules follow the pinned GPUI adapter,
style, geometry and utility references. GPUI's crate declares Apache-2.0; its
notice is retained in [third_party/gpui/LICENSE-APACHE.txt](../third_party/gpui/LICENSE-APACHE.txt),
from pinned `crates/gpui/LICENSE-APACHE`, blob
`1cd601d0a3affae83854be02a0afdec3b7a9ec4d`, copyright 2022–2025 Zed Industries,
Inc. The native kernel's package metadata records MIT and Apache-2.0 terms;
this does not introduce a runtime dependency on the Rust GPUI crate. Source
identities and original C3/private packet boundaries are documented in
[T87 validation](validation-history.md#validation-t87) and [the port map](port-map.md).

The Windows layout engine and isolated bridge checks use Taffy 0.15.0 and selected supporting
crates. Exact identities and retained licenses are recorded in
[layout dependency notices](../third_party/layout-dependencies.md). This
kernel is selected in the Windows production build; the experimental C3
frontends remain excluded.

The QOI adapter reuses the C3 v0.8.5_1 standard-library codec. C3 is copyright
2022–2026 Christoffer Lernö and contributors, MIT licensed; the pinned upstream
[license](https://github.com/c3lang/c3c/blob/v0.8.5_1/LICENSE) is retained in
[third_party/c3/LICENSE.txt](../third_party/c3/LICENSE.txt). The codec source file
in the pinned compiler archive has SHA256
`130d2b47d3b4c445c7820b631ea9fa65045d894638fd322e7d5ec3f75b18c185`.
No codec implementation text is copied into project source. The original C3
adapter adds bounded preflight and an initial-run compatibility normalization,
checked against independent packets from the
[QOI 1.0 specification](https://qoiformat.org/qoi-specification.pdf).

The generated raw declarations, default constructors and verification facts are
derived from the pinned WebGPU-Native headers distributed with wgpu-native.

WebGPU-Native header copyright: 2019-2023 WebGPU-Native developers.
SPDX-License-Identifier: BSD-3-Clause.

Redistribution and use in source and binary forms, with or without modification,
are permitted provided that the following conditions are met:

1. Redistributions of source code must retain the above copyright notice, this
   list of conditions and the following disclaimer.
2. Redistributions in binary form must reproduce the above copyright notice,
   this list of conditions and the following disclaimer in the documentation
   and/or other materials provided with the distribution.
3. Neither the name of the copyright holder nor the names of its contributors
   may be used to endorse or promote products derived from this software without
   specific prior written permission.

THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS" AND
ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE IMPLIED
WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE ARE DISCLAIMED.
IN NO EVENT SHALL THE COPYRIGHT HOLDER OR CONTRIBUTORS BE LIABLE FOR ANY DIRECT,
INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL DAMAGES (INCLUDING,
BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR SERVICES; LOSS OF USE,
DATA, OR PROFITS; OR BUSINESS INTERRUPTION) HOWEVER CAUSED AND ON ANY THEORY OF
LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT (INCLUDING NEGLIGENCE
OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE OF THIS SOFTWARE, EVEN IF ADVISED
OF THE POSSIBILITY OF SUCH DAMAGE.

Native extension declarations come from gfx-rs/wgpu-native, licensed under
[MIT or Apache-2.0](https://github.com/gfx-rs/wgpu-native/tree/v29.0.1.1).
The binaries and compiler are downloaded into ignored local development folders;
their upstream license and dependency notices also apply to any future packaged
distribution. The entity/context slice is an original C3 behavioral adaptation
using the pinned GPUI references in [port-map.md](port-map.md). No Rust
implementation text or GPUI Kit implementation source was copied.

The first Kit Button/theme slice is also an original C3 behavioral adaptation.
The referenced Longbridge GPUI Kit Button, sizing and theme sources are pinned
and attributed in [port-map.md](port-map.md#t38-kit-button-and-theme-references).
Its C3 palettes and bounded value API are project choices; no upstream palette,
theme configuration or Rust implementation text is incorporated.

The Windows key-preview adapter follows selected GPUI Windows preview/translation
behavior from the same pinned Zed reference. Source identities and attribution
are recorded in [port-map.md](port-map.md#t42-windows-key-preview-and-translation-decision).
Its native/C3 ticket protocol and conversion code are original implementations;
no Rust implementation text is copied.

The Windows text adapter uses the operating system's DirectWrite implementation
and font collection. Private ABI declarations and generated method-slot metadata
are derived from Microsoft's Windows SDK 10.0.26100.0 `dwrite.h`, `dwrite_1.h`, `dwrite_2.h` and `dwrite_3.h`. SDK copyright and
license terms belong to Microsoft. No DirectWrite implementation or system fonts
are copied into this repository or redistributed. Microsoft API documentation is
linked from [the text API notes](api-design.md#shaped-text).

The private image adapter uses operating-system Windows Imaging Component codecs.
Generated GUID/method-slot declarations and independent ABI facts derive from the
same SDK's `wincodec.h`; identities are in [wic-bindings.json](wic-bindings.json).
No WIC implementation or OS color profiles are copied or redistributed. Image
fixtures and the checker sample are original project data.

Unicode 17.0.0 grapheme properties and conformance cases are derived from Unicode,
Inc. data files, Copyright 2025 Unicode, Inc. The complete Unicode License V3
notice is retained in [third_party/unicode/LICENSE.txt](../third_party/unicode/LICENSE.txt).
Source URLs/SHA256 identities are recorded in [unicode-data.json](unicode-data.json).
The C3 boundary algorithm is an original implementation of UAX #29 revision 47;
no third-party implementation text was copied. Generated tables and test fixtures
retain Unicode attribution. Runtime code does not download Unicode data.

The TrueType fixtures in `tests/data/fonts` contain original project rectangle
glyphs generated by `tools/fixtures/fonts.py`. They incorporate no third-party
font software or outlines and are not production design-system typefaces.

T98 selected font metric scaling, signed glyph/font bounds and baseline/underline
formulas adapt pinned GPUI `text_system.rs` and `gpui_windows/direct_write.rs`.
Copyright Zed Industries, Apache-2.0; source identities are in the port map.
The retained GPUI license applies; C3 ownership and native ABI code are original.

T99 gradient values, angle/aspect mapping and selected Oklab transforms adapt
GPUI `color.rs` and Windows `shaders.hlsl`, copyright Zed Industries, Apache-2.0.
Source identities are in the port map; the existing retained GPUI license applies.
The C3/renderer boundary and exact sRGB output conversion remain original.

T100 BoxShadow fields, window placement/layering and Gaussian mask adapt pinned
GPUI style/window/scene and Windows shader sources, copyright Zed Industries,
Apache-2.0. Exact identities are in the port map; the retained GPUI license applies.
C3 lifetime/admission and reused instance payload boundaries remain original.

T101 corner fields/clamping and solid asymmetric inner-border rules adapt pinned
GPUI geometry and Windows shader sources, copyright Zed Industries, Apache-2.0.
Source identities are in the port map; the retained GPUI license applies.

T102 BorderStyle and selected fitted side/arc dash rules adapt pinned GPUI scene
and Windows shader sources, copyright Zed Industries, Apache-2.0. Exact identities
are in the port map; the retained GPUI license applies. C3 value/range boundaries
and defined zero-side/corner guards remain original.

T104 uses private resvg/usvg 0.46.0 and tiny-skia 0.11.4 kernels from the pinned
GPUI lock. The adapted ExactSize sizing pattern retains Zed's Apache-2.0
attribution. All 37 selected registry packages, exact versions/checksums and
redistributed license notices are listed in
[SVG dependency notices](../third_party/svg-dependencies.md) and native/svg/pin.json.
The C3 ownership/private ABI/custom sprite integration is original.

T105 selected AssetSource.load/list/default-source contracts follow pinned GPUI
assets.rs, copyright Zed Industries, Apache-2.0. Existing retained GPUI license
applies; source identity is in the port map. The C3 ownership/scope/provider code
is original and adds no native dependency.

T107 FontFeatures values/lookup/calt helper and selected DirectWrite default
feature policy adapt pinned GPUI text_system/font_features.rs and Windows
direct_write.rs, copyright Zed Industries, Apache-2.0. The retained GPUI license
applies. New GSUB/rectangle test font software and outlines are original project
fixtures generated from the public OpenType format specification.

T108 selected UTF8 FontRun conversion and shared-layout ranged font application
adapt the already pinned GPUI text_system.rs and gpui_windows/direct_write.rs,
copyright Zed Industries, Apache-2.0. The retained GPUI license applies. Bounded
copied C3 representations and explicit checked source handling are original.

T109 selected TextRun/decoration values, glyph grouping and solid baseline formulas
adapt pinned GPUI text_system.rs, text_system/line.rs, style.rs and window.rs;
native paint-boundary sizing follows gpui_windows/direct_write.rs. Copyright Zed
Industries, Apache-2.0; the retained GPUI license applies. C3 private effects,
transactional layered atlas and explicit source handling are original.

T110 selected centered line-baseline/solid-decoration formulas follow pinned GPUI
text_system.rs and text_system/line.rs, copyright Zed Industries, Apache-2.0.
The retained GPUI license applies. C3 LineOptions, private line-box normalization
and signed character tracking are original; no new native dependency is added.

T111 selected underline geometry/snapping/exclusion behavior and wave coverage
adapt pinned GPUI window.rs/util.rs and gpui_windows/shaders.hlsl, copyright Zed
Industries, Apache-2.0. The retained GPUI license applies. C3 checked geometry,
private mode packing and rich/custom integration are original; no new dependency.

T112 selected greedy segment-transition/last-opportunity/emergency/clamp rules
adapt pinned GPUI text_system/line_layout.rs; segmenter configuration follows
text_system/line_wrapper.rs. Copyright Zed Industries, Apache-2.0; the retained
GPUI license applies. Copied C3 cluster/row representation and private ICU ABI are
original. The native ICU dependency uses exact upstream registry versions and
checksums; retained package licenses and notices, including Unicode-3.0, are
listed in [text dependency notices](../third_party/text-dependencies.md) with
hashes in native/text/pin.json. The new AB ligature test font is original.

T113 wrapped atlas/cache, glyph-description selection and moved-row ink handling
are original C3 implementation over T112's attributed wrap plan. The new negative-
bearing rectangle font is original project software/outlines. Private DirectWrite
structure declarations follow the existing pinned SDK; no new dependency is added.

T114 selected known/available-width TextLayout measurement behavior adapts pinned
GPUI elements/text.rs, copyright Zed Industries, Apache-2.0. The retained GPUI
license applies; source identity is in the port map. Copied opt-in descriptors and
Frame integration are original, with no new native dependency.

T115 selected aligned_origin_x/row offsets and partial-glyph style skipping adapt
the already pinned GPUI text_system/line.rs, copyright Zed Industries, Apache-2.0.
The retained GPUI license applies. C3 row/source geometry, layered wrapped cache
and private effect-plus-cluster filtering are original; no new dependency.

T116 selected LF physical-line splitting and source TextRun consumption adapt
the already pinned GPUI text_system.rs, copyright Zed Industries, Apache-2.0.
The retained GPUI license applies. Copied paragraph values/span clipping, staged
atlas composition, raster phase and stack-pressure fixes are original C3 work;
no new dependency is incorporated.

T117 selected Start/End/Middle decisions, affix style inheritance and honestly
shaped fit guard adapt the pinned GPUI text_system/line_wrapper.rs and
elements/text.rs, copyright Zed Industries, Apache-2.0. The retained GPUI license
applies. Bounded copied C3 plans/output, checked span remapping and scoped native
measurement are original; no new dependency is incorporated.

T118 wrapped word/last-line/newline/indent truncation and directional fallbacks
adapt that same pinned GPUI line_wrapper.rs, copyright Zed Industries,
Apache-2.0. Copied LF output/span integration and scoped C3 measurement remain
original. No new dependency is incorporated.

T119 selected responsive known/available-width, overflow and honest-fit decisions
adapt the same pinned GPUI elements/text.rs and line_wrapper.rs, copyright Zed
Industries, Apache-2.0. The copied C3 overflow descriptor, global hard-plus-soft
row policy, staging and content clipping are original; no new dependency or native
ABI subset is incorporated.

T120 selected native COLR enumeration and scoped glyph analysis follow pinned
GPUI crates/gpui_windows/src/direct_write.rs, copyright Zed Industries, Apache-2.0.
The retained GPUI license applies. Microsoft DirectWrite declarations use the
existing pinned Windows SDK; additional selected slots/structures have independent
C++ ABI facts. The deterministic COLR v0/CPAL font and its original component
outlines/palettes are generated by this project. Ordered cropped coverage planes,
checked C3 color handles, linear scene composition and static Frame integration
are original; they do not reproduce the upstream encoded bitmap/gamma policy.

T121 ordered fallback-family lists and coverage mapping/system-tail/first-format
policy adapt pinned GPUI text_system/font_fallbacks.rs and
gpui_windows/direct_write.rs, copyright Zed Industries, Apache-2.0. Explicit C3
policy/file leases, bundled-source mappings, weak selectors and transactional
publication are original. The Windows ABI uses the existing pinned SDK. Three
new sparse-coverage fonts are generated from original project outlines; no
external font software or new runtime dependency is redistributed.

T122 selected TextSystem metric caching, FontId/glyph query and em/ch/helper
contracts adapt the existing pinned GPUI text_system.rs and Windows metric
conversion, copyright Zed Industries, Apache-2.0. Explicit C3 service/epoch IDs,
file/policy pins and bounded copied caches are original. The metric fixture's
outlines, explicit OS/2-v2 values and generator are original project work; no
additional native runtime dependency or external font is incorporated.

T123 primary-font default order and direct/missing/fallback resolution cache
behavior adapt the existing pinned GPUI text_system.rs, copyright Zed Industries,
Apache-2.0. Explicit stack ownership, mutable transactional configuration, bounded
cache replacement, checked fault propagation and lifetime guards are original C3
choices. No additional runtime dependency or redistributed font is introduced.

T124 exact virtual-family mapping and the Windows icon-title system-font query
adapt the already pinned GPUI text_system.rs and gpui_windows/direct_write.rs,
copyright Zed Industries, Apache-2.0. Strict decoding, stable copied snapshot and
explicit logical C3 selector/cache identities are original integration policies.
No external font or additional runtime dependency is incorporated.

T125 selected retained original-line/geometry contracts adapt the already pinned
GPUI text_system.rs and line_layout.rs, copyright Zed Industries, Apache-2.0.
Explicit C3 line leases, copied source/cluster metadata, native/file/policy lifetime
and independent font-clear semantics are original integration policies. No new
native runtime dependency or font is incorporated.

T126 previous/current frame promotion, usage logs and reuse/truncate/finish
behavior adapt the already pinned GPUI line_layout.rs LineLayoutCache,
copyright Zed Industries, Apache-2.0. Explicit bounded C3 cache ownership and
checked frame indices are original integration policies. No dependency added.

T127 selected WrappedLineLayout original-retention/width/size contracts adapt the
already pinned GPUI line_layout.rs, copyright Zed Industries, Apache-2.0.
Explicit checked wrapper/child leases and copied row plans are original C3 policy.
No new dependency or redistributed font is incorporated.

T128 selected wrapped frame-map and underlying-line reuse rules adapt the already
pinned GPUI LineLayoutCache, copyright Zed Industries, Apache-2.0. Clamp-aware keys,
explicit staged C3 ownership and checked dual frame ranges are original policies.
No new runtime dependency or font is incorporated.

T129 selected native font-set aggregation follows the pinned GPUI Windows
collection-loading pattern, copyright Zed Industries, Apache-2.0. Explicit C3
collection/source ownership and the original bold TrueType fixture are project
work. No external font or new native runtime dependency is incorporated.

T201 rich clipboard hashing adapts SeaHash4.1.0 streaming rounds, with exact GPUI string framing independently checked. The verified package declares MIT and authors ticki and Tom Almeida; package checksum, VCS identity and preserved declaration/terms provenance are recorded in [SeaHash attribution](../third_party/seahash/README.md). No runtime Rust dependency is introduced. ClipboardItem and Windows clipboard behavior follow the already pinned Apache-2.0 GPUI source; source headers retain attribution.

The private Windows accessibility bridge (`native/accessibility`) uses AccessKit
`accesskit` 0.24.1, `accesskit_consumer` 0.38.0 and `accesskit_windows` 0.34.0
(The AccessKit Authors, MIT OR Apache-2.0) plus their pinned registry graph; exact
identities and retained licenses are in [accessibility dependency notices](../third_party/accessibility/README.md).
`accesskit_windows` 0.34.0 is **vendored and locally patched** in
`native/accessibility/vendor/accesskit_windows-0.34.0` (`[patch.crates-io]`): UIA COM
entry points reject malformed or oversized client input with an error instead of
panicking across the COM boundary. Archive checksum, upstream commit and the exact
list of local changes are in its `PROVENANCE.md`; licenses are retained unchanged.
