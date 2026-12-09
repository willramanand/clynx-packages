# Box shadows

`ui::box_shadow(x, y, color, blur = 0, spread = 0, inset = false)` creates a copied
BoxShadow value. Colors use bounded linear RGB and straight alpha. Offsets and
signed spread are finite and bounded to ±1,000,000; blur is 0–256 client pixels.
Following the pinned GPUI shader, blur is the Gaussian sigma directly. A future
CSS style compiler must map CSS blur semantics explicitly instead of assuming
these numbers are interchangeable.

`Scene.shadow(element_bounds, shadow, corner_radius = 0)` paints one shadow.
Outer shadows offset and dilate the source rectangle, retaining the original
corner radius (clamped to the new size), then reserve a three-sigma tail. Inset
shadows offset and contract a hole by the spread, reduce its radius by spread,
and paint the complement clipped to the original rounded element. A collapsed
outer rectangle paints nothing; a collapsed inset hole fills the original shape.
Zero blur uses the existing antialiased rounded distance mask. Positive blur uses
the selected GPUI four-sample vertical Gaussian/horizontal error-function integral.
The integration uses dimensionless Gaussian coordinates to avoid density overflow
with small positive sigma.

Original/derived source rectangles must stay within ±1,000,000 client pixels,
with each extent at most 1,000,000. Radius/geometry/color validation precedes
culling. Transparent or clipped geometry uses no scene capacity; failure never
partially appends a primitive. `BoxShadow.coverage(bounds, radius, x, y)` is a CPU
filter reference excluding color alpha, rectangular clipping and the emitted tail
rectangle. It is not GPU readback.

Use `Element.shadows(slice)` for a list. The Element description borrows that
slice until Frame admission. `Frame.add` and root frame admission copy each value
into frame-owned storage; caller buffers can then be changed or released. The
shared arena holds 1024 shadow values per frame and rejects excess before node
publication. Normal assignment does not retain resources or extend a borrowed
slice's storage lifetime.

The element paints outer shadows before its background, then inset shadows after
the background and before images/borders/text/custom content. Each filtered group
uses source list order. Outer shadows follow ancestor clipping and can extend
beyond the element's own content clip, including a visible tail from an offscreen
source. They do not enlarge layout or hit bounds. Insets follow the element clip.
`CustomContext.shadow` uses the same primitive with node-local coordinates during
the existing checked paint scope. It follows that scope's current clip. Failed or
uncommitted frames retain the previous committed scene.

The current 128-byte/eight-attribute packet is shared: image modes 3 and 4 identify
outer/inset shadows, shape holds the blur source, radius/stroke hold source radius
and sigma, and inset-only spare fields hold element bounds/radius. T101 adds explicit source
corner radii and reuses inset atlas payload for original element corner radii. Renderer
validation rejects incompatible mode/atlas/gradient payloads and forged draw bounds.
Shadow modes share the common packet and add no native dependencies.

[T100 evidence](validation-history.md#validation-t100) covers CPU math, copied lifetime/rollback and
actual headless shader/pipeline validation. T101 adds [per-corner radii, solid asymmetric borders and image masks](corners.md).
Arbitrary masks, full Style facade, readback/live visual review, DPI integration and performance remain
open; the full renderer and its qualification remain incomplete.
