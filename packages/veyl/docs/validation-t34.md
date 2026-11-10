# T34: decoded RGBA image resources and rendering

Executed on Windows x64, 2026-11-09.

Portable checked/unchecked focused checks pass. `tools/check.ps1` passes offline
generators, five tooling/architecture tests, native ordered input, focused safe
and unchecked suites, compile-fail ownership checks and three presented GPU
frames with zero reported GPU errors. Final application/check binaries use
checked mode. The existing generated wgpu ABI subset is sufficient; no raw ABI
is exposed to application/UI code.

Checks exercise copied caller bytes, explicit independent clone/take/release,
alias retirement, weak upgrades/reuse, wrong-thread and moved/foreign registry
guards, close with owners, bounded dimensions/byte counts, full resource registry,
frame pixel copies after source release, immutable identity deduplication,
expired/forged/moved runs, full cache/shelf rollback, clipped/tiny finite UVs,
missing/invalid GPU source admission, contain/cover/stretch and intrinsic sizing,
stale source rejection and aborted image-frame publication.

Live demo review: a generated circular checker image displays opaque, transparent
and partially transparent regions beside the counter badge. Add changes the
counter while retaining the image. Scrolling partially clips the image at the
panel edge while preserving the source portion. Alt+F4 closes the reviewed
instance; absence from the window list is confirmed. This is basic visual
evidence, not pixel-readback/color-profile/alpha-conformance qualification.

`image::Registry` owns immutable copied straight-alpha sRGB RGBA8 values through
checked typed leases. Main-thread ownership and explicit cleanup apply. Registry
storage must outlive owners and weak handles; assignment does not retain and no
compiler-enforced move or memory-safety claim is made. `Frame.add` copies image
pixels into its staging atlas, so later source release does not invalidate the
admitted frame. Successful commit publishes quads and copied pixels together.
Borrowed image output lasts until the next successful commit or tree close.

The color atlas is bounded to 512x512 RGBA8 with 64 cached image identities per
frame. The private GPU texture uses RGBA8 sRGB so RGB is decoded once; alpha stays
linear. Sampling is nearest texel. Image elements support centered contain,
stretch and centered cover within the rectangular content box. Pointer hits and
child masks remain rectangular. The demo image is original generated data.

File decoding, embedded asset providers, cross-frame GPU caching, animated
formats, SVG, bilinear filtering/mipmaps and rounded image masks remain open.
Broad performance/platform/IME/accessibility qualification remains deferred.
