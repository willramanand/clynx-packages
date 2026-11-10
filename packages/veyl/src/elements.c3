// Original C3 behavioral adaptation of GPUI's element phases and keyed ID paths.
// Reference: Zed f0d896f2c18a543335eb155f729d36b624695591, crates/gpui/src/element.rs.
// Built-in measured rows/columns/labels; no Taffy or Rust trait/API parity.
module ui::elements;
import ui, gpu, gpui @public, std::math, input, text;

excuse { TREE_CLOSED, TREE_MOVED, FRAME_BUSY, STALE_FRAME, STALE_NODE,
         WRONG_PHASE, INVALID_ELEMENT, DUPLICATE_KEY, CAPACITY, STALE_ELEMENT,
         GENERATION_EXHAUSTED, STALE_LAYOUT, NOT_SCROLLABLE, NOT_FOCUSABLE }
typedef Key = ulong;
enum Phase { BUILD, LAYOUT, PREPAINT, PAINTED }
enum Sizing { CONTENT, PIXELS, PERCENT }
enum Align { STRETCH, START, CENTER, END }
enum Justify { START, CENTER, END, SPACE_BETWEEN }
struct Length { Sizing kind; float value, min, max; bool constrained; }
fn Length px(float value) => {.kind = Sizing.PIXELS, .value = value};
// A fraction: percent(0.5) is half the parent's content dimension.
fn Length percent(float value) => {.kind = Sizing.PERCENT, .value = value};
fn Length content() => {};
fn Length Length.between(self, float min, float max)
{
    self.min = min; self.max = max; self.constrained = true; return self;
}
struct ElementId { ulong tree, generation; uint slot; }
fn bool ElementId.equals(self, ElementId other) =>
    self.tree == other.tree && self.generation == other.generation && self.slot == other.slot;

struct Element
{
    Key key;
    Length width_size, height_size;
    float padding, gap, scale, grow_weight;
    Align alignment;
    Justify justification;
    uint font_size;
    ui::Color background, hover, pressed, foreground, focus_color;
    ui::Action action;
    String text;
    bool is_container, is_row, has_background, has_hover, has_pressed, clips, scrolls;
    bool accepts_focus, disabled, has_focus_color;
    bool shaped;
}
fn Element box(Key key, float height) => { .key = key, .height_size = px(height) };
fn Element Element.column(self, float padding, float gap)
{
    self.is_container = true; self.is_row = false; self.padding = padding; self.gap = gap; return self;
}
fn Element Element.row(self, float padding, float gap)
{
    self.is_container = true; self.is_row = true; self.padding = padding; self.gap = gap; return self;
}
fn Element Element.width(self, Length size) { self.width_size = size; return self; }
fn Element Element.height(self, Length size) { self.height_size = size; return self; }
fn Element Element.grow(self, float weight = 1) { self.grow_weight = weight; return self; }
fn Element Element.align(self, Align alignment) { self.alignment = alignment; return self; }
fn Element Element.justify(self, Justify justification) { self.justification = justification; return self; }
fn Element Element.bg(self, ui::Color color) { self.background = color; self.has_background = true; return self; }
fn Element Element.hover_bg(self, ui::Color color) { self.hover = color; self.has_hover = true; return self; }
fn Element Element.pressed_bg(self, ui::Color color) { self.pressed = color; self.has_pressed = true; return self; }
fn Element Element.on_click(self, ui::Action action) { self.action = action; self.accepts_focus = true; return self; }
fn Element Element.focusable(self, bool value = true) { self.accepts_focus = value; return self; }
fn Element Element.enabled(self, bool value = true) { self.disabled = !value; return self; }
fn Element Element.focus_ring(self, ui::Color color) { self.focus_color = color; self.has_focus_color = true; return self; }
fn Element Element.label(self, String text, float scale, ui::Color color)
{
    self.text = text; self.scale = scale; self.foreground = color; self.shaped = false; return self;
}
fn Element Element.shaped_label(self, String value, uint pixels, ui::Color color)
{
    self.text = value; self.font_size = pixels; self.foreground = color; self.shaped = true; return self;
}
fn Element Element.inset(self, float padding) { self.padding = padding; return self; }
fn Element Element.clip(self) { self.clips = true; return self; }
fn Element Element.scroll_y(self) { self.scrolls = true; self.clips = true; return self; }

