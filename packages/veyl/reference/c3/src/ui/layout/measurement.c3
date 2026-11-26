// C3 values for GPUI's measured-layout contract. No native ABI or stored callbacks.
// Reference: pinned GPUI crates/gpui/src/taffy.rs, docs/api-audit.json.
module ui::layout;
import std::math;

enum SpaceKind : uint { DEFINITE, MIN_CONTENT, MAX_CONTENT }
struct AvailableSpace { SpaceKind kind; float pixels; }
struct SpaceSize { AvailableSpace width; AvailableSpace height; }
struct KnownDimension { bool known; float pixels; }
struct KnownSize { KnownDimension width; KnownDimension height; }
struct Measurement { uint node; KnownSize known; SpaceSize available; }
struct Size { float width; float height; }
excuse { INVALID_CONSTRAINT, INVALID_MEASUREMENT }

fn AvailableSpace definite(float pixels) => {.kind=SpaceKind.DEFINITE,.pixels=pixels};
fn AvailableSpace min_content() => {.kind=SpaceKind.MIN_CONTENT};
fn AvailableSpace max_content() => {.kind=SpaceKind.MAX_CONTENT};
fn SpaceSize min_size() => {min_content(),min_content()};
fn KnownDimension known(float pixels) => {.known=true,.pixels=pixels};
fn bool nonnegative(float value) @private => math::is_finite(value) && value >= 0;
fn void? AvailableSpace.validate(self)
{
    if ((uint)self.kind > (uint)SpaceKind.MAX_CONTENT || !math::is_finite(self.pixels) ||
        (self.kind != SpaceKind.DEFINITE && self.pixels != 0)) return INVALID_CONSTRAINT~;
}
fn void? KnownDimension.validate(self)
{
    if (!nonnegative(self.pixels) || (!self.known && self.pixels != 0)) return INVALID_CONSTRAINT~;
}
fn void? SpaceSize.validate(self) { self.width.validate()!; self.height.validate()!; }
fn void? Measurement.validate(self)
{
    self.known.width.validate()!; self.known.height.validate()!; self.available.validate()!;
}
fn void? Size.validate(self)
{
    if (!nonnegative(self.width) || !nonnegative(self.height)) return INVALID_MEASUREMENT~;
}
