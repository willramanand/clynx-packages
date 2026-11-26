// Original C3 behavioral adaptation of GPUI's element phases and keyed ID paths.
// Reference: Zed f0d896f2c18a543335eb155f729d36b624695591, crates/gpui/src/element.rs.
// Built-in elements use the checked Taffy bridge; Rust trait/API parity is incomplete.
module ui::elements;
import ui::typography @public,platform::cursor @public,ui::drag @public;
import ui, gpu, gpui @public, std::math, input, input::bindings, text, text::editing, text::grapheme;
import image;
import ui::list @public;
import input::context;
import input::listeners;
import ui::input_handler;
import ui::accessibility @public;
import ui::layout,ui::views @public,ui::dynamic @public;

excuse { TREE_CLOSED, TREE_MOVED, FRAME_BUSY, STALE_FRAME, STALE_NODE,
         WRONG_PHASE, INVALID_ELEMENT, DUPLICATE_KEY, CAPACITY, STALE_ELEMENT,
         GENERATION_EXHAUSTED, STALE_LAYOUT, NOT_SCROLLABLE, NOT_FOCUSABLE, LAYOUT_UNSTABLE }
typedef Key = ulong;
enum Phase { BUILD, LAYOUT, PREPAINT, PAINTED }
enum Sizing { CONTENT, PIXELS, PERCENT, REM }
enum Align { STRETCH, START, CENTER, END, FLEX_START, FLEX_END }
enum LineAlign { FLEX_START, FLEX_END, CENTER, STRETCH, SPACE_BETWEEN, SPACE_AROUND, SPACE_EVENLY, START, END }
enum TextAlign { START, CENTER, END }
enum Justify { START, CENTER, END, SPACE_BETWEEN }
enum Placement { FLOW, RELATIVE, ABSOLUTE }
enum ImageFit { CONTAIN, STRETCH, COVER }
struct Inset { Length length; bool present; }
struct Insets { Inset left, top, right, bottom; }
struct Length { Sizing kind; float value, min, max; bool constrained; }
fn Length px(float value) => {.kind = Sizing.PIXELS, .value = value};
// A fraction: percent(0.5) is half the parent's content dimension.
fn Length percent(float value) => {.kind = Sizing.PERCENT, .value = value};
fn Length content() => {};
// Frame rem base is layout::DEFAULT_OPTIONS.rem_size (16 logical pixels).
fn Length rem(float value) => {.kind=Sizing.REM,.value=value};
fn Length Length.between(self, float min, float max)
{
    self.min = min; self.max = max; self.constrained = true; return self;
}
struct ElementId { ulong tree, generation; uint slot; }
fn bool ElementId.equals(self, ElementId other) =>
    self.tree == other.tree && self.generation == other.generation && self.slot == other.slot;