const LIMIT = 64;
const DEPTH = 16;
struct Path { Key[DEPTH] keys; uint depth; }
struct Slot { Path path; ulong generation, activations; bool alive, scrollable; float offset, scroll_max; }
struct Hit { ElementId id; ui::Rect bounds; ui::Action action; }
struct FocusEntry { ElementId id; ui::Rect bounds; ui::Action action; }
struct KeyArm { ElementId id; ui::Action action; input::Key key; }
struct ScrollRegion { ElementId id; ui::Rect bounds; uint parent; }
struct ScrollInfo { float offset, limit; }
struct ScrollResult { float consumed, remaining; }
struct Pointer { float x, y; bool pressed, released, down, cancelled; }
struct NodeData
{
    Element style; // text slice is cleared after copying into the frame text arena
    Path path;
    ui::Rect bounds, layout_bounds, clip_bounds;
    float scroll_max;
    float intrinsic_width, intrinsic_height;
    text::Run text_run;
    ElementId id;
    uint first_child, last_child, next_sibling;
    sz text_offset, text_length;
}
struct State @private
{
    bool active, layout_dirty;
    Phase phase;
    ulong epoch;
    NodeData[LIMIT] nodes;
    uint node_count;
    char[4096] text;
    sz text_count;
    Slot[LIMIT] slots, candidate;
    ulong[LIMIT] issued; // generations consumed by aborted frames must never revive
    Hit[LIMIT] hits, candidate_hits;
    uint hit_count, candidate_hit_count;
    ScrollRegion[LIMIT] scroll_regions, candidate_scroll_regions;
    uint scroll_count, candidate_scroll_count;
    FocusEntry[LIMIT] focus_entries, candidate_focus;
    uint focus_count, candidate_focus_count;
    ElementId focused;
    KeyArm key_arm;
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
    length.kind >= Sizing.CONTENT && length.kind <= Sizing.PERCENT &&
    math::is_finite(length.value) && length.value >= 0 &&
    math::is_finite(length.min) && length.min >= 0 && math::is_finite(length.max) && length.max >= 0 &&
    (!length.constrained || length.max >= length.min);
fn bool valid_element(Element e) @private =>
    e.key != (Key)0 && valid_length(e.width_size) && valid_length(e.height_size) &&
    math::is_finite(e.padding) && e.padding >= 0 && math::is_finite(e.gap) && e.gap >= 0 &&
    math::is_finite(e.grow_weight) && e.grow_weight >= 0 &&
    e.alignment >= Align.STRETCH && e.alignment <= Align.END &&
    e.justification >= Justify.START && e.justification <= Justify.SPACE_BETWEEN &&
    math::is_finite(e.scale) && (e.shaped ? (e.font_size > 0 && e.font_size <= 128) : (!e.text.len || e.scale > 0)) &&
    (!e.scrolls || e.is_container) &&
    finite_color(e.background) && finite_color(e.hover) && finite_color(e.pressed) && finite_color(e.foreground) && finite_color(e.focus_color);

fn State*? validate_tree(Tree* tree) @private
{
    if (!tree || !tree.anchor || !tree.state) return TREE_CLOSED~;
    if (tree.anchor != tree) return TREE_MOVED~;
    gpui::validate_app(tree.app)!;
    if (tree.app_identity != tree.app.identity) return gpui::WRONG_APP~;
    return tree.state;
}
fn void? Tree.init(&self, gpui::App* app)
{
    if (self.anchor) return gpui::ALREADY_INITIALIZED~;
    if (next_tree_identity == ulong::max) return GENERATION_EXHAUSTED~;
    gpui::attach_resource(app)!;
    self.anchor = self; self.app = app; self.app_identity = app.identity;
    self.identity = next_tree_identity++;
    self.state = mem::new(State);
    self.state.window_active = true;
    self.state.scene = mem::new(ui::Scene);
    self.state.staging = mem::new(ui::Scene);
}
fn void? Tree.close(&self)
{
    State* state = validate_tree(self)!;
    if (state.active) return FRAME_BUSY~;
    mem::free(state.scene); mem::free(state.staging); mem::free(state);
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
    if (state.phase != phase) return WRONG_PHASE~;
    return state;
}
fn NodeData*? validate_node(Frame frame, Node node) @private
{
    State* state = validate_frame(frame)!;
    if (node.frame.tree != frame.tree || node.frame.epoch != frame.epoch || node.index >= state.node_count) return STALE_NODE~;
    return &state.nodes[node.index];
}
fn bool path_equals(Path a, Path b) @private
{
    if (a.depth != b.depth) return false;
    for (uint i = 0; i < a.depth; i++) if (a.keys[i] != b.keys[i]) return false;
    return true;
}
fn void copy_description(State* state, NodeData* node, Element element) @private
{
    node.style = element;
    node.style.text = "";
    node.text_offset = state.text_count;
    node.text_length = element.text.len;
    foreach (index, c : element.text) state.text[state.text_count + index] = c;
    state.text_count += element.text.len;
}
fn Frame? begin(Tree* tree, ui::Rect viewport, Element root) @private
{
    State* state = validate_tree(tree)!;
    if (state.active) return FRAME_BUSY~;
    if (!finite_rect(viewport) || !valid_element(root)) return INVALID_ELEMENT~;
    if (root.shaped) text::valid(root.text, root.font_size)!;
    if (root.text.len > state.text.len) return CAPACITY~;
    if (state.epoch == ulong::max) return GENERATION_EXHAUSTED~;
    state.epoch++; state.active = true; state.phase = Phase.BUILD;
    state.node_count = 1; state.text_count = 0;
    state.nodes[0] = {};
    copy_description(state, &state.nodes[0], root);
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
    if (state.epoch == frame.epoch) state.active = false;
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
    if (!owner.style.is_container || !valid_element(element)) return INVALID_ELEMENT~;
    if (element.shaped) text::valid(element.text, element.font_size)!;
    for (uint child = owner.first_child; child; child = state.nodes[child - 1].next_sibling)
    {
        if (state.nodes[child - 1].style.key == element.key) return DUPLICATE_KEY~;
    }
    if (state.node_count == LIMIT || owner.path.depth == DEPTH || element.text.len > state.text.len - state.text_count) return CAPACITY~;
    uint index = state.node_count++;
    NodeData* node = &state.nodes[index];
    *node = {};
    copy_description(state, node, element);
    node.path = owner.path;
    node.path.keys[node.path.depth++] = element.key;
    if (owner.last_child) { state.nodes[owner.last_child - 1].next_sibling = index + 1; }
    else { owner.first_child = index + 1; }
    owner.last_child = index + 1;
    return {self, index};
}
fn float bounded(Length length, float value) @private
{
    if (!length.constrained) return value;
    if (value < length.min) return length.min;
    return value > length.max ? length.max : value;
}
fn float? resolve_length(Length length, float intrinsic, float available, bool intrinsic_pass = false) @private
{
    double value = intrinsic;
    if (length.kind == Sizing.PIXELS) value = length.value;
    if (length.kind == Sizing.PERCENT) value = intrinsic_pass ? 0 : (double)length.value * available;
    // Reject overflow even if a max constraint could conceal an invalid calculation.
    if (!math::is_finite(value) || value > (double)math::FLOAT_MAX || value < 0) return INVALID_ELEMENT~;
    return bounded(length, (float)value);
}
fn void? measure(State* state, uint index) @private
{
    NodeData* node = &state.nodes[index];
    double main = 0;
    double cross = 0;
    uint count = 0;
    for (uint child = node.first_child; child; child = state.nodes[child - 1].next_sibling)
    {
        measure(state, child - 1)!;
        NodeData* item = &state.nodes[child - 1];
        float width = resolve_length(item.style.width_size, item.intrinsic_width, 0, true)!;
        float height = resolve_length(item.style.height_size, item.intrinsic_height, 0, true)!;
        main += node.style.is_row ? width : height;
        float item_cross = node.style.is_row ? height : width;
        if (item_cross > cross) cross = item_cross;
        count++;
    }
    if (count > 1) main += (double)(count - 1) * node.style.gap;
    double width = node.style.is_row ? main : cross;
    double height = node.style.is_row ? cross : main;
    double text_width = (double)node.text_length * 6 * node.style.scale;
    double text_height = node.text_length ? (double)7 * node.style.scale : 0;
    if (node.style.shaped)
    {
        node.text_run = state.staging.atlas.prepare((String)state.text[node.text_offset:node.text_length], node.style.font_size)!;
        text_width = node.text_run.width; text_height = node.text_run.height;
    }
    if (text_width > width) width = text_width;
    if (text_height > height) height = text_height;
    width += (double)2 * node.style.padding;
    height += (double)2 * node.style.padding;
    if (!math::is_finite(width) || !math::is_finite(height) || width > (double)math::FLOAT_MAX || height > (double)math::FLOAT_MAX) return INVALID_ELEMENT~;
    node.intrinsic_width = (float)width; node.intrinsic_height = (float)height;
}
fn void? layout_children(State* state, uint index) @private
{
    NodeData* parent = &state.nodes[index];
    ui::Rect area = content_bounds(parent);
    if (!finite_rect(area)) return INVALID_ELEMENT~;
    bool row = parent.style.is_row;
    double available = row ? area.width : area.height;
    double used = 0;
    uint count = 0;
    // Resolve bases first. Fixed items keep their sizes when content overflows.
    for (uint child = parent.first_child; child; child = state.nodes[child - 1].next_sibling)
    {
        NodeData* node = &state.nodes[child - 1];
        float width = resolve_length(node.style.width_size, node.intrinsic_width, area.width)!;
        float height = resolve_length(node.style.height_size, node.intrinsic_height, area.height)!;
        if (parent.style.alignment == Align.STRETCH)
        {
            if (row && node.style.height_size.kind == Sizing.CONTENT) height = bounded(node.style.height_size, area.height);
            if (!row && node.style.width_size.kind == Sizing.CONTENT) width = bounded(node.style.width_size, area.width);
        }
        node.bounds = {.width = width, .height = height};
        used += row ? width : height;
        count++;
    }
    if (count > 1) used += (double)(count - 1) * parent.style.gap;
    double remaining = available > used ? available - used : 0;
    // Freeze max-constrained items and redistribute their unused share.
    bool[LIMIT] frozen;
    for (uint pass = 0; pass < count && remaining > 0; pass++)
    {
        double weights = 0;
        for (uint child = parent.first_child; child; child = state.nodes[child - 1].next_sibling)
        {
            if (!frozen[child - 1]) weights += state.nodes[child - 1].style.grow_weight;
        }
        if (!weights) break;
        double charged = 0;
        bool hit_limit = false;
        for (uint child = parent.first_child; child; child = state.nodes[child - 1].next_sibling)
        {
            NodeData* node = &state.nodes[child - 1];
            if (frozen[child - 1] || !node.style.grow_weight) continue;
            Length size = row ? node.style.width_size : node.style.height_size;
            float prior = row ? node.bounds.width : node.bounds.height;
            double target = prior + remaining * ((double)node.style.grow_weight / weights);
            if (size.constrained && target >= size.max)
            {
                target = size.max; frozen[child - 1] = true; hit_limit = true;
            }
            float next = (float)target;
            if (!math::is_finite(next)) return INVALID_ELEMENT~;
            charged += (double)next - prior;
            if (row) { node.bounds.width = next; }
            else { node.bounds.height = next; }
        }
        remaining = remaining > charged ? remaining - charged : 0;
        if (!hit_limit || charged <= 0) break;
    }
    double extra_gap = 0;
    double offset = 0;
    if (parent.style.justification == Justify.CENTER) offset = remaining / 2;
    if (parent.style.justification == Justify.END) offset = remaining;
    if (parent.style.justification == Justify.SPACE_BETWEEN && count > 1) extra_gap = remaining / (double)(count - 1);
    double cursor = (row ? area.x : area.y) + offset;
    double bottom = area.y;
    for (uint child = parent.first_child; child; child = state.nodes[child - 1].next_sibling)
    {
        NodeData* node = &state.nodes[child - 1];
        double cross_space = row ? (double)area.height - node.bounds.height : (double)area.width - node.bounds.width;
        if (cross_space < 0) cross_space = 0;
        double cross_offset = 0;
        if (parent.style.alignment == Align.CENTER) cross_offset = cross_space / 2;
        if (parent.style.alignment == Align.END) cross_offset = cross_space;
        node.bounds.x = (float)(row ? cursor : area.x + cross_offset);
        node.bounds.y = (float)(row ? area.y + cross_offset : cursor);
        if (!finite_rect(node.bounds)) return INVALID_ELEMENT~;
        node.layout_bounds = node.bounds;
        layout_children(state, child - 1)!;
        double edge = (double)node.bounds.y + node.bounds.height;
        if (edge > bottom) bottom = edge;
        cursor += (row ? node.bounds.width : node.bounds.height) + (double)parent.style.gap + extra_gap;
        if (!math::is_finite(cursor)) return INVALID_ELEMENT~;
    }
    double overflow = bottom - ((double)area.y + area.height);
    if (overflow > (double)math::FLOAT_MAX) return INVALID_ELEMENT~;
    parent.scroll_max = overflow > 0 ? (float)overflow : 0;
}
fn void? Frame.layout(self)
{
    State* state = require_phase(self, Phase.BUILD)!;
    state.staging.reset_text()!;
    measure(state, 0)!;
    layout_children(state, 0)!;
    state.phase = Phase.LAYOUT;
}
fn ui::Rect content_bounds(NodeData* node) @private
{
    float width = node.bounds.width - 2 * node.style.padding;
    float height = node.bounds.height - 2 * node.style.padding;
    return {node.bounds.x + node.style.padding, node.bounds.y + node.style.padding,
            width > 0 ? width : 0, height > 0 ? height : 0};
}
fn void? prepare_regions(State* state, uint index, float shift, ui::Rect inherited, uint scroll_parent) @private
{
    NodeData* node = &state.nodes[index];
    node.bounds = node.layout_bounds;
    node.bounds.y -= shift;
    if (!finite_rect(node.bounds)) return INVALID_ELEMENT~;
    node.clip_bounds = node.style.clips ? inherited.intersection(node.bounds)! : inherited;
    ui::Rect hit = node.bounds.intersection(node.clip_bounds)!;
    if (node.style.action && !node.style.disabled && hit.width && hit.height)
    {
        state.candidate_hits[state.candidate_hit_count++] = {node.id, hit, node.style.action};
        if (node.style.accepts_focus) state.candidate_focus[state.candidate_focus_count++] = {node.id, hit, node.style.action};
    }
    ui::Rect child_clip = node.clip_bounds;
    float child_shift = shift;
    if (node.style.scrolls)
    {
        child_clip = child_clip.intersection(content_bounds(node))!;
        state.candidate_scroll_regions[state.candidate_scroll_count++] = {node.id, child_clip, scroll_parent};
        scroll_parent = state.candidate_scroll_count;
        child_shift += state.candidate[node.id.slot - 1].offset;
        if (!math::is_finite(child_shift)) return INVALID_ELEMENT~;
    }
    for (uint child = node.first_child; child; child = state.nodes[child - 1].next_sibling)
    {
        prepare_regions(state, child - 1, child_shift, child_clip, scroll_parent)!;
    }
}
fn void? Frame.prepaint(self)
{
    State* state = require_phase(self, Phase.LAYOUT)!;
    bool[LIMIT] retained;
    state.candidate = state.slots;
    for (uint n = 0; n < state.node_count; n++)
    {
        NodeData* node = &state.nodes[n];
        node.id = {};
        foreach (index, slot : state.slots)
        {
            if (slot.alive && path_equals(slot.path, node.path))
            {
                retained[index] = true;
                node.id = {self.tree.identity, slot.generation, (uint)index + 1};
                break;
            }
        }
    }
    foreach (index, &slot : state.candidate) if (!retained[index]) slot.alive = false;
    for (uint n = 0; n < state.node_count; n++)
    {
        NodeData* node = &state.nodes[n];
        if (node.id.slot) continue;
        bool assigned = false;
        foreach (index, &slot : state.candidate)
        {
            if (slot.alive || state.issued[index] == ulong::max) continue;
            *slot = { .path = node.path, .generation = ++state.issued[index], .alive = true };
            node.id = {self.tree.identity, slot.generation, (uint)index + 1};
            assigned = true;
            break;
        }
        if (!assigned) return CAPACITY~;
    }
    for (uint n = 0; n < state.node_count; n++)
    {
        NodeData* node = &state.nodes[n];
        Slot* slot = &state.candidate[node.id.slot - 1];
        slot.scrollable = node.style.scrolls;
        slot.scroll_max = slot.scrollable ? node.scroll_max : 0;
        if (slot.offset > slot.scroll_max) slot.offset = slot.scroll_max;
        if (!slot.scrollable) slot.offset = 0;
    }
    state.candidate_hit_count = 0;
    state.candidate_scroll_count = 0;
    state.candidate_focus_count = 0;
    prepare_regions(state, 0, 0, state.nodes[0].layout_bounds, 0)!;
    state.phase = Phase.PREPAINT;
}
fn Hit hit_at(Hit[] hits, float x, float y) @private
{
    for (sz i = hits.len; i > 0; i--) if (hits[i - 1].bounds.contains(x, y)) return hits[i - 1];
    return {};
}
fn void? paint_node(State* state, uint index, ElementId hovered) @private
{
    NodeData* node = &state.nodes[index];
    if (!node.clip_bounds.width || !node.clip_bounds.height) return;
    state.staging.@clip(node.clip_bounds)
    {
        if (node.style.has_background)
        {
            ui::Color color = node.style.background;
            if (node.id.equals(hovered))
            {
                if (node.style.has_hover) color = node.style.hover;
                if (node.style.has_pressed && state.pointer.down && node.id.equals(state.armed) && node.style.action == state.armed_action) color = node.style.pressed;
            }
            state.staging.quad(node.bounds, color)!;
        }
        if (node.text_length)
        {
            float x = node.bounds.x + node.style.padding;
            float height = node.style.shaped ? node.text_run.height : 7 * node.style.scale;
            float width = node.style.shaped ? node.text_run.width : (float)node.text_length * 6 * node.style.scale;
            float y = node.bounds.y + (node.bounds.height - height) / 2;
            if (!math::is_finite(x) || !math::is_finite(y) || !math::is_finite(x + width)) return INVALID_ELEMENT~;
            if (node.style.shaped) { state.staging.shaped_run(node.text_run, x, y, node.style.foreground)!; }
            else { state.staging.text((String)state.text[node.text_offset:node.text_length], x, y, node.style.scale, node.style.foreground)!; }
        }
        for (uint child = node.first_child; child; child = state.nodes[child - 1].next_sibling) paint_node(state, child - 1, hovered)!;
        paint_focus(state, node)!;
    }!;
}
fn void? Frame.paint(self)
{
    State* state = require_phase(self, Phase.PREPAINT)!;
    state.staging.reset();
    Hit hovered = hit_at(state.candidate_hits[:state.candidate_hit_count], state.pointer.x, state.pointer.y);
    paint_node(state, 0, hovered.id)!;
    state.phase = Phase.PAINTED;
}
fn Slot*? resolve(Tree* tree, ElementId id) @private
{
    State* state = validate_tree(tree)!;
    if (id.tree != tree.identity || !id.slot || id.slot > LIMIT) return STALE_ELEMENT~;
    Slot* slot = &state.slots[id.slot - 1];
    if (!slot.alive || slot.generation != id.generation) return STALE_ELEMENT~;
    return slot;
}
fn void? Frame.commit(self)
{
    State* state = require_phase(self, Phase.PAINTED)!;
    foreach (index, slot : state.candidate)
    {
        if (slot.alive && slot.generation == state.slots[index].generation && slot.offset != state.slots[index].offset)
        {
            state.armed = {}; state.armed_action = (ui::Action)0;
            state.key_arm = {};
        }
    }
    state.slots = state.candidate;
    state.hits = state.candidate_hits; state.hit_count = state.candidate_hit_count;
    state.scroll_regions = state.candidate_scroll_regions; state.scroll_count = state.candidate_scroll_count;
    state.focus_entries = state.candidate_focus; state.focus_count = state.candidate_focus_count;
    FocusEntry focused = focus_entry(state.focus_entries[:state.focus_count], state.focused);
    if (!focused.action) { state.focused = {}; state.key_arm = {}; }
    if (state.key_arm.action && (state.key_arm.action != focused.action || !state.key_arm.id.equals(state.focused))) state.key_arm = {};
    ui::Scene* prior = state.scene; state.scene = state.staging; state.staging = prior;
    state.active = false;
    state.layout_dirty = false;
    bool eligible = false;
    foreach (hit : state.hits[:state.hit_count])
    {
        if (hit.id.equals(state.armed) && hit.action == state.armed_action) { eligible = true; break; }
    }
    if (!eligible) { state.armed = {}; state.armed_action = (ui::Action)0; }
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
    Path path = {.depth = (uint)keys.len};
    foreach (index, key : keys) path.keys[index] = key;
    foreach (index, slot : state.slots)
    {
        if (slot.alive && path_equals(slot.path, path)) return {self.identity, slot.generation, (uint)index + 1};
    }
    return STALE_ELEMENT~;
}
fn ulong? Tree.activations(&self, ElementId id) => resolve(self, id)!.activations;
fn char[]? Tree.text_pixels(&self) => validate_tree(self)!.scene.atlas.data();
fn Hit? Tree.hit(&self, float x, float y)
{
    State* state = validate_tree(self)!;
    if (state.layout_dirty) return STALE_LAYOUT~;
    if (!math::is_finite(x) || !math::is_finite(y)) return INVALID_ELEMENT~;
    return hit_at(state.hits[:state.hit_count], x, y);
}
fn ui::Action? Tree.pointer(&self, Pointer pointer)
{
    State* state = validate_tree(self)!;
    if (state.active) return FRAME_BUSY~;
    if (!math::is_finite(pointer.x) || !math::is_finite(pointer.y)) return INVALID_ELEMENT~;
    if (pointer.x != state.pointer.x || pointer.y != state.pointer.y || pointer.down != state.pointer.down || pointer.pressed || pointer.released || pointer.cancelled) self.app.invalidate()!;
    state.pointer = pointer;
    if (state.layout_dirty) return (ui::Action)0;
    if (!state.window_active) return (ui::Action)0;
    if (pointer.cancelled || (!pointer.down && !pointer.released))
    {
        state.armed = {}; state.armed_action = (ui::Action)0;
    }
    Hit hit = hit_at(state.hits[:state.hit_count], pointer.x, pointer.y);
    if (pointer.pressed && !pointer.cancelled)
    {
        state.key_arm = {};
        FocusEntry focus = focus_entry(state.focus_entries[:state.focus_count], hit.id);
        self.focus(focus.id)!;
        state.pointer = pointer;
        state.armed = hit.id; state.armed_action = hit.action;
    }
    ui::Action action = (ui::Action)0;
    if (pointer.released)
    {
        ElementId armed = state.armed;
        ui::Action armed_action = state.armed_action;
        state.armed = {}; state.armed_action = (ui::Action)0;
        if (hit.action && hit.id.equals(armed) && hit.action == armed_action)
        {
            Slot* slot = resolve(self, armed)!;
            if (slot.activations == ulong::max) return GENERATION_EXHAUSTED~;
            slot.activations++;
            action = hit.action;
        }
    }
    return action;
}
fn ScrollInfo? Tree.scroll_info(&self, ElementId id)
{
    Slot* slot = resolve(self, id)!;
    if (!slot.scrollable) return NOT_SCROLLABLE~;
    return {slot.offset, slot.scroll_max};
}
// Positive pixels move content up. Unconsumed distance bubbles to scroll ancestors.
fn ScrollResult? Tree.scroll(&self, float x, float y, float delta)
{
    State* state = validate_tree(self)!;
    if (state.active) return FRAME_BUSY~;
    if (!math::is_finite(x) || !math::is_finite(y) || !math::is_finite(delta)) return INVALID_ELEMENT~;
    if (state.layout_dirty) return STALE_LAYOUT~;
    uint target = 0;
    for (uint i = state.scroll_count; i > 0; i--)
    {
        if (state.scroll_regions[i - 1].bounds.contains(x, y)) { target = i; break; }
    }
    double remaining = delta;
    double consumed = 0;
    while (target && remaining)
    {
        ScrollRegion region = state.scroll_regions[target - 1];
        Slot* slot = resolve(self, region.id)!;
        double offset = (double)slot.offset + remaining;
        if (offset < 0) offset = 0;
        if (offset > slot.scroll_max) offset = slot.scroll_max;
        float next = (float)offset;
        double moved = (double)next - (double)slot.offset;
        slot.offset = next;
        // Float storage can round a small step up by an ULP. Charge at most the
        // supplied input distance so the residual cannot reverse direction.
        if ((remaining > 0 && moved > remaining) || (remaining < 0 && moved < remaining)) moved = remaining;
        consumed += moved; remaining -= moved;
        target = region.parent;
    }
    if (consumed)
    {
        state.layout_dirty = true;
        state.armed = {}; state.armed_action = (ui::Action)0;
        self.app.invalidate()!;
        state.key_arm = {};
    }
    return {(float)consumed, (float)remaining};
}
// Borrowed output is valid until the next successful frame commit or tree close.
fn gpu::Quad[]? Tree.quads(&self) => validate_tree(self)!.scene.paint();
