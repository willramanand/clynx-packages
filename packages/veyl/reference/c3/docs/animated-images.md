# Owned animated images

`image::decode(registry, bytes)` accepts GIF and WebP in addition to the existing
PNG, JPEG and QOI paths. GIF/WebP decode synchronously through a private versioned
codec ABI, then copy complete composited straight-alpha RGBA frames into checked
C3 ownership. Decoder handles do not escape. GIF partial rectangles, transparency,
interlacing, restore-previous and clear-background disposal are supported; WebP
partial-frame composition uses the pinned image-webp decoder.

`image::from_frames(registry, frames)` copies caller-provided `image::Frame` values
and pixels. A frame supplies its own `Size`, rational `Delay { numerator_ms,
denominator }`, and borrowed RGBA input slice. The denominator must be nonzero;
zero-duration frames are valid. Invalid metadata, byte budgets or ownership
admission publish no partial resource. Ordinary handle assignment aliases a lease;
use `clone`, `take`, `release`, `downgrade` and checked weak `upgrade` explicitly.
Registries remain address-stable, on their owning thread, and outlive accesses.

```c3
image::Registry images; images.init()!!;
image::Owner animation=image::decode(&images,encoded_gif)!!;
uint count=animation.frame_count()!!;
image::Size size=animation.size(count-1)!!;
image::Delay delay=animation.delay(count-1)!!;
char[] pixels=mem::new_array(char,(sz)size.width*size.height*4);
(void)animation.copy_rgba(pixels,count-1)!!;
mem::free(pixels);
animation.release()!!;
images.close()!!;
```

Static resources report one frame and a default 100 ms delay. Existing calls keep
frame zero by default. `Owner.size`, `Owner.delay`, `Owner.copy_rgba`,
`Atlas.prepare`, `Element.picture`, `Scene.sprite` and `CustomContext.sprite`
accept a frame index. The atlas caches each resource/frame independently and owns
the copied pixels until reset/close. A prepared run therefore survives source-owner
retirement, subject to the atlas identity/epoch checks. Failed frame selection
does not add a cache entry.

`image::Player` is copied playback state, not an owner or timer. Call
`sample(owner, now_ms, reduced, paused)` with a monotonic millisecond timestamp.
The returned `PlaybackStep` supplies `frame`, `wait_ms`, `changed` and `active`.
Request another presentation only while active; do not treat `uint::max` as a
periodic timer interval. The application retains the image, owns/cancels scheduler
captures, and passes its inactive/hidden state as `paused`.

Playback follows the pinned GPUI image behavior: advance at most one frame per
sample, preserve the elapsed-time residual, wrap at the end, and clamp a retained
index when replacing an image with fewer frames. Rational durations are converted
to nanoseconds and only the next scheduling wait is rounded upward to milliseconds.
Zero/sub-nanosecond durations use a one-millisecond scheduling floor. Paused,
reduced-motion and static playback freeze the current frame and clear the baseline;
resume waits a complete current-frame duration. A backwards active clock or stale
owner rejects without changing player state. The workbench connects this value to
its existing presentation-gated scheduler and cancels pending captures on teardown.

Limits are 4,096 pixels per frame dimension, 256 frames, 64 MiB of retained frame
pixels per resource and 80 MiB of encoded input. Separate atlas/cache/page budgets
still apply; accepting an image does not guarantee every frame fits simultaneously
in one atlas. Limits do not bound whole-process memory or temporary allocations.
Embedded ICC profiles and animated PNG are explicitly unsupported. Playback loops
continuously; encoded finite-repeat metadata is not exposed. There is no async
decode, URI loader or implicit per-element animation controller in this slice.

Source basis: GPUI `assets.rs` and `elements/img.rs` at
`f0d896f2c18a543335eb155f729d36b624695591`; attribution remains in the C3 source and
`third_party/gpui`. Explicit C3 leases, bounded resources, presentation scheduling
and the zero-duration floor are adaptations, not Rust ownership guarantees.

Focused regressions live in `tests/unit/animated_images.c3`; independent authored
GIF/WebP channels and codec ABI/admission checks live in `native/image/tests`.
`tests/renderer/animated_image_pixels.c3` checks the production GPU path. These
entries do not establish visible desktop, performance, broad format, IME or
accessibility qualification.