struct Element
{
    platform::cursor::Request mouse_cursor;
    TooltipBuilder tooltip_builder; void* tooltip_context; // context borrowed until that frame's layout
    uint tooltip_delay_ms; bool tooltip_hoverable;
    HitboxBehavior hitbox_mode;
    ui::accessibility::SemanticRef semantic_description;
    listeners::Set event_listeners; // borrowed until checked frame/description admission
    ui::input_handler::Handler text_input_handler; // borrowed until frame/description admission
    TabGroup tab_grouping;
    Key key;
    float paint_opacity; bool has_opacity;
    ui::layout::GridOptions grid_options;
    ui::layout::GridRange grid_column,grid_row;
    ui::layout::Align grid_align_items,grid_justify_items,grid_align_self,grid_justify_self;
    bool is_grid,is_block;
    bool no_display;
    Visibility paint_visibility;
    Length width_size, height_size;
    ui::layout::Dimensions minimum_size,maximum_size;
    ui::layout::Dimension basis_size;
    ui::layout::MetricEdges padding_lengths,layout_border;
    ui::layout::MetricSize gap_lengths;
    ui::layout::Metric scrollbar_thickness;
    float preferred_aspect;
    bool has_padding_lengths,has_gap_lengths,has_preferred_aspect,uses_layout_border;
    Margins margin_edges;
    ScrollHandle tracker;
    gpui::FocusHandle focus_tracker;
    bool has_focus_tracker;
    bool has_tracker;
    float padding, gap, line_gap, scale, grow_weight, shrink_weight, corner_radius, border_width;
    ui::Corners corner_radii;
    ui::BorderWidths border_sides;
    ui::BorderStyle border_pattern;
    bool has_corners,has_border_sides;
    Align alignment;
    Align self_alignment;
    LineAlign line_alignment;
    TextAlign text_alignment;
    Justify justification;
    Placement placement;
    Insets insets;
    ImageFit image_fit;
    image::Owner image_source;
    uint image_frame;
    ui::Color image_tint;
    bool image_grayscale;
    float font_size;
    text::Font font_face;
    text::LineOptions text_options;
    ui::GlyphTextRenderingMode text_rendering_mode;
    bool has_text_rendering_mode;
    text::TextOverflow overflow;
    uint max_text_lines,color_palette;
    text::FontRun[] run_styles; // borrowed until Frame/owned-description admission
    text::TextRun[] styled_runs;
    ui::typography::TextPaint* typography_paint; // borrowed optional authored paint, copied at admission
    bool rich,wrap_text,hard_text,colored_text; // hard_text is recomputed from copied source at admission
    editing::Selection selection;
    editing::Range marked_range;
    ActionListener[ACTION_LISTENERS] action_listeners;
    uint action_listener_count;
    bindings::Context context_tag;
    ui::Color background, hover, pressed, foreground, focus_color, border_color;
    ui::LinearGradient gradient_fill;
    bool has_gradient;
    ui::BoxShadow[] shadow_styles;
    ui::Action action;
    String text;
    bool is_container, is_row, reverses, wraps, wrap_reverses, has_background, has_hover, has_pressed, clips, scrolls, scrolls_x;
    bool accepts_focus, disabled, has_focus_color, has_focus_scope;
    bool shaped, editable, composing, has_image, has_self_alignment, has_shrink_weight;
}
fn Element box(Key key, float height) => { .key = key, .height_size = px(height) };
fn Element Element.column(self, float padding, float gap)
{
    self.is_container = true; self.is_grid=false;self.is_block=false;self.grid_options={}; self.is_row = false; self.reverses = false; self.padding = padding; self.gap = gap; return self;
}
fn Element Element.row(self, float padding, float gap)
{
    self.is_container = true; self.is_grid=false;self.is_block=false;self.grid_options={}; self.is_row = true; self.reverses = false; self.padding = padding; self.gap = gap; return self;
}
// Reverse placement, not declaration/paint/focus order. Call after row/column.
fn Element Element.reverse(self, bool value = true) { self.reverses = value; return self; }
fn Element Element.row_reverse(self, float padding, float gap) => self.row(padding, gap).reverse();
fn Element Element.column_reverse(self, float padding, float gap) => self.column(padding, gap).reverse();
fn Element Element.width(self, Length size) { self.width_size = size; return self; }
fn Element Element.height(self, Length size) { self.height_size = size; return self; }
fn Element Element.min_width(self,ui::layout::Dimension value) {self.minimum_size.width=value;return self;}
fn Element Element.min_height(self,ui::layout::Dimension value) {self.minimum_size.height=value;return self;}
fn Element Element.max_width(self,ui::layout::Dimension value) {self.maximum_size.width=value;return self;}
fn Element Element.max_height(self,ui::layout::Dimension value) {self.maximum_size.height=value;return self;}
fn Element Element.flex_basis(self,ui::layout::Dimension value) {self.basis_size=value;return self;}
fn Element Element.aspect_ratio(self,float value) {self.preferred_aspect=value;self.has_preferred_aspect=true;return self;}
fn Element Element.clear_aspect_ratio(self) {self.preferred_aspect=0;self.has_preferred_aspect=false;return self;}
fn Element Element.padding_edges(self,ui::layout::MetricEdges value) {self.padding_lengths=value;self.has_padding_lengths=true;return self;}
fn Element Element.gaps(self,ui::layout::MetricSize value) {self.gap_lengths=value;self.has_gap_lengths=true;return self;}
fn Element Element.scrollbar_width(self,ui::layout::Metric value) {self.scrollbar_thickness=value;return self;}
// GPUI-equivalent layout + paint border. Legacy border()/borders() stay paint-only.
fn Element Element.layout_borders(self,ui::layout::MetricEdges widths,ui::Color color) {self.layout_border=widths;self.uses_layout_border=true;self.border_color=color;return self;}
fn Element Element.grow(self, float weight = 1) { self.grow_weight = weight; return self; }
fn Element Element.shrink(self, float weight = 1) { self.shrink_weight = weight; self.has_shrink_weight=true; return self; }
// Split siblings before flex distribution; align applies within each line.
fn Element Element.wrap(self, float line_gap = 0) { self.wraps = true; self.wrap_reverses = false; self.line_gap = line_gap; return self; }
fn Element Element.wrap_reverse(self, float line_gap = 0) { self.wraps = true; self.wrap_reverses = true; self.line_gap = line_gap; return self; }
fn Element Element.no_wrap(self) { self.wraps = false; self.wrap_reverses = false; self.line_gap = 0; return self; }
fn Element Element.align(self, Align alignment) { self.alignment = alignment; return self; }
fn Element Element.align_content(self, LineAlign alignment) { self.line_alignment = alignment; return self; }
fn Element Element.align_self(self, Align alignment) { self.self_alignment = alignment; self.has_self_alignment = true; return self; }
// Static labels only. Editing retains its own caret-driven horizontal origin.
fn Element Element.text_align(self, TextAlign alignment) { self.text_alignment = alignment; return self; }
fn Element Element.justify(self, Justify justification) { self.justification = justification; return self; }
fn Element Element.relative(self) { self.placement = Placement.RELATIVE; return self; }
fn Element Element.absolute(self) { self.placement = Placement.ABSOLUTE; return self; }
fn Element Element.left(self, Length offset)
{
    self.insets.left = {offset, true}; if (self.placement == Placement.FLOW) self.placement = Placement.RELATIVE; return self;
}
fn Element Element.top(self, Length offset)
{
    self.insets.top = {offset, true}; if (self.placement == Placement.FLOW) self.placement = Placement.RELATIVE; return self;
}
fn Element Element.right(self, Length offset)
{
    self.insets.right = {offset, true}; if (self.placement == Placement.FLOW) self.placement = Placement.RELATIVE; return self;
}
fn Element Element.bottom(self, Length offset)
{
    self.insets.bottom = {offset, true}; if (self.placement == Placement.FLOW) self.placement = Placement.RELATIVE; return self;
}
fn Element Element.bg(self, ui::Color color) { self.background = color; self.has_background = true; self.has_gradient=false; return self; }
fn Element Element.gradient(self, ui::LinearGradient gradient) { self.gradient_fill=gradient; self.has_gradient=true; self.has_background=true; return self; }
// Borrowed until Frame admission; Frame captures every shadow value.
fn Element Element.shadows(self,ui::BoxShadow[] styles) { self.shadow_styles=styles; return self; }
fn Element Element.rounded(self, float radius) { self.corner_radius = radius; self.has_corners=false; self.corner_radii={}; return self; }
fn Element Element.corners(self,ui::Corners radii) { self.corner_radii=radii; self.has_corners=true; self.corner_radius=0; return self; }
fn Element Element.border(self, float width, ui::Color color) { self.uses_layout_border=false;self.layout_border={}; self.border_width = width; self.border_color = color; self.has_border_sides=false; self.border_sides={}; return self; }
fn Element Element.borders(self,ui::BorderWidths widths,ui::Color color) { self.uses_layout_border=false;self.layout_border={}; self.border_sides=widths; self.border_color=color; self.has_border_sides=true; self.border_width=0; return self; }
fn Element Element.border_style(self,ui::BorderStyle style) { self.border_pattern=style; return self; }
fn Element Element.picture(self, image::Owner source, ImageFit fit = ImageFit.CONTAIN, ui::Color tint = {1, 1, 1, 1},uint frame=0)
{
    self.image_source = source; self.image_frame=frame;self.has_image = true; self.image_fit = fit; self.image_tint = tint; return self;
}
fn Element Element.picture_grayscale(self,bool enabled=true) {self.image_grayscale=enabled;return self;}
fn Element Element.hover_bg(self, ui::Color color) { self.hover = color; self.has_hover = true; return self; }
fn Element Element.pressed_bg(self, ui::Color color) { self.pressed = color; self.has_pressed = true; return self; }
fn Element Element.on_click(self, ui::Action action) { self.action = action; self.accepts_focus = true; return self; }
fn Element Element.focusable(self, bool value = true) { self.accepts_focus = value; return self; }
fn Element Element.enabled(self, bool value = true) { self.disabled = !value; return self; }
fn Element Element.focus_ring(self, ui::Color color) { self.focus_color = color; self.has_focus_color = true; return self; }
fn Element Element.label(self, String text, float scale, ui::Color color)
{
    self.text = text; self.scale = scale; self.foreground = color; self.shaped = false; self.editable = false; self.composing = false; self.run_styles={}; self.styled_runs={}; self.rich=false; self.wrap_text=false; self.hard_text=false; self.overflow={}; self.max_text_lines=0; self.colored_text=false; self.color_palette=0; return self;
}
fn Element Element.shaped_label(self, String value, float pixels, ui::Color color)
{
    self.text = value; self.font_size = pixels; self.foreground = color; self.shaped = true; self.editable = false; self.composing = false; self.run_styles={}; self.styled_runs={}; self.rich=false; return self;
}
fn Element Element.line_height(self,float height) { self.text_options.height=height; return self; }
fn Element Element.text_rendering(self,ui::GlyphTextRenderingMode mode) { self.text_rendering_mode=mode;self.has_text_rendering_mode=true;return self; }
fn Element Element.letter_spacing(self,float tracking) { self.text_options.tracking=tracking; return self; }
fn Element Element.text_wrap(self,bool enabled=true) { self.wrap_text=enabled; return self; }
fn Element Element.text_overflow(self,text::TextOverflow options) { self.overflow=options; return self; }
fn Element Element.line_clamp(self,uint lines) { self.max_text_lines=lines; return self; }
fn Element Element.color_glyphs(self,bool enabled=true,uint palette=0) { self.colored_text=enabled; self.color_palette=enabled ? palette : 0; return self; }
fn Element Element.font(self,text::Font font) { self.font_face=font; self.run_styles={}; self.styled_runs={}; self.rich=false; return self; }
fn Element Element.font_runs(self,text::FontRun[] runs) { self.run_styles=runs; self.styled_runs={}; self.rich=false; return self; }
fn Element Element.styled_label(self,String value,float size,text::TextRun[] runs)
{ self=self.shaped_label(value,size,{}); self.styled_runs=runs; self.rich=true; return self; }
fn Element Element.text_field(self, ui::Action action, String value, float pixels, editing::Selection selection, ui::Color color)
{
    self = self.shaped_label(value, pixels, color).on_click(action).clip();
    self.selection = selection; self.editable = true; return self;
}
fn Element Element.inset(self, float padding) { self.padding = padding; return self; }
// Call after text_field with a validated composition preview's copied text and
// provisional selection. Frame admission still validates all byte boundaries.
fn Element Element.marked_text(self, editing::Range range)
{
    self.composing = true; self.marked_range = range; return self;
}
fn Element Element.clip(self) { self.clips = true; return self; }
fn Element Element.scroll_y(self) { self.scrolls = true; self.clips = true; return self; }
fn Element Element.scroll_x(self) { self.scrolls_x = true; self.clips = true; return self; }
fn Element Element.scroll_xy(self) => self.scroll_x().scroll_y();

