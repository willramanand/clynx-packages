module ui::elements;
import text, ui, input, std::math;
excuse { NOT_EDITABLE }
fn text::TextAlignment wrapped_alignment(TextAlign alignment) @private
{
    switch (alignment)
    {
        case TextAlign.CENTER: return text::TextAlignment.CENTER;
        case TextAlign.END: return text::TextAlignment.END;
        default: return text::TextAlignment.START;
    }
}
fn float text_origin_x(State* state, NodeData* node) @private =>
    node.bounds.x + node.style.padding - state.candidate[node.id.slot - 1].text_scroll;
fn void? update_text_scroll(State* state, NodeData* node) @private
{
    Slot* slot = &state.candidate[node.id.slot - 1];
    if (!node.style.editable) { slot.text_scroll = 0; return; }
    ui::Rect area = content_bounds(node);
    float limit = node.text_run.width + 1 - area.width;
    if (limit < 0) limit = 0;
    if (slot.text_scroll > limit) slot.text_scroll = limit;
    if (state.window_active && !node.style.disabled && node.id.equals(candidate_focus_target(state)))
    {
        String value = (String)state.text[node.text_offset:node.text_length];
        text::Caret caret = state.staging.atlas.caret(value, node.style.font_size, node.style.selection.caret,node.style.font_face,node.style.text_options)!;
        if (caret.x < slot.text_scroll) slot.text_scroll = caret.x;
        if (caret.x > slot.text_scroll + area.width - 1) slot.text_scroll = caret.x - area.width + 1;
        if (slot.text_scroll < 0) slot.text_scroll = 0;
        if (slot.text_scroll > limit) slot.text_scroll = limit;
    }
}
fn void? paint_text(State* state, NodeData* node) @private
{
    if (!node.text_length && !node.style.editable) return;
    String value = (String)state.text[node.text_offset:node.text_length];
    float x = node.style.wrap_text || node.style.hard_text || responsive_text(node.style) ? content_bounds(node).x : node.bounds.x + node.style.padding;
    float height = node.style.shaped ? node.text_run.height : 7 * node.style.scale;
    float width = node.style.shaped ? node.text_run.width : (float)node.text_length * 6 * node.style.scale;
    float y = node.bounds.y + (node.bounds.height - height) / 2;
    if (!node.style.editable && !node.style.wrap_text && !node.style.hard_text && !responsive_text(node.style))
    {
        double space = (double)content_bounds(node).width - width;
        if (space > 0)
        {
            if (node.style.text_alignment == TextAlign.CENTER) x = (float)((double)x + space / 2);
            if (node.style.text_alignment == TextAlign.END) x = (float)((double)x + space);
        }
    }
    if (!math::is_finite(x) || !math::is_finite(y) || !math::is_finite(x + width)) return INVALID_ELEMENT~;
    if (!node.style.editable)
    {
        if(node.style.shaped && glyph_text(state))
        {
            if(limited_text(node.style))
            {
                state.staging.@clip(node.clip_bounds.intersection(content_bounds(node))!)
                {paint_service_glyphs(state,node,x,y)!;}!;
            }
            else {paint_service_glyphs(state,node,x,y)!;}
            return;
        }
        if (limited_text(node.style))
        {
            state.staging.@clip(node.clip_bounds.intersection(content_bounds(node))!)
            {
                if (node.style.colored_text) { state.staging.color_run(node.color_run,x,y)!; }
                else if (node.style.rich) { state.staging.styled_run(node.styled_line,x,y)!; }
                else { state.staging.shaped_run(node.text_run,x,y,node.style.foreground)!; }
            }!;
            return;
        }
        if (node.style.colored_text) { state.staging.color_run(node.color_run,x,y)!; }
        else if (node.style.rich) { state.staging.styled_run(node.styled_line,x,y)!; }
        else if (node.style.shaped) { state.staging.shaped_run(node.text_run, x, y, node.style.foreground)!; }
        else { state.staging.text(value, x, y, node.style.scale, node.style.foreground)!; }
        return;
    }
    x = text_origin_x(state, node);
    bool active = state.window_active && !node.style.disabled && node.id.equals(candidate_focus_target(state));
    state.staging.@clip(node.clip_bounds.intersection(content_bounds(node))!)
    {
        if (active && node.style.selection.anchor != node.style.selection.caret)
        {
            uint start = node.style.selection.anchor < node.style.selection.caret ? node.style.selection.anchor : node.style.selection.caret;
            uint end = node.style.selection.anchor > node.style.selection.caret ? node.style.selection.anchor : node.style.selection.caret;
            text::Regions regions = state.staging.atlas.selection_regions(value, node.style.font_size, start, end,node.style.font_face,node.style.text_options)!;
            foreach (region : regions.storage[:regions.count]) state.staging.quad({x + region.x, y + region.y, region.width, region.height}, ui::rgb(0x355a88))!;
        }
        if (node.text_length)
        {
            if(glyph_text(state)){paint_service_glyphs(state,node,x,y)!;}
            else
            {
            ui::Rect area = content_bounds(node);
            uint start = (uint)math::floor(state.candidate[node.id.slot - 1].text_scroll);
            float end = (float)start + area.width + 1;
            while ((float)start < end && (float)start <= node.text_run.width)
            {
                float remaining = end - (float)start;
                uint requested = remaining > text::WIDTH ? text::WIDTH : (uint)math::ceil(remaining);
                text::Run tile = state.text_bound ? service_line_region(state,node,start,requested)! : state.staging.atlas.prepare_region(value, node.style.font_size, start, requested,node.style.font_face,node.style.text_options)!;
                state.staging.@clip({x + (float)start, area.y, (float)tile.span, area.height})
                {
                    state.staging.shaped_run(tile, x, y, node.style.foreground)!;
                }!;
                start += tile.span;
            }
            }
        }
        if (active && node.style.composing && node.style.marked_range.start != node.style.marked_range.end)
        {
            text::Regions marked = state.staging.atlas.selection_regions(value, node.style.font_size,
                node.style.marked_range.start, node.style.marked_range.end,node.style.font_face,node.style.text_options)!;
            foreach (region : marked.storage[:marked.count])
            {
                if (region.height > 0) state.staging.quad({x + region.x, y + region.y + region.height - 1, region.width, 1}, node.style.foreground)!;
            }
        }
        if (active)
        {
            text::Caret caret = state.staging.atlas.caret(value, node.style.font_size, node.style.selection.caret,node.style.font_face,node.style.text_options)!;
            ui::Rect area = content_bounds(node);
            float point = x + caret.x;
            float stroke = point - 0.5f;
            if (area.width >= 1 && point >= area.x && point <= area.x + area.width)
            {
                if (stroke < area.x) stroke = area.x;
                if (stroke + 1 > area.x + area.width) stroke = area.x + area.width - 1;
            }
            state.staging.quad({stroke, y + caret.y, 1, caret.height}, node.style.foreground)!;
        }
    }!;
}
fn ui::Action? Tree.edit_action(&self)
{
    State* state = validate_tree(self)!;
    if (state.active) return FRAME_BUSY~;
    if (state.layout_dirty || !state.window_active) return (ui::Action)0;
    FocusEntry focused = focus_entry(state.focus_entries[:state.focus_count], state.focused);
    return focused.editable ? focused.action : (ui::Action)0;
}
fn text::TextHit? Tree.text_hit(&self, ElementId id, float x, float y)
{
    State* state = validate_tree(self)!;
    if (state.active) return FRAME_BUSY~;
    if (state.layout_dirty) return STALE_LAYOUT~;
    (void)resolve(self, id)!;
    foreach (field : state.fields[:state.field_count])
    {
        if (!field.id.equals(id)) continue;
        String value = (String)state.committed_text[field.offset:field.length];
        text::TextHit hit = state.scene.atlas.hit_text(value, field.font_size, x - field.x, y - field.y,field.font,field.options)!;
        hit.inside = hit.inside && field.clip.contains(x, y);
        return hit;
    }
    return NOT_EDITABLE~;
}
// Borrowed until the next successful commit/close, like the scene quad slice.
fn String? Tree.text_value(&self, ElementId id)
{
    State* state = validate_tree(self)!;
    if (state.active) return FRAME_BUSY~;
    if (state.layout_dirty) return STALE_LAYOUT~;
    (void)resolve(self, id)!;
    foreach (field : state.fields[:state.field_count])
    {
        if (field.id.equals(id)) return (String)state.committed_text[field.offset:field.length];
    }
    return NOT_EDITABLE~;
}
fn bool? Tree.pointer_down(&self)
{
    State* state = validate_tree(self)!;
    if (state.active) return FRAME_BUSY~;
    return state.pointer.down && state.window_active && !state.layout_dirty;
}
// Copied committed display geometry; no pointer into a layout or native object.
fn ui::Rect? Tree.text_caret(&self, ElementId id)
{
    State* state = validate_tree(self)!;
    if (state.active) return FRAME_BUSY~;
    if (state.layout_dirty) return STALE_LAYOUT~;
    (void)resolve(self, id)!;
    foreach (field : state.fields[:state.field_count])
    {
        if (!field.id.equals(id)) continue;
        String value = (String)state.committed_text[field.offset:field.length];
        text::Caret caret = state.scene.atlas.caret(value, field.font_size, field.caret,field.font,field.options)!;
        float x = field.x + caret.x - 0.5f;
        if (field.clip.width >= 1)
        {
            if (x < field.clip.x) x = field.clip.x;
            if (x + 1 > field.clip.x + field.clip.width) x = field.clip.x + field.clip.width - 1;
        }
        return ((ui::Rect){x, field.y + caret.y, 1, caret.height}).intersection(field.clip);
    }
    return NOT_EDITABLE~;
}
fn input::TextInput? Tree.text_input(&self, bool composing = false)
{
    if (!self.edit_action()!) return {};
    ElementId id = self.focused()!;
    ui::Rect caret = self.text_caret(id)!;
    float scale=self.scale()!;
    caret.x*=scale; caret.y*=scale; caret.width*=scale; caret.height*=scale;
    if (!caret.width || !caret.height) return {};
    input::TextInput result = {{id.tree, id.generation, id.slot}, caret.x, caret.y, caret.width, caret.height, composing};
    if (!result.valid()) return INVALID_ELEMENT~;
    return result;
}
