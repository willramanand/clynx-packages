# T36: selected Windows PNG/JPEG decoding

Executed on Windows x64, 2026-11-09.

Portable checked/unchecked suites pass shared preflight and explicit absent-native-
backend checks. `tools/check.ps1` passes offline generators/fixture identity, five
tool tests, native input, safe/unchecked suites, compile-fail ownership checks and
three presented GPU frames with zero reported GPU errors. Final binaries are checked.

Exact RGBA comparisons pass for 35 original fixtures: the legal PNG color/depth
combinations, noninterlaced/Adam7, small dimensions with empty passes, all five
row filters, palette transparency, split/empty IDAT, and two solid-white JPEGs
(one with original EXIF sRGB metadata). Sixteen-bit fixtures use exactly
representable eight-bit levels; this is not high-depth quantization qualification.

Generated WIC method slots/GUIDs match 66 independent SDK facts. Eleven injected
failure stages balance COM objects and owned initialization. Existing STA/MTA
apartments remain initialized for their caller. Truncated/oversized JPEG and
image-registry exhaustion reject without image admission or retained COM objects.
The OS codec emits a diagnostic for one deliberately malformed JPEG; its rejection
and cleanup checks pass.

Shared PNG checks reject CRC corruption, invalid/oversized dimensions, unsupported
explicit gamma, invalid sRGB intent, nonconsecutive IDAT, unknown critical features
and every truncation of the selected sample before native decoding.

The demo embeds an original PNG under `examples/counter/assets` and decodes it
through WIC into the RGBA atlas. Live image/alpha and Add-update retention review
ran. Alt+F4 closed the reviewed instance; window-list absence was confirmed.

`image::decode` accepts complete byte slices, at most 4 MiB. QOI remains shared;
PNG/JPEG use a private selected backend and produce at most 512x512 straight RGBA8.
The memory stream borrows input only within the synchronous native scope. All
objects retire before copied image admission; no raw platform ABI escapes.

PNG features needing unsupported profile/animation handling reject explicitly.
Supported explicit gamma/chromaticities are sRGB values; unprofiled input follows
the sRGB interpretation policy. WIC profiles are accepted only for Exif sRGB;
other profiles or multiple frames reject. ICC conversion, EXIF orientation,
animation, SVG, paging, file/asset providers and longer-lived caches remain open.
No other-OS codec support, full PNG/JPEG conformance, fuzzing, broad qualification,
memory safety or OS sandbox is claimed.

References: [WIC decoding](https://learn.microsoft.com/en-us/windows/win32/wic/-wic-creating-decoder),
[memory stream lifetime](https://learn.microsoft.com/en-us/windows/win32/api/wincodec/nf-wincodec-iwicstream-initializefrommemory),
[format conversion](https://learn.microsoft.com/en-us/windows/win32/api/wincodec/nf-wincodec-iwicformatconverter-initialize),
[PNG Third Edition](https://www.w3.org/TR/2025/REC-png-3-20250624/).