struct Path { Key[DEPTH] keys; ulong[DEPTH] namespaces; uint depth; }
// Committed slot paths live in State.slot_paths; Slot stays small because
// prepaint copies every committed slot into the candidate set.
struct Slot
{
    ulong generation, activations;
    bool alive, scrollable, scrollable_x;
    float offset, scroll_max, text_scroll, scroll_min;
    float offset_x, scroll_max_x, scroll_min_x;
}
struct Hit { ElementId id; ui::Rect bounds; ui::Action action; }
struct FocusEntry { ElementId id; ui::Rect bounds; ui::Action action; bool editable; }
struct TextField { ElementId id; ui::Rect clip; float x, y; sz offset, length; float font_size; uint caret; text::Font font; text::LineOptions options; }
struct KeyArm { ElementId id; ui::Action action; input::Key key; }
struct ScrollRegion { ElementId id; ui::Rect bounds; uint parent,paint_order; }
struct ScrollInfo { float offset, limit, minimum; }
struct ScrollResult { float consumed, remaining; }
struct ScrollDelta { float x, y; }
struct ScrollResult2D { ScrollDelta consumed, remaining; }
struct Pointer { float x, y; bool pressed, released, down, cancelled; }
struct NodeData
{
    gpui::FocusHandle focus_tracker;
    HitboxId hitbox; ElementStateRef interaction;
    CacheRecord cache;
    CustomRecord custom;
    AnchoredRecord anchored; DeferredRecord deferred;
    Element style; // text slice is cleared after copying into the frame text arena
    Path path;
    ui::Rect bounds, layout_bounds, clip_bounds, shadow_clip_bounds;
    ResolvedMargins margin;
    float scroll_max, scroll_min, scroll_max_x, scroll_min_x;
    float intrinsic_width, intrinsic_height;
    float content_width, content_height;
    float layout_padding; // compatibility value for uniform-list source queries
    ui::layout::BoxInsets layout_insets;
    text::Run text_run;
    text::FontRuns font_runs;
    text::TextRuns styled_runs;
    text::StyledLine styled_line;
    text::ColorRun color_run;
    image::Run image_run;
    ElementId id;
    uint first_child, last_child, next_sibling, context_index;
    ScrollHandle tracker;
    ulong tracker_revision;
    fault tracker_error;
    bool tracker_keep;
    bool variable, variable_planned, variable_ready, variable_started, variable_group;
    bool variable_measured_builder, variable_row, variable_sample, variable_ready_declared, variable_ready_value;
    uint variable_row_owner;
    VariablePending variable_pending;
    VariableBehavior variable_behavior;
    double variable_hold;
    ui::list::Capture* variable_capture;
    ui::list::Data* variable_snapshot;
    VariableListOptions variable_options;
    UniformPlan variable_plan;
    float variable_width;
    uint variable_group_index, variable_index;
    bool uniform, uniform_planned, uniform_ready;
    UniformListSpec uniform_spec;
    UniformListOptions uniform_options;
    float uniform_content_width;
    UniformListMeasurement uniform_measurement;
    bool uniform_measure_ready;
    UniformPlan uniform_plan;
    uint uniform_physical;
    bool uniform_deco_group, uniform_deco_root, uniform_deco_ready, uniform_deco_started;
    uint uniform_deco_owner, uniform_deco_group_index;
    sz text_offset, text_length;
}
struct State @private
{
    bool has_no_display;
    bool has_hidden;
    // Any variable row retained as an off-screen focused row (prepaint).
    bool has_retained_focus_rows;
    text::WindowTextSystem window_text; text::WindowTextTransaction text_transaction;
    text::TextSystem* text_parent; ulong text_binding; bool text_bound;
    ui::GlyphRenderContext glyph_context; text::SubpixelSettings glyph_settings; bool glyph_context_enabled;
    // Per-frame caps and stable per-node buffers (storage.c3). Node-domain
    // slices hold node_capacity elements, slot-domain slices slot_capacity.
    TreeLimits limits;
    uint node_capacity, slot_capacity;
    TextLayoutUse[TEXT_USE_LIMIT] text_uses; uint text_use_count;
    text::LineLayoutIndex[] callback_text_start; bool[] callback_text_active;
    // Node-domain scratch reused by deferred ordering, hitbox ranking, scroll
    // publication, layout and view-cache passes; never live across calls.
    uint[] scratch_order, scratch_rank, scratch_index, scratch_paint;
    float[] scratch_x, scratch_y;
    bool[] scratch_flag;
    uint[] slot_lookup; // open-addressing path hash -> committed slot + 1
    bool[] candidate_fresh; // candidate slot assigned a new generation this frame
    uint[] slot_scratch; // slot -> bank position + 1; all zero between uses
    bool[] scroll_changed; float[] scroll_offset_x, scroll_offset_y; // Tree.scroll_by per-slot scratch
    // Layout pass scratch (one pass at a time: the engine is shared per tree).
    ui::layout::LayoutId[] layout_ids, layout_arena; bool[] layout_included; uint[] layout_source;
    ui::layout::Style[] layout_styles; // request_frame_node per-level styles (limits.depth)
    SiblingKey[] sibling_keys; uint sibling_stamp; // Frame.add duplicate-key index (storage.c3)
    uint slot_cursor;
    ui::drag::Point drag_preview_position;
    uint drag_preview_root;ui::drag::Registry* drag_preview_registry;
    CursorTree* cursors;
    StateStore* element_states; bool closing;
    SemanticTree* semantics;
    ListenerTree* listeners;
    HitboxStore* hitboxes;
    FileSession* file_drop;
    Tree* owner;
    bool custom_busy, custom_failed, query_materializing;
    ulong custom_serial;
    uint custom_node;
    CustomStep custom_step;
    ComposeEntry[DEPTH] compose_stack;
    uint compose_depth;
    ulong compose_serial, namespace_serial;
    bool compose_failed;
    Namespace[] namespaces, namespace_candidates;
    // Admitted namespaces are a dense prefix (admission appends; nothing is
    // removed mid-frame), so lookups and commit touch only these counts.
    uint namespace_count, namespace_candidate_count;
    ui::layout::Registry layout_registry;
    ui::layout::Engine layout_engine;
    bool active, layout_dirty, measurement, measure_max_width;
    float device_scale;
    bool uniform_build, uniform_wrapper;
    uint uniform_row;
    bool candidate_started;
    bool[] reserved_candidates;
    Phase phase;
    ulong epoch, committed_epoch;
    NodeData[] nodes;
    uint node_count;
    // Text arenas hold limits.text_bytes; commit copies text_count bytes into
    // committed_text, so both hold the last published frame's bytes.
    char[] text;
    char[] committed_text;
    sz text_count;
    ui::BoxShadow[] shadow_styles;
    sz shadow_count;
    Slot[] slots, candidate;
    Path[] slot_paths; // committed path per slot
    ulong[] issued; // generations consumed by aborted frames must never revive
    Hit[] hits, candidate_hits;
    uint hit_count, candidate_hit_count;
    ScrollRegion[] scroll_regions, candidate_scroll_regions;
    uint scroll_count, candidate_scroll_count;
    TrackedScroll[] tracked;
    uint tracked_count;
    FocusEntry[] focus_entries, candidate_focus;
    uint focus_count, candidate_focus_count;
    TrackedFocus[] tracked_focus, retired_focus;
    uint tracked_focus_count;
    gpui::WeakFocusHandle logical_focus;
    gpui::FocusSnapshot committed_focus_snapshot,staged_focus_snapshot;
    bool focus_disabled;
    TabOrder* tab_order;
    ElementId[] focus_scopes,candidate_focus_scopes;
    uint focus_scope_count,candidate_focus_scope_count;
    FocusTrapEntry[DEPTH] focus_traps;
    uint focus_trap_count;
    ulong focus_trap_serial;
    TextField[] fields, candidate_fields;
    uint field_count, candidate_field_count;
    ElementId focused;
    ElementId action_root;
    ActionNode[] actions, candidate_actions;
    uint action_count, candidate_action_count;
    input::context::KeyContext[] named_contexts, candidate_named_contexts;
    KeyArm key_arm;
    ChordState chords;
    ChordRetire chord_retire;void* chord_retire_context;
    gpui::ReleaseWatch pause_watch;
    gpui::PendingInputSource* pending_input_source;
    bool key_consumer,key_consumer_access;
    gpui::EntityId pause_owner;
    input::ModifierState modifiers;
    bindings::NamedKeymap command_map;
    ulong command_generation;
    bindings::Keymap issued_map;
    ulong issued_generation;
    ulong binding_generation;
    bool binding_exhausted;
    bool window_active;
    ui::Scene* scene;
    ui::Scene* staging;
    ElementId armed;
    ui::Action armed_action;
    Pointer pointer;
}
struct Tree { Tree* anchor; gpui::App* app; ulong app_identity, identity; State* state; }
struct Frame { Tree* tree; ulong epoch; }
struct Node { Frame frame; uint index; }
ulong next_tree_identity = 1;

fn bool finite_rect(ui::Rect r) @private =>
    math::is_finite(r.x) && math::is_finite(r.y) && math::is_finite(r.width) &&
    math::is_finite(r.height) && r.width >= 0 && r.height >= 0 &&
    math::is_finite(r.x + r.width) && math::is_finite(r.y + r.height);
fn bool finite_color(ui::Color c) @private =>
    math::is_finite(c.r) && math::is_finite(c.g) && math::is_finite(c.b) && math::is_finite(c.a);
fn bool valid_length(Length length) @private =>
    length.kind >= Sizing.CONTENT && length.kind <= Sizing.REM &&
    math::is_finite(length.value) && length.value >= 0 &&
    math::is_finite(length.min) && length.min >= 0 && math::is_finite(length.max) && length.max >= 0 &&
    (!length.constrained || length.max >= length.min);
