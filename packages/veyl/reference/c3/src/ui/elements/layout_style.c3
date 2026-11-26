// Copied layout translation only; no text/image/scroll-handle capture.
module ui::elements;
import ui::layout;
alias ly=module ui::layout;
fn ly::Dimension layout_length(Length value) @private
{
    switch (value.kind)
    {
        case Sizing.PIXELS: return ly::pixels(value.value);
        case Sizing.PERCENT: return ly::percent(value.value);
        case Sizing.REM: return ly::rem(value.value);
        default: return ly::auto_size();
    }
}
fn ly::Dimension layout_inset(Inset value) @private => value.present ? layout_length(value.length) : ly::auto_size();
fn ly::Margin layout_margin(Margin value) @private
{
    switch (value.kind)
    {
        case MarginKind.AUTO: return ly::margin_auto();
        case MarginKind.PERCENT: return ly::margin_percent(value.value);
        case MarginKind.REM: return ly::margin_rem(value.value);
        default: return ly::margin_pixels(value.value);
    }
}
fn ly::Align layout_align(Align value) @private
{
    switch (value)
    {
        case Align.START: return ly::Align.START;
        case Align.END: return ly::Align.END;
        case Align.FLEX_START: return ly::Align.FLEX_START;
        case Align.FLEX_END: return ly::Align.FLEX_END;
        case Align.CENTER: return ly::Align.CENTER;
        default: return ly::Align.STRETCH;
    }
}
fn ly::ContentAlign layout_lines(LineAlign value) @private
{
    switch (value)
    {
        case LineAlign.FLEX_START: return ly::ContentAlign.FLEX_START;
        case LineAlign.FLEX_END: return ly::ContentAlign.FLEX_END;
        case LineAlign.CENTER: return ly::ContentAlign.CENTER;
        case LineAlign.STRETCH: return ly::ContentAlign.STRETCH;
        case LineAlign.SPACE_BETWEEN: return ly::ContentAlign.SPACE_BETWEEN;
        case LineAlign.SPACE_AROUND: return ly::ContentAlign.SPACE_AROUND;
        case LineAlign.SPACE_EVENLY: return ly::ContentAlign.SPACE_EVENLY;
        case LineAlign.START: return ly::ContentAlign.START;
        default: return ly::ContentAlign.END;
    }
}
fn ly::Style? Element.layout_style(self, ly::Size intrinsic={})
{
    if (!valid_element(self)) return INVALID_ELEMENT~;
    intrinsic.validate()!;
    ly::Direction direction=self.is_row ? ly::Direction.ROW : ly::Direction.COLUMN;
    if (self.reverses) direction=self.is_row ? ly::Direction.ROW_REVERSE : ly::Direction.COLUMN_REVERSE;
    ly::ContentAlign justify=ly::ContentAlign.FLEX_START;
    switch (self.justification)
    {
        case Justify.END: justify=ly::ContentAlign.FLEX_END;
        case Justify.CENTER: justify=ly::ContentAlign.CENTER;
        case Justify.SPACE_BETWEEN: justify=ly::ContentAlign.SPACE_BETWEEN;
        default:
    }
    // Legacy border()/borders() stay paint-only. layout_borders() reserves native
    // border geometry and paints the same resolved strokes. Clip keeps auto minima.
    ly::Style result={.direction=direction,.wrap=self.wraps ? (self.wrap_reverses ? ly::WrapMode.WRAP_REVERSE : ly::WrapMode.WRAP) : ly::WrapMode.NO_WRAP,
        .position=self.placement == Placement.ABSOLUTE ? ly::Position.ABSOLUTE : ly::Position.RELATIVE,
        .width=layout_length(self.width_size),.height=layout_length(self.height_size),
        .inset={layout_inset(self.insets.left),layout_inset(self.insets.top),layout_inset(self.insets.right),layout_inset(self.insets.bottom)},
        .margin={layout_margin(self.margin_edges.left),layout_margin(self.margin_edges.top),layout_margin(self.margin_edges.right),layout_margin(self.margin_edges.bottom)},
        .grow=self.grow_weight,.shrink=self.shrink_weight,.padding=self.padding,
        .gap=self.is_row ? (ly::Size){self.gap,self.line_gap} : (ly::Size){self.line_gap,self.gap},
        .align_items=layout_align(self.alignment),.align_self=self.has_self_alignment ? layout_align(self.self_alignment) : ly::Align.DEFAULT,
        .align_content=layout_lines(self.line_alignment),.justify_content=justify,.intrinsic=intrinsic,
        .overflow_x=self.scrolls_x ? ly::Overflow.SCROLL : (self.clips ? ly::Overflow.CLIP : ly::Overflow.VISIBLE),
        .overflow_y=self.scrolls ? ly::Overflow.SCROLL : (self.clips ? ly::Overflow.CLIP : ly::Overflow.VISIBLE)};
    if (self.width_size.constrained) { result.min_size.width=ly::pixels(self.width_size.min); result.max_size.width=ly::pixels(self.width_size.max); }
    if (self.height_size.constrained) { result.min_size.height=ly::pixels(self.height_size.min); result.max_size.height=ly::pixels(self.height_size.max); }
    if(self.minimum_size.width.kind!=ly::DimensionKind.AUTO)result.min_size.width=self.minimum_size.width;
    if(self.minimum_size.height.kind!=ly::DimensionKind.AUTO)result.min_size.height=self.minimum_size.height;
    if(self.maximum_size.width.kind!=ly::DimensionKind.AUTO)result.max_size.width=self.maximum_size.width;
    if(self.maximum_size.height.kind!=ly::DimensionKind.AUTO)result.max_size.height=self.maximum_size.height;
    result.basis=self.basis_size;result.padding_edges=self.padding_lengths;result.has_padding_edges=self.has_padding_lengths;
    if(self.uses_layout_border)result.border=self.layout_border;result.scrollbar_width=self.scrollbar_thickness;
    result.aspect_ratio=self.preferred_aspect;result.has_aspect_ratio=self.has_preferred_aspect;
    result.gap_lengths=self.gap_lengths;result.has_gap_lengths=self.has_gap_lengths;
    result.grid=self.grid_options;result.grid_column=self.grid_column;result.grid_row=self.grid_row;
    result.justify_self=self.grid_justify_self;
    if(self.grid_align_self!=ly::Align.DEFAULT)result.align_self=self.grid_align_self;
    if(self.is_grid)
    {result.display=ly::Display.GRID;result.gap={self.gap,self.line_gap};result.align_items=self.grid_align_items;result.justify_items=self.grid_justify_items;}
    if(self.is_block)result.display=ly::Display.BLOCK;
    if(self.no_display){result.display=ly::Display.HIDDEN;result.grid={};result.columns=0;result.rows=0;}
    result.validate()!;
    return result;
}
