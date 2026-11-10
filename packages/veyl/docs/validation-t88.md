# T88: default element-frame Taffy migration

Executed headlessly on Windows x64, 2026-11-10. Default `Frame.layout` now uses
the checked Taffy engine for ordinary elements, text/image measurement, mixed
content, list viewports, materialized rows/decorations and natural-width samples.
The old flex/wrap solver and fake portable layout provider are removed.
This completes the stated frame migration, not the full GPUI port.

## Implementation and retained contracts

An address-stable Tree State owns an App-bound layout registry and explicit engine
lease. Initialization publishes the Tree only after engine admission succeeds;
error cleanup and close reverse resource admission. The engine is reused for
subtree solves and cleared between graphs. No raw ABI enters public element APIs.

Text/image resources are prepared in staging before native callbacks. Copied
frame text is borrowed during descriptor validation, including nonzero editable
selection and composition ranges. Own text/image and child flow share a private
grid/flex composite whose natural size is their maximum; absolute children retain
the outer containing block. These synthetic nodes do not consume element IDs,
change declaration paint/focus order, or capture caller resources.

Lists remain native leaf viewports in the parent solve. Their full logical extent,
double precision model and rebased row allocation remain explicit. Each visible
row/decorative subtree uses the same engine. Natural-width samples use max-content
and preserve the C3 zero-percent policy; nonzero percentages contribute intrinsic
width in that sample only. Model captures, keyed IDs, pending requests, image/text
caches, paint and input geometry still publish through existing frame commit.
Partial layout cannot advance to a committable frame.

Frame coordinates currently use default 1x snapping. Root viewport and virtual
row allocations are authoritative; ordinary child lengths and edges follow native
rounding. Standalone engine fractional-scale checks remain separate from live
window DPI behavior. Rich Style/grid values are not a full Element style facade.

## Prototype differences resolved

The migration deliberately corrects old prototype expectations:

- Flex/line/auto-margin geometry snaps absolute boundaries. Large-model fixtures
  still test fractional logical extents and downward-rounded scroll maxima with
  a snapped viewport.
- Absolute anchors use the native parent padding box. Relative flow space and
  descendant translation remain intact, including inside mixed-content nodes.
- Unsafe center/end alignment can produce negative overflow. Distributed line
  alignment uses the pinned safe physical-start fallback. Cross auto margins can
  absorb negative space.
- Clip preserves automatic text minimum size; scrolling on that axis permits
  shrinking it. Independent direct native rectangles verify these differences.
- Inferred list callbacks fill definite available width and preserve natural
  width separately. Content-height inferred lists default to shrink 1 unless a
  weight was explicitly chosen; `shrink(0)` retains its opt-out. Fixed-size C3
  element defaults remain unchanged.

These follow the pinned GPUI `taffy.rs`/`uniform_list.rs` references and Taffy
0.15.0 `compute/common/alignment.rs` and `compute/flexbox.rs`. The reference commit,
package checksum and retained licenses remain unchanged. Native coefficient sums
and resolved dimension/inset/margin arithmetic outside the admitted float domain
reject with `INVALID_ELEMENT`; ABI/ownership faults retain their own identity.

## Executed evidence

`tools/check-portable.ps1` and `-Unchecked` use real CPU Taffy with fake project
window/text services, without project GPU linkage. Both pass the existing focused
ownership/entity/async/input/text/image/layout/Kit suites and all uniform/variable
list measurement, discovery, readiness, anchoring, large-coordinate and rollback
checks. `tests/unit/frame_layout.c3` adds mixed own content/child flow, snapped
padding, absolute containing block, committed hit/image output, failed-frame
preservation, inferred shrink opt-out, partial-init unwind and engine close checks.

A new scroll-margin regression first failed because the C3 scroll envelope used
3.5 pixels while native layout used the authored snapped margin of 3. It now
shares that rounding and verifies an exact scroll limit of 13. The first Windows
run also caught descriptor revalidation against cleared caller text; restoring a
scoped slice from copied frame bytes fixes the existing native field/composition
regressions, including long-line atlas paging and caret geometry.

`tools/check.ps1 -Headless` passes generated/data/ABI checks, seven tooling checks,
fake native adapters, actual DirectWrite/WIC CPU checks, optimized checked and
unchecked suites, and 34 intended compile-time rejections. The final application
and check executables are rebuilt with checks enabled. Native style tests add
independent padding-box, clip/minimum, shrink, negative auto-margin and safe
distributed-overflow goldens alongside the previous 1x/1.25x/1.5x engine checks.

No native windows, input injection, clipboard interoperability or GPU presentation
ran. The existing Windows keyboard snapshot is read-only. Live DPI/text raster/GPU
alignment, real IME/accessibility, broad correctness/performance/platform/release
qualification and macOS/Linux execution remain unrun. Native trees are rebuilt
per solve; retained native dirtying/cache, custom elements/views, window services
and a complete public Style facade remain open.
