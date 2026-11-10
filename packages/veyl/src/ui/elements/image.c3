module ui::elements;
import ui, std::math;
fn void? paint_image(State* state, NodeData* node) @private
{
    if (!node.style.has_image) return;
    ui::Rect area = content_bounds(node);
    if (!area.width || !area.height) return;
    ui::Rect bounds = area;
    if (node.style.image_fit != ImageFit.STRETCH)
    {
        double horizontal = (double)area.width / node.image_run.width;
        double vertical = (double)area.height / node.image_run.height;
        double scale = node.style.image_fit == ImageFit.CONTAIN ? (horizontal < vertical ? horizontal : vertical) :
            (horizontal > vertical ? horizontal : vertical);
        double width = node.image_run.width * scale;
        double height = node.image_run.height * scale;
        if (!math::is_finite(width) || !math::is_finite(height) || width > (double)math::FLOAT_MAX || height > (double)math::FLOAT_MAX) return INVALID_ELEMENT~;
        bounds = {(float)((double)area.x + ((double)area.width - width) / 2),
            (float)((double)area.y + ((double)area.height - height) / 2), (float)width, (float)height};
    }
    state.staging.@clip(area) { state.staging.sprite_run(node.image_run, bounds, node.style.image_tint)!; }!;
}
