# T149 immutable glyph snapshots and checked sprites

V182 adds explicitly leased immutable raster snapshots, atomic Atlas upload and
separate checked Scene painting. Atlas pixels and metadata retain no source owner;
sprites survive line/font/snapshot-registry closure until reset. Copied sprite
handles validate atlas identity/epoch/index even for empty or clipped output.

Focused native and portable O1 runs passed checked and optimized. Independent
offscreen runs also passed both modes: 108 frames and 3,317,760 channel
comparisons per mode, zero mismatches, maximum ideal error 1/255, RTX5090/D3D12.
The oracle declares its own native SDK structures/slots, performs its own grayscale
analyses/color translation/linear decoding, and never samples production atlas
pixels for expectations. Nine samples × four phases × three scales include
outline/COLR palettes/foreground, mono, ligatures, .notdef/space, fallback and
negative bearings, opacity/clips and relocated/recolored output after sources
close. Root repeated both GPU modes on the frozen 572-input integration wave with
the same exact results; complete checked/optimized Windows/portable suites passed.

Ownership tests cover copy/clone/take/weak/dispose, registry/thread/move/closure,
source/options copying, late native capture and owner admission cleanup, immutable
identity, chunk copies and unchanged caller inputs. Atlas/Scene tests cover cache
hits, late-layer shelf and quad admission failure, pixel/cache/cursor rollback,
reset preflight, foreign/stale/moved handles, phase/scale checks, canonical empty
output and clipped ordered linear-color/late foreground paint. Default stack
settings remain. All 64 tooling tests and the full 61 compiler rejections passed.
B414 records the missing explicit dispose marker caught in review; snapshot
entity-read copy now rejects through the registered resource guard.

Placement is explicit Scene/device coordinates. Positive quantization follows
the pinned four-by-one policy; negative X uses a documented C3 floor split instead
of claiming the source's truncation/cast behavior. Upload and painting are separate
transactions. This is no force-width, Window DPI, source BGRA/gamma or broad GPU/
font/platform qualification claim. Fixed progress stays 52% / 58%; Kit excluded.
