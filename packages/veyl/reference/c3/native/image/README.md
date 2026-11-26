# Private GIF and WebP kernel

The public engine API lives in `src/assets`. This kernel accepts a bounded
encoded byte buffer and copies composited straight-alpha RGBA frames through
a versioned private ABI. Decoder handles never enter the public C3 API.

GIF palette/LZW/interlace decoding uses gif 0.14.2. The original compositor
applies keep, background-clear and restore-previous disposal. WebP composition
uses image-webp 0.2.4. Embedded ICC profiles are explicitly unsupported; no color
conversion is silently advertised. Existing PNG/JPEG/QOI paths remain separate.

Limits are 4,096 pixels per dimension, 256 frames, 64 MiB of retained decoded
frame pixels, and 80 MiB of encoded input. These are admission limits, not a bound
on total process memory or codec/allocator transient storage. Failures drop all
staged frames before publication. All decoding is synchronous in this adapter.

Ordinary builds use exact locked local archives without network access. First
setup is `tools/bootstrap-image.ps1`. Package checksums and preserved license
notices are listed in `pin.json` and `third_party/image`.

Native unit tests author original GIF/WebP fixtures with independent expected
channels. Set `C3_IMAGE_FIXTURE_OUTPUT` to an absolute directory only when
explicitly regenerating the two small fixture files.
