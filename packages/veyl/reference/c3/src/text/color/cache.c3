module text;
import platform, std::math;
struct ColorCache @private
{
    ColorText text; ParagraphPlan plan; TextRuns styles; LineOptions options; Font empty_font;
    sz offset,length; float size; uint max_lines,palette;
    float width; TextAlignment alignment; bool wrap;
}
struct ColorStorage @private
{
    Atlas* anchor; ulong identity,epoch; ColorCache[8] entries; uint count;
}
ulong next_color_identity=1;
fn void? color_atlas_ok(Atlas* atlas) @private
{
    if (atlas.thread!=platform::thread_id()) return WRONG_THREAD~;
    if (!atlas.colors.anchor)
    {
        if (atlas.colors.identity || atlas.colors.epoch || atlas.colors.count) return INVALID_TEXT~;
        return;
    }
    if (atlas.colors.anchor!=atlas) return COLOR_ATLAS_MOVED~;
    if (!atlas.colors.identity || !atlas.colors.epoch || atlas.colors.count>atlas.colors.entries.len) return INVALID_TEXT~;
}
fn void? color_reset(Atlas* atlas) @private
{
    if (!atlas.colors.anchor) return;
    color_atlas_ok(atlas)!;
    if (atlas.colors.epoch==ulong::max) return COLOR_IDENTITY_EXHAUSTED~;
    atlas.colors.epoch++; atlas.colors.count=0;
}
fn ColorRun color_handle(Atlas* atlas,uint index) @private
{
    ColorText* line=&atlas.colors.entries[index].text;
    return {atlas.colors.identity,atlas.colors.epoch,index,line.width,line.height};
}
fn ColorCache*? color_resolve(Atlas* atlas,ColorRun run) @private
{
    color_atlas_ok(atlas)!;
    if (!atlas.colors.anchor || run.atlas!=atlas.colors.identity || run.epoch!=atlas.colors.epoch || run.index>=atlas.colors.count) return STALE_COLOR_RUN~;
    ColorCache* entry=&atlas.colors.entries[run.index];
    if (!math::is_finite(run.width) || !math::is_finite(run.height) || run.width!=entry.text.width || run.height!=entry.text.height) return STALE_COLOR_RUN~;
    return entry;
}
fn ColorText? Atlas.color_snapshot(&self,ColorRun run) => color_resolve(self,run)!.text;
fn ParagraphPlan? Atlas.color_plan(&self,ColorRun run) => color_resolve(self,run)!.plan;
