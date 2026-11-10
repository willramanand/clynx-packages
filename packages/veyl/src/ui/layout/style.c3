// Initial production Taffy style subset; full GPUI style mapping follows.
module ui::layout;
enum Display : uint { FLEX, GRID, HIDDEN, BLOCK }
enum Direction : uint { ROW, COLUMN, ROW_REVERSE, COLUMN_REVERSE }
enum DimensionKind : uint { AUTO, PIXELS }
struct Dimension { DimensionKind kind; float value; }
fn Dimension pixels(float value) => {.kind=DimensionKind.PIXELS,.value=value};
fn Dimension auto_size() => {};
struct Style
{
    Display display;
    Direction direction;
    uint columns;
    Dimension width;
    Dimension height;
    float grow;
    float shrink;
    Size gap;
    float padding;
    Size intrinsic;
}
fn Style flex_style() => {.shrink=1};
fn void? Dimension.validate(self)
{
    if ((uint)self.kind > (uint)DimensionKind.PIXELS || !nonnegative(self.value) ||
        (self.kind == DimensionKind.AUTO && self.value != 0)) return INVALID_STYLE~;
}
fn void? Style.validate(self)
{
    if ((uint)self.display > (uint)Display.BLOCK || (uint)self.direction > (uint)Direction.COLUMN_REVERSE ||
        self.columns > 64 || (self.display == Display.GRID ? self.columns == 0 : self.columns != 0) ||
        !nonnegative(self.grow) || !nonnegative(self.shrink) || !nonnegative(self.padding) ||
        !nonnegative(self.gap.width) || !nonnegative(self.gap.height) ||
        !nonnegative(self.intrinsic.width) || !nonnegative(self.intrinsic.height)) return INVALID_STYLE~;
    self.width.validate()!; self.height.validate()!;
}
