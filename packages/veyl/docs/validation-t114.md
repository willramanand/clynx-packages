# T114: responsive shaped static labels

Executed 2026-11-11 on Windows x64. Opt-in `Element.text_wrap` now connects the
T112 planner/T113 original-shape raster to measured Taffy layout. The selected
known-width/definite-available-width decision follows pinned GPUI TextLayout;
copied descriptor storage and transactional Frame integration are original.

Portable checked and optimized unchecked tests verify explicit enable/disable,
static-only admission, bitmap reset and captured Frame/erased descriptions after
caller mutation. Unsupported bitmap/editable/rich/row-alignment combinations
reject before publication.

Actual DirectWrite/Taffy checks execute both modes. ABAB using the original
ligature font measures **19×40** in a 19px viewport and **40×20** after a 40px
resize; its natural advance remains 36px. Percentage width and 2px padding yield
a **20×44** box with **16×40** logical wrapped text. Known zero width preserves two
complete clusters. Natural self alignment measures 36×20. Mixed feature spans
produce three rows. Flex shrink resolves 30px text width before the 40px row height.
Own text plus child flow measures a 23×44 panel with a 19px content width. A 25px
scroll viewport gets the expected 15px extent for a 40px label and inherited clip.

Measurements publish no raster entries; final bounds create one wrapped cache
entry. A separate measurement-only tree computes the same responsive height with
no raster pixels/cache publication. Final geometry reaches following-sibling
flow, ordinary Scene paint, hit bounds and scroll clipping. Resize keeps keyed
identity. A request needing more than 64 rows fails honestly and preserves the
previous committed identity, paint and input geometry. Native references balance
across resize, measurements, raster and failure.

The focused actual offscreen GPU suite passes both modes: **4 frames / 122,880
channel comparisons**, zero envelope violations, maximum ideal error **1/255** per
run. Two earlier direct-atlas cases remain; two new cases render a committed Frame
before/after resize and compare against independently prepared unwrapped original
glyph masks. NVIDIA GeForce RTX 5090, driver 621.14, Vulkan enum 6. The existing
half-UNORM8 source-alpha envelope with 2 RGB/1 alpha output-code allowances is
unchanged. No window, surface, presentation, input injection or real clipboard
operation ran.

Full headless checks pass **19 tooling tests**, 50 intended compile-time rejections,
checked/unchecked runtime suites, 79 DirectWrite/951 wgpu facts, 288 wgpu default
fields and final checked builds. Focused typography and portable checks pass both
modes. There is no new dependency, SDK declaration, renderer packet or shader.

Hard-line paragraphs, rich wrapping/row alignment, truncation and wrapped editing
remain; native text geometry work is repeated across probes, so performance is
unqualified. Broad language/bidi, DPI, IME, accessibility, other platforms and
release qualification remain unexecuted. **TEXT-05 stays unearned: 51% overall /
57% Windows (51/90)**, Kit excluded. Audited exported API coverage remains unset.
