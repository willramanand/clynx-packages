# T103: actual offscreen GPU pixel comparisons

Executed 2026-11-11 on Windows x64 using wgpu-native v29.0.1.1, NVIDIA GeForce
RTX 5090, reported driver 621.14, selected backend Vulkan (enum 6). Both checked
and optimized unchecked executions pass **42 frames / 1,259,904 RGBA channel
comparisons**, with no values outside their stated bounds. This is focused
single-adapter evidence. It does not qualify Direct3D, other GPUs or other OSes.

`tools/check-renderer-pixels.ps1` is an explicit opt-in GPU check, separate from
ordinary `tools/check.ps1 -Headless`, which still requests no GPU device and
opens no window. The new tool creates no native window, surface or presentation
and does not inject input, activate layouts or access the clipboard.

Production renderer uploads, client-to-clip instance conversion, WGSL, pipeline,
texture bindings, blend state, pass encoding and submission are shared with the
diagnostic. Only the destination is an offscreen RGBA8 sRGB texture. Native
texture-to-buffer copy and map/read/unmap use generated private ABI. The 96×80
target exercises 384-byte pixel rows copied through 512-byte aligned GPU rows;
the returned tightly packed output contains no padding. Mapping callback userdata
stays in stable heap mailboxes until device/instance retirement. A callback only
updates its atomic result; UI and lease state are not touched. The diagnostic is
private and bounded to 512×512 and 64 captures. Address/thread/closed/quota checks
remain active in unchecked builds; this is not a general capture API.

The frames exercise clear/color channel order and sRGB encoding; two translucent
overlapping quads over opaque and transparent clears; uniform/asymmetric/clamped
corners and clipping; six angles in each sRGB/Oklab gradient space; equal-stop hard
edges; legacy uniform inward strokes; solid/dashed equal/unequal/zero-sided borders;
zero/1/4/9-radius outer/inset shadows with offset/spread and distinct corners;
scaled tinted sRGB RGBA image texels after source-owner release; actual DirectWrite
grayscale glyphs (231 fractional-coverage pixels); Lyon rectangle/hole geometry
with translucent shared-edge coverage; white-atlas reset after text; and a forged
all-zero-edge rounded border packet that must stay empty. Pixel centers compare
against CPU color math, public coverage references, raw source image/mask bytes,
and an independent rectangle/hole membership expectation. These are CPU-reference
comparisons, not upstream screenshot goldens or a separate GPU shader implementation.

The first strict ideal-float comparison failed at faint masked pixels. A separate
96-value white alpha ramp on transparent clear isolated source-factor rounding:
all 96 values fit UNORM8 alpha quantization within one output byte. For example,
source alpha 0.0015625 produces RGB/alpha 0/0; 0.0030208 produces RGB/alpha 13/1.
This is observed behavior of this backend, not a universal hardware rule. The
[Vulkan blending specification](https://docs.vulkan.org/spec/latest/chapters/framebuffer.html#framebuffer-blending)
permits basic blend computation precision bounded by destination representation.
The test therefore derives masked border/shadow/glyph RGB bounds by allowing half
a UNORM8 source-alpha step **before** sRGB encoding, plus two encoded rounding
steps. Alpha coverage is independently checked within one byte on transparent
clear. Other comparisons retain at most two encoded steps; clear/ramp use one,
and empty zero-edge output is exact. Largest deviation from the ideal unquantized
reference is 6/255 in dark RGB; the test does not use a blanket six-byte tolerance.
No production shader change was needed for this discrepancy.

Moved/closed/wrong-thread sessions and invalid output length, scene and quota are
rejected before publication; all caller sentinel bytes remain unchanged. Native
failure/device-loss behavior is guarded but not fault-injected here. Callback
source behavior was inspected in pinned
[wgpu-native lib.rs](https://github.com/gfx-rs/wgpu-native/blob/v29.0.1.1/src/lib.rs):
buffer mapping uses a completion closure driven by device polling and returns
NULL_FUTURE; the aborting InstanceWaitAny export remains unbound.

`tools/check.ps1 -Headless` passes checked/unchecked ownership/UI/native CPU checks,
11 tooling tests, 45 intended compile-time rejections (including diagnostic
privacy), 951 wgpu ABI facts and 288 descriptor-default fields, existing DirectWrite
and WIC facts, and final checked builds. The generated subset is now 55 functions,
129 transitive types and 43 initializers. The generator's new pointer-return
regression prevents misparsing Clang's `void *(args)` spelling.

Planning estimates remain **48% overall / 53% Windows**, fixed denominator, Kit
excluded. This strengthens existing capability evidence without awarding another
full checklist point. Live surfaces/DPI, broad visual/performance/IME/accessibility,
path edge antialiasing, SVG/provider breadth and macOS/Linux remain open.
