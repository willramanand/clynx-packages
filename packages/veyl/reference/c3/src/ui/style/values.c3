// Copied refinement semantics adapt GPUI style.rs and window.rs at
// f0d896f2c18a543335eb155f729d36b624695591, Zed Industries, Apache-2.0.
// Explicit text-only inheritance is supplied by the caller, not a Tree cascade.
// Font selectors borrow checked source authority; no clone/retain occurs on copy.
// Keep their source owners and address-stable registry headers alive through use.
// No text/image/action/shadow slices, App/window ownership or native ABI is stored.
module ui::style;
import ui,ui::elements @public,text,platform::cursor @public;
alias el=module ui::elements;
excuse { INVALID_REFINEMENT }
enum Container : uint { NONE,COLUMN,ROW,GRID,BLOCK }
enum Wrap : uint { NONE,NORMAL,REVERSE }
enum FillKind : uint { NONE,SOLID,GRADIENT }
struct Fill { FillKind kind; ui::Color color; ui::LinearGradient gradient; }
struct OptionalColor { ui::Color color; bool enabled; }
struct Shrink { float weight; bool enabled; }
struct SelfAlign { el::Align value; bool enabled; }
struct ColorGlyphs { bool enabled; uint palette; }
struct PaddingEdges { ui::layout::MetricEdges edges; bool enabled; }
struct GapLengths { ui::layout::MetricSize lengths; bool enabled; }
struct LayoutBorder { ui::layout::MetricEdges edges; bool enabled; }
struct AspectRatio { float ratio; bool enabled; }
enum Field : uint { WIDTH, HEIGHT, MARGIN_LEFT, INSET_LEFT, MARGIN_TOP, INSET_TOP, MARGIN_RIGHT, INSET_RIGHT, MARGIN_BOTTOM, INSET_BOTTOM, CONTAINER, REVERSE, WRAP, PADDING, GAP, LINE_GAP, GROW, SHRINK, ALIGN, ALIGN_SELF, ALIGN_CONTENT, JUSTIFY, POSITION, CLIP, SCROLL_X, SCROLL_Y, FILL, HOVER, PRESSED, FOCUS, BORDER_LEFT, BORDER_TOP, BORDER_RIGHT, BORDER_BOTTOM, BORDER_COLOR, BORDER_STYLE, CORNER_TOP_LEFT, CORNER_TOP_RIGHT, CORNER_BOTTOM_RIGHT, CORNER_BOTTOM_LEFT, TEXT_COLOR, FONT, FONT_SIZE, LINE_HEIGHT, LETTER_SPACING, TEXT_WRAP, TEXT_ALIGN, TEXT_OVERFLOW, LINE_CLAMP, COLOR_GLYPHS, GRID_OPTIONS, GRID_COLUMN, GRID_ROW, GRID_ALIGN_ITEMS, GRID_JUSTIFY_ITEMS, GRID_ALIGN_SELF, GRID_JUSTIFY_SELF, OPACITY, CURSOR, TEXT_RENDERING, RESERVED60, RESERVED61, RESERVED62, RESERVED63, MIN_WIDTH, MIN_HEIGHT, MAX_WIDTH, MAX_HEIGHT, FLEX_BASIS, ASPECT_RATIO, PADDING_EDGES, LAYOUT_BORDER, SCROLLBAR_WIDTH, GAP_LENGTHS, IMAGE_GRAYSCALE, DISPLAY_NONE, VISIBILITY }
// Low-word authoring remains compatible; 60..63 stay reserved and rejected.
const FIELD_COUNT=77;
const LOW_FIELD_COUNT=60;
const EXTENDED_FIELDS=(1UL<<13)-1;
const ALL_FIELDS=(1UL<<LOW_FIELD_COUNT)-1;
const TEXT_FIELDS=(1UL<<40)|(1UL<<41)|(1UL<<42)|(1UL<<43)|(1UL<<44)|(1UL<<45)|(1UL<<46)|(1UL<<47)|(1UL<<48)|(1UL<<49)|(1UL<<59);
struct Style
{
    platform::cursor::Request mouse_cursor;
    float opacity;
    el::Length width;
    el::Length height;
    el::Margin margin_left;
    el::Inset inset_left;
    el::Margin margin_top;
    el::Inset inset_top;
    el::Margin margin_right;
    el::Inset inset_right;
    el::Margin margin_bottom;
    el::Inset inset_bottom;
    Container container;
    bool reverse;
    Wrap wrap;
    float padding;
    float gap;
    float line_gap;
    float grow;
    Shrink shrink;
    el::Align align;
    SelfAlign align_self;
    el::LineAlign align_content;
    el::Justify justify;
    el::Placement position;
    bool clip;
    bool scroll_x;
    bool scroll_y;
    Fill fill;
    OptionalColor hover;
    OptionalColor pressed;
    OptionalColor focus;
    float border_left;
    float border_top;
    float border_right;
    float border_bottom;
    ui::Color border_color;
    ui::BorderStyle border_style;
    float corner_top_left;
    float corner_top_right;
    float corner_bottom_right;
    float corner_bottom_left;
    ui::Color text_color;
    text::Font font;
    float font_size;
    float line_height;
    float letter_spacing;
    bool text_wrap;
    el::TextAlign text_align;
    ui::GlyphTextRenderingMode text_rendering;
    text::TextOverflow text_overflow;
    uint line_clamp;
    ColorGlyphs color_glyphs;
    ui::layout::GridOptions grid_options;
    ui::layout::GridRange grid_column,grid_row;
    ui::layout::Align grid_align_items,grid_justify_items,grid_align_self,grid_justify_self;
    ui::layout::Dimensions minimum_size,maximum_size;
    ui::layout::Dimension flex_basis;
    PaddingEdges padding_edges;
    GapLengths gap_lengths;
    LayoutBorder layout_border;
    AspectRatio aspect_ratio;
    ui::layout::Metric scrollbar_width;
    bool image_grayscale;
    bool display_none;
    el::Visibility visibility;
}
struct Refinement { Style values; ulong fields; ulong extended_fields; }
fn Style style() => {.opacity=1,.font_size=16,.text_color={0,0,0,1}};
fn Refinement refinement() => {};
fn bool Refinement.valid_fields(self) => !(self.fields&~ALL_FIELDS) && !(self.extended_fields&~EXTENDED_FIELDS);
fn bool valid_field(Field field) @private => (uint)field<LOW_FIELD_COUNT || ((uint)field>=64 && (uint)field<FIELD_COUNT);
fn bool? Refinement.has(self,Field field)
{
    if(!self.valid_fields() || !valid_field(field))return INVALID_REFINEMENT~;
    return (uint)field<64 ? (self.fields&(1UL<<(uint)field))!=0 : (self.extended_fields&(1UL<<((uint)field-64)))!=0;
}
fn Refinement? Refinement.unset(self,Field field)
{
    if(!self.valid_fields() || !valid_field(field))return INVALID_REFINEMENT~;
    if((uint)field<64){self.fields&=~(1UL<<(uint)field);}else{self.extended_fields&=~(1UL<<((uint)field-64));}
    return self;
}
