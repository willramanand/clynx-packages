# T35: bounded QOI byte decoding

Executed on Windows x64, 2026-11-09.

`tools/check-portable.ps1` and `-Unchecked` pass the shared checks including
independent QOI 1.0 packet fixtures. `tools/check.ps1` passes generators, five
tool checks, native ordered input, safe/unchecked suites, compile-fail checks and
three presented GPU frames with zero reported GPU errors. The demo now decodes
its original sample image from QOI bytes before the normal image/GPU path.
Final application/check binaries are rebuilt with safety enabled.

The adapter reuses the pinned C3 standard-library codec after checking the exact
header, bounded dimensions, channels, sRGB colorspace, opcode lengths, remaining
pixel count and end marker. It requests RGBA output and admits a typed image only
after successful decode. Tests specify expected bytes directly for RGB, RGBA,
index, difference, luma, repeat, wraparound and alpha behavior; an encoder
round-trip is not used as the correctness oracle. Every truncation of the main
fixture rejects. Huge/zero/invalid header fields, run overflow, payload into the
end marker and repeated identical index chunks also reject before admission.

An initial repeat followed later by index 53 exposed a bug in the pinned codec:
the initial opaque black was absent from the palette, so indexed black became
transparent. The wrapper replaces the first repeated pixel with equivalent RGB
black plus any residual repeat before invoking the codec. Independent fixtures
exercise repeat lengths 1, 2 and 62. The compiler installation is unchanged.
Source identity and the upstream MIT notice are recorded in
[third-party-notices.md](third-party-notices.md).

The input is an already-loaded complete QOI byte slice. Dimensions remain bounded
by the 512x512 image contract. Linear-color QOI files reject explicitly rather
than being mislabeled sRGB. PNG/JPEG/SVG, filesystem/asset providers, richer color
management, fuzzing and broad qualification remain open. This does not establish
memory safety or an OS sandbox for codecs or application data.