fn bool selection_valid(Element e) @private
{
    if ((sz)e.selection.anchor > e.text.len || (sz)e.selection.caret > e.text.len) return false;
    if ((sz)e.selection.anchor < e.text.len && (e.text[e.selection.anchor] & 0xc0) == 0x80) return false;
    if ((sz)e.selection.caret < e.text.len && (e.text[e.selection.caret] & 0xc0) == 0x80) return false;
    if (e.composing)
    {
        editing::Range r = e.marked_range;
        return r.start <= r.end && (sz)r.end <= e.text.len &&
            ((sz)r.start == e.text.len || (e.text[r.start] & 0xc0) != 0x80) &&
            ((sz)r.end == e.text.len || (e.text[r.end] & 0xc0) != 0x80) &&
            e.selection.anchor >= r.start && e.selection.anchor <= r.end &&
            e.selection.caret >= r.start && e.selection.caret <= r.end;
    }
    if (try stops = grapheme::boundaries(e.text)) return stops.contains(e.selection.anchor) && stops.contains(e.selection.caret);
    return false;
}
fn bool valid_element(Element e) @private =>
    e.key != (Key)0 && (uint)e.paint_visibility<=1 && e.mouse_cursor.valid() && ui::valid_opacity(e.paint_opacity) && valid_length(e.width_size) && valid_length(e.height_size) && valid_layout_extensions(e) && valid_margins(e.margin_edges) &&
    math::is_finite(e.padding) && e.padding >= 0 && math::is_finite(e.gap) && e.gap >= 0 &&
    math::is_finite(e.line_gap) && e.line_gap >= 0 && (!e.wraps || e.is_container) &&
    (!e.wrap_reverses || e.wraps) && (!e.reverses || e.is_container) &&
    valid_position(e) && valid_grid_element(e) &&
    (!e.has_image || (e.image_fit >= ImageFit.CONTAIN && e.image_fit <= ImageFit.COVER)) && finite_color(e.image_tint) &&
    math::is_finite(e.grow_weight) && e.grow_weight >= 0 &&
    math::is_finite(e.shrink_weight) && e.shrink_weight >= 0 &&
    math::is_finite(e.corner_radius) && e.corner_radius >= 0 && math::is_finite(e.border_width) && e.border_width >= 0 && e.corner_radii.valid() && e.border_sides.valid() && e.border_pattern.valid() &&
    e.alignment >= Align.STRETCH && e.alignment <= Align.FLEX_END &&
    e.line_alignment >= LineAlign.FLEX_START && e.line_alignment <= LineAlign.END &&
    (!e.has_self_alignment || (e.self_alignment >= Align.STRETCH && e.self_alignment <= Align.FLEX_END)) &&
    (uint)e.text_rendering_mode<=2 && e.text_alignment >= TextAlign.START && e.text_alignment <= TextAlign.END &&
    (!e.editable || e.text_alignment == TextAlign.START) &&
    e.justification >= Justify.START && e.justification <= Justify.SPACE_BETWEEN &&
    math::is_finite(e.scale) && (e.shaped ? (e.font_size > 0 && e.font_size <= 128) : (!e.text.len || e.scale > 0)) &&
    (!e.editable || (e.shaped && e.action && e.accepts_focus && selection_valid(e))) &&
    e.text_options.valid() && (e.shaped || (!e.text_options.height && !e.text_options.tracking)) &&
    (!e.wrap_text || (e.shaped && !e.editable)) &&
    e.overflow.valid() && e.max_text_lines<=text::WRAP_ROW_LIMIT &&
    e.color_palette<=65535 && (!e.colored_text || (e.shaped && !e.editable)) &&
    (!(e.overflow.enabled || e.max_text_lines) || (e.shaped && !e.editable)) &&
    (!e.composing || e.editable) && (!e.run_styles.len || (e.shaped && !e.editable)) &&
    valid_typography_paint(e.typography_paint,e.shaped,e.editable) && valid_interactivity(e) && (!e.rich || (e.shaped && !e.editable && !e.run_styles.len)) && (!e.styled_runs.len || e.rich) && valid_action_listeners(e) && e.event_listeners.valid() && e.semantic_description.valid() &&
    (!(e.scrolls || e.scrolls_x) || e.is_container) &&
    (!e.has_tracker || e.scrolls || e.scrolls_x) && (!e.has_focus_scope || e.is_container) &&
    ui::valid_shadows(e.shadow_styles) && (!e.has_gradient || e.gradient_fill.valid()) && finite_color(e.background) && finite_color(e.hover) && finite_color(e.pressed) && finite_color(e.foreground) && finite_color(e.focus_color) && finite_color(e.border_color);

