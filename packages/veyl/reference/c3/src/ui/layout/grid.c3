// Copied grid descriptions. Equal-repeat/placement mapping follows pinned GPUI
// taffy.rs; richer track sizing and auto-flow map directly to pinned Taffy0.15.
// No strings, borrowed slices or resource owners are stored in these values.
// Absolute values are logical pixels/rem before Engine.compute applies its
// explicit LayoutOptions; percentages are fractions, so 0.25 means one quarter.
module ui::layout;
const GRID_TRACK_LIMIT=16;
enum GridBreadthKind : uint { AUTO, MIN_CONTENT, MAX_CONTENT, PIXELS, PERCENT, REM, FRACTION, FIT_PIXELS, FIT_PERCENT, FIT_REM }
enum GridFlow : uint { ROW, COLUMN, ROW_DENSE, COLUMN_DENSE }
struct GridBreadth { GridBreadthKind kind; float value; }
struct GridTrack { GridBreadth min,max; }
struct GridTracks { GridTrack[GRID_TRACK_LIMIT] entries; uint count; }
struct GridOptions { GridTracks columns,rows,auto_columns,auto_rows; GridFlow flow; bool enabled; }
fn GridBreadth breadth_pixels(float value) => {GridBreadthKind.PIXELS,value};
fn GridBreadth breadth_percent(float value) => {GridBreadthKind.PERCENT,value};
fn GridBreadth breadth_rem(float value) => {GridBreadthKind.REM,value};
fn GridBreadth breadth_fr(float value) => {GridBreadthKind.FRACTION,value};
fn GridBreadth breadth_auto() => {};
fn GridBreadth breadth_min_content() => {.kind=GridBreadthKind.MIN_CONTENT};
fn GridBreadth breadth_max_content() => {.kind=GridBreadthKind.MAX_CONTENT};
fn GridTrack track_pixels(float value) => {breadth_pixels(value),breadth_pixels(value)};
fn GridTrack track_percent(float value) => {breadth_percent(value),breadth_percent(value)};
fn GridTrack track_rem(float value) => {breadth_rem(value),breadth_rem(value)};
fn GridTrack track_fr(float value=1) => {breadth_pixels(0),breadth_fr(value)};
fn GridTrack track_auto() => {};
fn GridTrack track_min_content() => {breadth_min_content(),breadth_min_content()};
fn GridTrack track_max_content() => {breadth_max_content(),breadth_max_content()};
fn GridTrack track_minmax(GridBreadth min,GridBreadth max) => {min,max};
fn GridTrack? track_fit(Metric limit)
{ limit.validate()!;return {breadth_auto(),{limit.kind==MetricKind.REM ? GridBreadthKind.FIT_REM : (limit.kind==MetricKind.PERCENT ? GridBreadthKind.FIT_PERCENT : GridBreadthKind.FIT_PIXELS),limit.value}}; }
fn void? GridBreadth.validate(self,bool minimum=false)
{
    if ((uint)self.kind>(uint)GridBreadthKind.FIT_REM || !nonnegative(self.value) ||
        ((uint)self.kind<=2 && self.value!=0) || (minimum && (uint)self.kind>=6)) return INVALID_STYLE~;
}
fn void? GridTrack.validate(self) { self.min.validate(true)!;self.max.validate()!; }
fn void? GridTracks.validate(self)
{ if(self.count>GRID_TRACK_LIMIT)return INVALID_STYLE~;for(uint i=0;i<self.count;i++)self.entries[i].validate()!; }
fn void? GridOptions.validate(self)
{
    self.columns.validate()!;self.rows.validate()!;self.auto_columns.validate()!;self.auto_rows.validate()!;
    if((uint)self.flow>(uint)GridFlow.COLUMN_DENSE)return INVALID_STYLE~;
}
// Capacity is checked before copying. The caller can immediately reuse its slice.
fn GridTracks? grid_tracks(GridTrack[] source)
{
    if(source.len>GRID_TRACK_LIMIT)return INVALID_STYLE~;
    GridTracks result;foreach(index,entry:source){entry.validate()!;result.entries[index]=entry;}
    result.count=(uint)source.len;return result;
}
fn GridTracks? grid_repeat(uint count,GridTrack track=track_fr())
{
    if(count>GRID_TRACK_LIMIT)return INVALID_STYLE~;track.validate()!;
    GridTracks result;result.count=count;for(uint i=0;i<count;i++)result.entries[i]=track;return result;
}
fn GridBreadth? device_grid_breadth(GridBreadth value,LayoutOptions options) @private
{
    if(value.kind==GridBreadthKind.REM || value.kind==GridBreadthKind.FIT_REM)
    { value.value=rem_length(value.value,options)!;value.kind=value.kind==GridBreadthKind.REM ? GridBreadthKind.PIXELS : GridBreadthKind.FIT_PIXELS; }
    if(value.kind==GridBreadthKind.PIXELS || value.kind==GridBreadthKind.FIT_PIXELS)value.value=device_length(value.value,options)!;
    return value;
}
fn GridTracks? device_grid_tracks(GridTracks value,LayoutOptions options) @private
{
    for(uint i=0;i<value.count;i++)
    {value.entries[i].min=device_grid_breadth(value.entries[i].min,options)!;value.entries[i].max=device_grid_breadth(value.entries[i].max,options)!;}
    return value;
}