fn State*? validate_tree(Tree* tree) @private
{
    if (!tree || !tree.anchor || !tree.state) return TREE_CLOSED~;
    if (tree.anchor != tree) return TREE_MOVED~;
    gpui::validate_app(tree.app)!;
    if (tree.app_identity != tree.app.identity) return gpui::WRONG_APP~;
    sync_owned_focus(tree.state);
    return tree.state;
}
// `limits` caps every frame of this tree; buffers commit on demand up to them.
fn void? Tree.init(&self, gpui::App* app, TreeLimits limits = DEFAULT_TREE_LIMITS)
{
    if (self.anchor) return gpui::ALREADY_INITIALIZED~;
    if (!limits.valid()) return INVALID_ELEMENT~;
    if (next_tree_identity == ulong::max) return GENERATION_EXHAUSTED~;
    gpui::attach_resource(app)!;
    defer catch gpui::detach_resource(app);
    State* state=mem::new(State); defer catch mem::free(state);
    state.limits=limits;
    defer catch release_tree_storage(state);
    reserve_tree_storage(state)!;
    grow_node_domain(state,1)!; grow_slot_domain(state,1)!;
    state.layout_registry.init(app)!; defer catch state.layout_registry.close()!!;
    state.layout_engine=state.layout_registry.create()!;
    self.anchor = self; self.app = app; self.app_identity = app.identity;
    self.identity = next_tree_identity++;
    self.state = state;
    state.owner=self;
    state.device_scale=1;
    self.state.window_active = true;
    self.state.binding_generation = 1;
    self.state.chords.resolver.timeout_ms = 1000;
    self.state.scene = mem::new(ui::Scene);
    self.state.staging = mem::new(ui::Scene);
}
fn void? Tree.close(&self)
{
    State* state = validate_tree(self)!;
    if (state.active || state.key_consumer || listener_tree_busy(self)) return FRAME_BUSY~;
    // A borrowed element state value or a running state dispose() must not
    // see its storage freed underneath it; close never reenters itself.
    if (state.closing || element_states_busy(state)) return FRAME_BUSY~;
    state.closing=true;
    defer catch state.closing=false;
    // Element state dispose() runs first, against an otherwise intact tree;
    // closing refuses Tree.close and Frame begin from inside it.
    close_element_states(state);
    close_hitboxes(state);
    if(state.pending_input_source)
    {
        uint guard=enter_listener_tree(self)!;defer leave_listener_tree(guard);
        gpui::close_pending_source(state.pending_input_source);
    }
    close_tree_text(state)!;
    close_semantics(state)!;
    close_listeners(state)!;
    close_file_drop(state);
    close_cursors(state);
    clear_timeout_owner(state);
    unbind_scrolls(self);
    drop_focus_bindings(state);
    state.layout_engine.release()!; state.layout_registry.close()!;
    state.scene.images.close()!; state.staging.images.close()!;
    mem::free(state.scene); mem::free(state.staging);
    release_tree_storage(state); mem::free(state);
    self.state = null;
    gpui::detach_resource(self.app);
}
fn State*? validate_frame(Frame frame) @private
{
    State* state = validate_tree(frame.tree)!;
    if (!state.active || state.epoch != frame.epoch) return STALE_FRAME~;
    return state;
}
fn State*? require_phase(Frame frame, Phase phase) @private
{
    State* state = validate_frame(frame)!;
    if (state.custom_busy) return WRONG_PHASE~;
    if (state.custom_failed) return CUSTOM_FAILED~;
    if (state.compose_failed) return COMPOSITION_FAILED~;
    if (state.phase != phase) return WRONG_PHASE~;
    return state;
}
fn NodeData*? validate_node(Frame frame, Node node) @private
{
    State* state = validate_frame(frame)!;
    if (node.frame.tree != frame.tree || node.frame.epoch != frame.epoch || node.index >= state.node_count) return STALE_NODE~;
    if (state.compose_depth && state.phase == Phase.BUILD)
    {
        Path* root=&state.nodes[state.compose_stack[state.compose_depth-1].root].path;
        Path* target=&state.nodes[node.index].path;
        if (!path_equals(root,target) && !path_ancestor(root,target)) return WRONG_PHASE~;
    }
    return &state.nodes[node.index];
}
// Path helpers take pointers: a Path is DEPTH*16 bytes and recursion-heavy
// passes must not copy it per call.
fn bool path_equals(Path* a, Path* b) @private
{
    if (a.depth != b.depth) return false;
    for (uint i = a.depth; i > 0; i--) if (!path_segment_equal(a,b,i-1)) return false;
    return true;
}
fn bool path_segment_equal(Path* a, Path* b, uint i) @private => a.keys[i] == b.keys[i] && a.namespaces[i] == b.namespaces[i];
fn ulong path_hash(Path* path) @private
{
    ulong hash=0xcbf29ce484222325UL ^ path.depth;
    for (uint i=0;i<path.depth;i++)
    {
        hash=(hash ^ (ulong)path.keys[i]) * 0x100000001b3UL;
        hash=(hash ^ path.namespaces[i]) * 0x100000001b3UL;
    }
    return hash ^ (hash >> 29);
}
fn bool path_keys_equal(Path* a, Path* b) @private
{
    if (a.depth != b.depth) return false;
    for (uint i=0;i < a.depth;i++) if (a.keys[i] != b.keys[i]) return false;
    return true;
}
fn void copy_description(State* state, NodeData* node, Element element, image::Run image_run = {},text::FontRuns runs={},text::TextRuns styled={}) @private
{
    node.style = element;
    state.has_no_display|=element.no_display;
    state.has_hidden|=element.paint_visibility==Visibility.HIDDEN;
    node.style.semantic_description={};
    node.style.event_listeners={};
    node.style.text_input_handler={};
    node.style.text = "";
    node.style.run_styles={}; node.font_runs=runs;
    node.style.styled_runs={}; node.styled_runs=styled;
    node.style.typography_paint=null;
    node.style.image_source = {}; node.image_run = image_run;
    node.style.tracker={};
    node.style.focus_tracker={};
    sz shadow_offset=state.shadow_count;
    foreach (index,shadow : element.shadow_styles) state.shadow_styles[shadow_offset+index]=shadow;
    state.shadow_count+=element.shadow_styles.len;
    node.style.shadow_styles=state.shadow_styles[shadow_offset:element.shadow_styles.len];
    node.text_offset = state.text_count;
    node.text_length = element.text.len;
    foreach (index, c : element.text) state.text[state.text_count + index] = c;
    state.text_count += element.text.len;
}
fn Frame? begin(Tree* tree, ui::Rect viewport, Element root) @private
{
    State* state = validate_tree(tree)!;
    if (state.active || state.key_consumer || listener_tree_busy(tree)) return FRAME_BUSY~;
    // No frame while element state is borrowed, scoped, dropping or closing.
    if (state.closing || element_states_busy(state)) return FRAME_BUSY~;
    if (!finite_rect(viewport) || !valid_element(root)) return INVALID_ELEMENT~;
    root.hard_text=false;
    if (root.shaped)
    {
        if (root.editable) { text::valid(root.text,root.font_size)!; }
        else { text::valid_paragraph(root.text,root.font_size)!; }
        root.hard_text=!root.editable && text::has_hard_lines(root.text);
        root.font_face=root.font_face.canonical()!; root.text_options=root.text_options.canonical()!;
        root.overflow=root.overflow.canonical()!;
    }
    text::FontRuns runs;
    if (root.run_styles.len) runs=root.hard_text ? text::paragraph_runs(root.text,root.run_styles)! : text::font_runs(root.text,root.run_styles)!;
    text::TextRuns styled;
    if (root.rich) styled=root.hard_text ? text::paragraph_styles(root.text,root.styled_runs)! : text::text_runs(root.text,root.styled_runs)!;
    normalize_typography(&root,&runs,&styled)!;
    if (root.text.len > state.limits.text_bytes || root.shadow_styles.len > shadow_capacity(state.limits)) return CAPACITY~;
    if (state.epoch == ulong::max) return GENERATION_EXHAUSTED~;
    grow_text(state,root.text.len)!; grow_shadows(state,root.shadow_styles.len)!;
    begin_tree_text(state)!;
    defer catch state.text_transaction.dispose();
    state.staging.images.reset()!;
    defer catch state.staging.images.reset()!!;
    state.staging.logical_scale=state.device_scale;
    state.staging.atlas.set_raster_scale(state.device_scale)!;
    image::Run image_run;
    if (root.has_image) image_run = state.staging.images.prepare(root.image_source,root.image_frame)!;
    ScrollHandle tracker;
    if (root.has_tracker) tracker=capture_scroll(tree,root.tracker,state.epoch+1)!;
    defer catch drop_scroll_capture(tree,state.epoch+1,&tracker);
    gpui::FocusHandle focus_tracker;
    if (root.has_focus_tracker)
    {
        validate_focus_tracker(tree,root.focus_tracker)!;
        if (!state.measurement) focus_tracker=root.focus_tracker.clone()!;
    }
    defer catch focus_tracker.dispose();
    listeners::Set listeners=clone_listeners(root.event_listeners,tree.app)!;
    defer drop_listeners(&listeners);
    ui::input_handler::Handler input_handler=clone_input_handler(root.text_input_handler,tree.app)!;
    defer input_handler.dispose();
    begin_semantics(state,root.semantic_description)!;
    defer catch abort_semantics(state);
    reset_listener_draft(state,&listeners,&input_handler)!;
    state.epoch++; state.active = true; state.phase = Phase.BUILD;
    state.custom_failed=false;
    state.compose_failed=false; state.compose_depth=0; @stable_clear(state.namespace_candidates,state.namespace_candidate_count); state.namespace_candidate_count=0;
    state.drag_preview_root=0;state.drag_preview_registry=null;
    begin_sibling_keys(state);
    state.node_count = 1; state.text_count = 0; state.shadow_count=0; state.uniform_build = false; state.uniform_wrapper = false;
    state.candidate_started=false; @stable_clear(state.reserved_candidates,state.reserved_candidates.len);
    state.nodes[0] = {};
    state.has_no_display=false;
    state.has_hidden=false;
    state.has_retained_focus_rows=false;
    state.nodes[0].tracker=tracker;
    state.nodes[0].focus_tracker=focus_tracker.take();
    copy_description(state, &state.nodes[0], root, image_run,runs,styled);
    state.nodes[0].path.depth = 1;
    state.nodes[0].path.keys[0] = root.key;
    state.nodes[0].bounds = viewport;
    state.nodes[0].layout_bounds = viewport;
    return {tree, state.epoch};
}
fn void abort(Frame frame) @private
{
    // A committed frame may close its tree before the surrounding macro returns.
    if (!frame.tree.state) return;
    State* state = validate_tree(frame.tree)!!;
    if (state.epoch == frame.epoch)
    {
        state.staging.images.reset()!!;
        state.text_transaction.dispose();
        abort_semantics(state);
        abort_listeners(state);
        abort_cursors(state);
        drop_customs(state);
        finish_cache_frames(state,false);
        foreach (&node : state.nodes[:state.node_count])
        {
            drop_scroll_capture(frame.tree,frame.epoch,&node.tracker);
            node.focus_tracker.dispose();
            ui::list::drop_capture(&node.variable_capture);
            mem::free(node.variable_snapshot); node.variable_snapshot=null;
        }
        end_drag_preview(state);
        state.active = false;
    }
}
macro void? Tree.@frame(&self, ui::Rect viewport, Element root; @body(Frame frame))
{
    Frame frame = begin(self, viewport, root)!;
    defer abort(frame);
    @body(frame);
}
fn Node? Frame.root(self) { (void)validate_frame(self)!; return {self, 0}; }
fn Node? Frame.add(self, Node parent, Element element)
{
    State* state = require_phase(self, Phase.BUILD)!;
    NodeData* owner = validate_node(self, parent)!;
    confine_tooltip(state,parent.index)!;
    if(owner.custom.post_layout && !(state.compose_depth && state.custom_step==CustomStep.POST_LAYOUT && state.custom_node==parent.index && state.compose_stack[state.compose_depth-1].root==parent.index))return WRONG_PHASE~;
    if ((owner.uniform || owner.variable || owner.variable_group) && !state.uniform_wrapper) return WRONG_PHASE~;
    if (owner.uniform_deco_group && !state.uniform_wrapper) return WRONG_PHASE~;
    if (owner.uniform_deco_root && !state.uniform_wrapper && !(state.uniform_build && state.uniform_row == parent.index)) return WRONG_PHASE~;
    if (state.uniform_build && !state.uniform_wrapper &&
        !path_equals(&state.nodes[state.uniform_row].path,&owner.path) &&
        !path_ancestor(&state.nodes[state.uniform_row].path,&owner.path)) return WRONG_PHASE~;
    if (!owner.style.is_container || !valid_element(element)) return INVALID_ELEMENT~;
    element.hard_text=false;
    if (element.shaped)
    {
        if (element.editable) { text::valid(element.text,element.font_size)!; }
        else { text::valid_paragraph(element.text,element.font_size)!; }
        element.hard_text=!element.editable && text::has_hard_lines(element.text);
        element.font_face=element.font_face.canonical()!; element.text_options=element.text_options.canonical()!;
        element.overflow=element.overflow.canonical()!;
    }
    text::FontRuns runs;
    if (element.run_styles.len) runs=element.hard_text ? text::paragraph_runs(element.text,element.run_styles)! : text::font_runs(element.text,element.run_styles)!;
    text::TextRuns styled;
    if (element.rich) styled=element.hard_text ? text::paragraph_styles(element.text,element.styled_runs)! : text::text_runs(element.text,element.styled_runs)!;
    normalize_typography(&element,&runs,&styled)!;
    if (sibling_key_taken(state, parent.index, element.key)) return DUPLICATE_KEY~;
    if (!parent.index && element.key == TOOLTIP_KEY && !(state.hitboxes && state.hitboxes.building_tooltip)) return INVALID_ELEMENT~;
    // Cap admission precedes every capture and mutation, so a refused add
    // leaves the frame unchanged and still usable.
    if (state.node_count >= state.limits.nodes || owner.path.depth >= state.limits.depth ||
        (sz)element.text.len > state.limits.text_bytes - state.text_count ||
        (sz)element.shadow_styles.len > shadow_capacity(state.limits) - state.shadow_count) return CAPACITY~;
    grow_node_domain(state,state.node_count+1)!;
    grow_text(state,state.text_count+element.text.len)!;
    grow_shadows(state,state.shadow_count+element.shadow_styles.len)!;
    ScrollHandle tracker;
    if (element.has_tracker)
    {
        if (state.measurement) { validate_measure_tracker(self.tree,element.tracker)!; }
        else { tracker=capture_scroll(self.tree,element.tracker,self.epoch)!; }
    }
    defer catch drop_scroll_capture(self.tree,self.epoch,&tracker);
    gpui::FocusHandle focus_tracker;
    if (element.has_focus_tracker) focus_tracker=capture_focus(self.tree,element.focus_tracker)!;
    defer catch focus_tracker.dispose();
    image::Run image_run;
    if (element.has_image) image_run = state.staging.images.prepare(element.image_source,element.image_frame)!;
    ui::dynamic::Description* cache_description=capture_cache_description(self,parent,element)!;
    defer catch {if(cache_description)ui::dynamic::drop_description(cache_description);}
    listeners::Set listeners=clone_listeners(element.event_listeners,self.tree.app)!;
    defer drop_listeners(&listeners);
    ui::input_handler::Handler input_handler=clone_input_handler(element.text_input_handler,self.tree.app)!;
    defer input_handler.dispose();
    ui::accessibility::Owned* semantic=capture_semantics(state,element.semantic_description)!;
    defer catch {if(semantic)ui::accessibility::drop_description(semantic);}
    // The listener banks exist before the node is admitted; nothing below fails.
    if (listeners.count || input_handler.registry) (void)ensure_listener_tree(state)!;
    uint index = state.node_count++;
    admit_semantics(state,index,semantic);
    publish_listener_node(state,index,&listeners,&input_handler);
    NodeData* node = &state.nodes[index];
    *node = {};
    node.cache.description=cache_description;
    node.tracker=tracker.take();
    node.focus_tracker=focus_tracker.take();
    copy_description(state, node, element, image_run,runs,styled);
    node.path = owner.path;
    node.path.keys[node.path.depth++] = element.key;
    if (owner.last_child) { state.nodes[owner.last_child - 1].next_sibling = index + 1; }
    else { owner.first_child = index + 1; }
    owner.last_child = index + 1;
    insert_sibling_key(state, parent.index, element.key);
    return {self, index};
}
// prepare_regions recurses once per tree level; the per-node work lives in
// prepare_region_node (@noinline) so the recursive frame stays small.
// Returns false when the node's children are not walked here.
fn bool? prepare_region_node(State* state, uint index, ScrollDelta* shift_io, ui::Rect inherited, uint* scroll_parent_io, ui::Rect* child_clip_out, ScrollDelta* child_shift_out) @noinline @private
{
    NodeData* node = &state.nodes[index];
    ScrollDelta shift=*shift_io; uint scroll_parent=*scroll_parent_io;
    if (capture_deferred_region(state,index,shift,inherited,scroll_parent)!) return false;
    node.bounds = node.layout_bounds;
    node.bounds.x -= shift.x; node.bounds.y -= shift.y;
    if (!finite_rect(node.bounds)) return INVALID_ELEMENT~;
    place_anchored_region(state,index,&shift)!;
    node.shadow_clip_bounds=inherited;
    node.clip_bounds = node.style.clips ? inherited.intersection(node.bounds)! : inherited;
    update_text_scroll(state, node)!;
    insert_node_hitbox(state,index)!;
    ui::Rect hit = node.bounds.intersection(node.clip_bounds)!;
    bool visible=node_visible(state,index);
    if (!node.style.disabled && hit.width && hit.height)
    {
        if (visible && (node.style.action || node.style.accepts_focus)) state.candidate_hits[state.candidate_hit_count++] = {node.id, hit, node.style.action};
        if (node.style.accepts_focus) state.candidate_focus[state.candidate_focus_count++] = {node.id, hit, visible ? node.style.action:(ui::Action)0, visible && (node.style.editable || draft_input_handler(state,index))};
        if (node.style.has_focus_scope) state.candidate_focus_scopes[state.candidate_focus_scope_count++]=node.id;
        if (visible && node.style.editable)
        {
            ui::Rect clip = node.clip_bounds.intersection(content_bounds(node))!;
            state.candidate_fields[state.candidate_field_count++] = {node.id, clip,
                text_origin_x(state, node), content_bounds(node).y + (content_bounds(node).height - node.text_run.height) / 2,
                node.text_offset, node.text_length, node.style.font_size, node.style.selection.caret,node.style.font_face,node.style.text_options};
        }
    }
    else if(!node.style.disabled && variable_retained_focus_node(state,node))
    {retain_variable_focus_region(state,node,hit,visible);}
    ui::Rect child_clip = node.clip_bounds;
    ScrollDelta child_shift = shift;
    if (node.style.scrolls || node.style.scrolls_x)
    {
        child_clip = child_clip.intersection(content_bounds(node))!;
        if(visible)
        {
            state.candidate_scroll_regions[state.candidate_scroll_count++] = {.id=node.id,.bounds=child_clip,.parent=scroll_parent};
            scroll_parent = state.candidate_scroll_count;
        }
        Slot slot=state.candidate[node.id.slot-1];
        child_shift.x += slot.offset_x;
        child_shift.y += (float)((double)slot.offset-virtual_base(node));
        if (!math::is_finite(child_shift.x) || !math::is_finite(child_shift.y)) return INVALID_ELEMENT~;
    }
    *shift_io=shift; *scroll_parent_io=scroll_parent; *child_clip_out=child_clip; *child_shift_out=child_shift;
    return true;
}
fn void? prepare_regions(State* state, uint index, ScrollDelta shift, ui::Rect inherited, uint scroll_parent) @private
{
    if (!node_displayed(state,index)) return;
    ui::Rect child_clip; ScrollDelta child_shift;
    if (!prepare_region_node(state,index,&shift,inherited,&scroll_parent,&child_clip,&child_shift)!) return;
    NodeData* node = &state.nodes[index];
    for (uint child = node.first_child; child; child = state.nodes[child - 1].next_sibling)
    {
        if (state.nodes[child-1].uniform_deco_group) continue;
        prepare_regions(state, child - 1, child_shift, child_clip, scroll_parent)!;
    }
    for (uint child = node.first_child; child; child = state.nodes[child - 1].next_sibling)
    {
        if (state.nodes[child-1].uniform_deco_group) prepare_regions(state,child-1,shift,child_clip,scroll_parent)!;
    }
}
fn void? Frame.prepaint(self)
{
    State* state = require_phase(self, Phase.LAYOUT)!;
    if (state.measurement) return WRONG_PHASE~;
    foreach (index,&node : state.nodes[:state.node_count]) if (node_displayed(state,(uint)index) && ((node.uniform && !node.uniform_ready) || (node.variable && !node.variable_ready))) return WRONG_PHASE~;
    ui::views::resolve_cache_roots(self)!;
    materialize_container_queries(state)!;
    prepare_interactions(self)!;
    defer catch reset_failed_tooltip(state);
    clear_nondisplayed_layout(state);
    prepare_candidates(self)!;
    for (uint n = 0; n < state.node_count; n++)
    {
        NodeData* node = &state.nodes[n];
        Slot* slot = &state.candidate[node.id.slot - 1];
        slot.scrollable = node.style.scrolls;
        slot.scroll_max = slot.scrollable ? node.scroll_max : 0;
        slot.scroll_min = slot.scrollable ? node.scroll_min : 0;
        if (slot.offset > slot.scroll_max) slot.offset = slot.scroll_max;
        if (slot.offset < slot.scroll_min) slot.offset = slot.scroll_min;
        if (!slot.scrollable) slot.offset = 0;
        slot.scrollable_x=node.style.scrolls_x;
        slot.scroll_max_x=slot.scrollable_x ? node.scroll_max_x : 0;
        slot.scroll_min_x=slot.scrollable_x ? node.scroll_min_x : 0;
        if (slot.offset_x > slot.scroll_max_x) slot.offset_x=slot.scroll_max_x;
        if (slot.offset_x < slot.scroll_min_x) slot.offset_x=slot.scroll_min_x;
        if (!slot.scrollable_x) slot.offset_x=0;
    }
    apply_scroll_requests(self.tree)!;
    validate_uniform_coverage(state)!;
    validate_variable_coverage(state)!;
    state.candidate_hit_count = 0;
    state.candidate_scroll_count = 0;
    state.candidate_focus_count = 0;
    state.candidate_focus_scope_count = 0;
    state.candidate_field_count = 0;
    state.candidate_action_count = 0;
    foreach (index,&node : state.nodes[:state.node_count])
    {
        if (node_displayed(state,(uint)index) && node_visible(state,(uint)index) && !node.style.disabled && (node.style.action_listener_count || node.style.context_tag || node.context_index))
        {
            state.candidate_actions[state.candidate_action_count++] = {.id = node.id,
                .listeners = node.style.action_listeners, .count = node.style.action_listener_count, .context = node.style.context_tag,
                .named_index = node.context_index};
        }
    }
    begin_hitboxes(state)!;
    refresh_retained_focus_rows(state);
    prepare_regions(state, 0, {}, state.nodes[0].layout_bounds, 0)!;
    prepare_deferred_regions(state)!;
    order_deferred_hits(state);
    prepaint_deferred_customs(state)!;
    finish_interactions(state)!;
    finish_hitboxes(state)!;
    state.phase = Phase.PREPAINT;
}
fn Hit hit_at(Hit[] hits, float x, float y) @private
{
    for (sz i = hits.len; i > 0; i--) if (hits[i - 1].bounds.contains(x, y)) return hits[i - 1];
    return {};
}
// paint_node recurses once per tree level, so its frame holds only the clip
// scope and scalars; the per-node work lives in @noinline helpers.
fn bool? paint_node_open(State* state, uint index, float inherited, float* opacity_out, sz* own_first_out) @noinline @private
{
    NodeData* node = &state.nodes[index];
    float opacity=inherited*element_opacity(&node.style);
    sz own_first=state.staging.count;
    *opacity_out=opacity; *own_first_out=own_first;
    if (node.shadow_clip_bounds.width && node.shadow_clip_bounds.height)
    {
        state.staging.@clip(node.shadow_clip_bounds)
        {
            foreach (shadow : node.style.shadow_styles)
            {
                if (shadow.inset) continue;
                if (node.style.has_corners) { state.staging.shadow_corners(node.bounds,shadow,node.style.corner_radii)!; }
                else { state.staging.shadow(node.bounds,shadow,node.style.corner_radius)!; }
            }
        }!;
    }
    if (!node.clip_bounds.width || !node.clip_bounds.height) { ui::fade_quads(state.staging,own_first,opacity); return false; }
    paint_listeners(state,index);
    register_tab_node(state,index);
    return true;
}
fn void? paint_node_own(State* state, uint index, float opacity, sz own_first) @noinline @private
{
    NodeData* node = &state.nodes[index];
    {
        if (node.style.has_background)
        {
            ui::Color color = node.style.background;
            bool gradient=node.style.has_gradient;
            // Pinned Div hover style: any hovered hitbox, not only the topmost action.
            if (!node.style.disabled && state.hitboxes && hovered_in(state.hitboxes,frame_test(state.hitboxes),node.hitbox))
            {
                if (node.style.has_hover) { color = node.style.hover; gradient=false; }
                if (node.style.has_pressed && state.pointer.down && node.id.equals(state.armed) && node.style.action == state.armed_action) { color = node.style.pressed; gradient=false; }
            }
            if (node.style.has_corners)
            {
                if (gradient) { state.staging.gradient_corners(node.bounds,node.style.gradient_fill,node.style.corner_radii)!; }
                else { state.staging.rounded_corners(node.bounds,color,node.style.corner_radii)!; }
            }
            else if (gradient) { state.staging.gradient(node.bounds,node.style.gradient_fill,node.style.corner_radius)!; }
            else { state.staging.rounded(node.bounds, color, node.style.corner_radius)!; }
        }
        foreach (shadow : node.style.shadow_styles)
        {
            if (!shadow.inset) continue;
            if (node.style.has_corners) { state.staging.shadow_corners(node.bounds,shadow,node.style.corner_radii)!; }
            else { state.staging.shadow(node.bounds,shadow,node.style.corner_radius)!; }
        }
        paint_image(state, node)!;
        if (node.style.uses_layout_border || node.style.has_border_sides || ((node.style.has_corners || node.style.border_pattern == ui::BorderStyle.DASHED) && node.style.border_width))
        {
            ui::BorderWidths widths=node.style.uses_layout_border ? ui::border_widths(node.layout_insets.border.left,node.layout_insets.border.top,node.layout_insets.border.right,node.layout_insets.border.bottom) : node.style.has_border_sides ? node.style.border_sides : ui::border_widths(node.style.border_width,node.style.border_width,node.style.border_width,node.style.border_width);
            ui::Corners radii=node.style.has_corners ? node.style.corner_radii : ui::uniform_corners(node.style.corner_radius);
            state.staging.border(node.bounds,node.style.border_color,widths,radii,node.style.border_pattern)!;
        }
        else if (node.style.border_width) { state.staging.rounded(node.bounds, node.style.border_color, node.style.corner_radius, node.style.border_width)!; }
        paint_text(state, node)!;
        paint_custom(state,index)!;
        ui::fade_quads(state.staging,own_first,opacity);
    }
}
fn void? paint_node_focus(State* state, uint index, float opacity) @noinline @private
{
    sz focus_first=state.staging.count;
    paint_focus(state, &state.nodes[index])!;
    ui::fade_quads(state.staging,focus_first,opacity);
}
// `inherited` is the product of the ancestors' opacity (1 at the root).
fn void? paint_node(State* state, uint index, float inherited) @private
{
    NodeData* node = &state.nodes[index];
    if (!node_displayed(state,index) || !node_visible(state,index)) return;
    if (node.deferred.enabled && !node.deferred.painting) return;
    if(begin_cache_paint(state,index)!)return;
    defer end_cache_paint(state,index);
    float opacity; sz own_first;
    if (!paint_node_open(state,index,inherited,&opacity,&own_first)!) return;
    state.staging.@clip(node.clip_bounds)
    {
        paint_node_own(state,index,opacity,own_first)!;
        for (uint child = node.first_child; child; child = state.nodes[child - 1].next_sibling)
        {
            if (!state.nodes[child-1].uniform_deco_group) paint_node(state,child-1,opacity)!;
        }
        for (uint child = node.first_child; child; child = state.nodes[child - 1].next_sibling)
        {
            if (state.nodes[child-1].uniform_deco_group) paint_node(state,child-1,opacity)!;
        }
        paint_node_focus(state,index,opacity)!;
    }!;
}
fn void? Frame.paint(self)
{
    State* state = require_phase(self, Phase.PREPAINT)!;
    defer catch reset_failed_tooltip(state);
    foreach (index,&node : state.nodes[:state.node_count]) if (node_displayed(state,(uint)index) && node.uniform_deco_root && !node.uniform_deco_ready) return WRONG_PHASE~;
    state.staging.reset();
    prepare_cursor_nodes(state)!;
    prepare_listener_nodes(state);
    begin_tab_order(state)!;
    paint_node(state, 0, 1)!;
    paint_deferred_nodes(state)!;
    finish_cursor_nodes(state)!;
    complete_tab_order(state);
    state.staging.scale_output(state.device_scale)!;
    stage_cache_snapshots(state)!;
    state.phase = Phase.PAINTED;
}
fn Slot*? resolve(Tree* tree, ElementId id) @private
{
    State* state = validate_tree(tree)!;
    if (id.tree != tree.identity || !id.slot || id.slot > state.slot_capacity) return STALE_ELEMENT~;
    Slot* slot = &state.slots[id.slot - 1];
    if (!slot.alive || slot.generation != id.generation) return STALE_ELEMENT~;
    return slot;
}
// Committed path of a live slot (slot_paths is parallel to slots).
fn Path*? resolve_path(Tree* tree, ElementId id) @private
{
    (void)resolve(tree, id)!;
    return &tree.state.slot_paths[id.slot - 1];
}
fn void? Frame.commit(self)
{
    State* state = require_phase(self, Phase.PAINTED)!;
    defer catch reset_failed_tooltip(state);
    uint listener_guard=64;
    bool retires_capture=false;
    foreach (&node:state.nodes[:state.node_count])if(node.variable_capture){retires_capture=true;break;}
    if(state.listeners || state.semantics || retires_capture)listener_guard=enter_listener_tree(self.tree)!;
    defer {if(listener_guard<64)leave_listener_tree(listener_guard);}
    prepare_semantics(state)!;
    stage_focus_snapshot(state)!;
    reserve_scroll_children(state)!;
    drop_customs(state);
    if(state.text_transaction.active)state.text_transaction.preflight_commit()!;
    if(state.text_transaction.active)state.text_transaction.commit()!!;
    uint namespace_count=state.namespace_candidate_count;
    state.namespaces[:namespace_count]=state.namespace_candidates[:namespace_count];
    // Retire namespaces past the new count so the committed store holds no
    // stale live entries beyond its prefix.
    if (state.namespace_count > namespace_count) mem::clear(&state.namespaces[namespace_count], (sz)(state.namespace_count - namespace_count) * Namespace::size);
    state.namespace_count=namespace_count;
    foreach (index, &slot : state.candidate[:state.slot_capacity])
    {
        if (slot.alive && slot.generation == state.slots[index].generation &&
            (slot.offset != state.slots[index].offset || slot.offset_x != state.slots[index].offset_x))
        {
            state.armed = {}; state.armed_action = (ui::Action)0;
            state.key_arm = {};
            retire_chords(state);
        }
    }
    publish_scrolls(self.tree);
    // Committed buffers receive element copies of the candidate prefix; the
    // slices themselves (reservations) never move between the two sets.
    state.slots[:state.slot_capacity] = state.candidate[:state.slot_capacity];
    foreach (&node : state.nodes[:state.node_count])
    {
        uint slot=node.id.slot;
        if (slot && state.candidate_fresh[slot-1]) { state.slot_paths[slot-1]=node.path; state.candidate_fresh[slot-1]=false; }
    }
    state.hits[:state.candidate_hit_count] = state.candidate_hits[:state.candidate_hit_count]; state.hit_count = state.candidate_hit_count;
    state.scroll_regions[:state.candidate_scroll_count] = state.candidate_scroll_regions[:state.candidate_scroll_count]; state.scroll_count = state.candidate_scroll_count;
    state.focus_entries[:state.candidate_focus_count] = state.candidate_focus[:state.candidate_focus_count]; state.focus_count = state.candidate_focus_count;
    commit_tab_order(state);
    state.focus_scopes[:state.candidate_focus_scope_count]=state.candidate_focus_scopes[:state.candidate_focus_scope_count]; state.focus_scope_count=state.candidate_focus_scope_count;
    state.fields[:state.candidate_field_count] = state.candidate_fields[:state.candidate_field_count]; state.field_count = state.candidate_field_count;
    state.actions[:state.candidate_action_count] = state.candidate_actions[:state.candidate_action_count]; state.action_count = state.candidate_action_count;
    // Candidate contexts are read only at indices this frame wrote, so swap.
    input::context::KeyContext[] prior_contexts = state.named_contexts;
    state.named_contexts = state.candidate_named_contexts; state.candidate_named_contexts = prior_contexts;
    state.action_root = state.nodes[0].id; state.committed_epoch = self.epoch;
    commit_listeners(state);
    commit_hitboxes(state);
    commit_cursors(state);
    // Copy, not swap: committed nodes keep reading `text` until the next frame
    // rewrites it, so both arenas must hold this frame's bytes.
    state.committed_text[:state.text_count] = state.text[:state.text_count];
    publish_focus_bindings(state);
    commit_focus_scopes(state);
    FocusEntry focused = focus_entry(state.focus_entries[:state.focus_count], state.focused);
    if (state.key_arm.action && (focused.editable || state.key_arm.action != focused.action || !state.key_arm.id.equals(state.focused))) state.key_arm = {};
    ui::Scene* prior = state.scene; state.scene = state.staging; state.staging = prior;
    state.active = false;
    state.layout_dirty = false;
    publish_semantics(state);
    state.committed_focus_snapshot=state.staged_focus_snapshot;
    // Final-owner callbacks must observe the published frame. Keep the listener
    // busy scope while retiring them, before cache finalization checks epochs.
    foreach (&node : state.nodes[:state.node_count]) ui::list::drop_capture(&node.variable_capture,true);
    retire_listeners(state);
    if (!chord_context_retained(state)) retire_chords(state);
    bool eligible = false;
    foreach (hit : state.hits[:state.hit_count])
    {
        if (hit.id.equals(state.armed) && hit.action == state.armed_action) { eligible = true; break; }
    }
    if (!eligible) { state.armed = {}; state.armed_action = (ui::Action)0; }
    commit_element_states(state,self.epoch);
    finish_cache_frames(state,true);
    end_drag_preview(state);
}
fn void? Frame.finish(self) { self.layout()!; self.prepaint()!; self.paint()!; self.commit()!; }
fn ui::Rect? Frame.bounds(self, Node node)
{
    State* state = validate_frame(self)!;
    if (state.phase == Phase.BUILD) return WRONG_PHASE~;
    return validate_node(self, node)!.bounds;
}
fn ElementId? Frame.id(self, Node node)
{
    State* state = validate_frame(self)!;
    if (state.phase < Phase.PREPAINT) return WRONG_PHASE~;
    return validate_node(self, node)!.id;
}
fn ElementId? Tree.find(&self, Key[] keys)
{
    State* state = validate_tree(self)!;
    if (!keys.len || keys.len > DEPTH) return STALE_ELEMENT~;
    foreach (index, &slot : state.slots[:state.slot_capacity])
    {
        if (!slot.alive) continue;
        Path* path=&state.slot_paths[index];
        if (path.depth != keys.len) continue;
        bool same=true;
        foreach (depth, key : keys) if (path.keys[depth] != key) { same=false; break; }
        if (same) return {self.identity, slot.generation, (uint)index + 1};
    }
    return STALE_ELEMENT~;
}
fn ulong? Tree.activations(&self, ElementId id) => resolve(self, id)!.activations;
fn char[]? Tree.text_pixels(&self) => validate_tree(self)!.scene.atlas.data();
fn char[]? Tree.image_pixels(&self) => validate_tree(self)!.scene.images.data();
// Borrowed descriptors and pixels expire at successful frame commit or close.
// Copying the returned slice does not retain page storage.
fn image::Page[]? Tree.image_pages(&self) => validate_tree(self)!.scene.images.pages();
fn Hit? Tree.hit(&self, float x, float y)
{
    State* state = validate_tree(self)!;
    if (state.layout_dirty) return STALE_LAYOUT~;
    if (!math::is_finite(x) || !math::is_finite(y)) return INVALID_ELEMENT~;
    return hit_at(state.hits[:state.hit_count], x, y);
}
// Borrowed output is valid until the next successful frame commit or tree close.
fn gpu::Quad[]? Tree.quads(&self) => validate_tree(self)!.scene.paint();
