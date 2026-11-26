// Selected SVG arc semantics delegate to the exact pinned Lyon WithSvg builder,
// as GPUI path_builder.rs does (Zed Industries, Apache-2.0).
module ui::path;
fn void? Builder.arc_to(&self,Point radii,float rotation_degrees,bool large_arc,bool sweep,Point to)
{
    // Radii are allowed negative: pinned Lyon takes their absolute values.
    // Tiny/zero radii and coincident endpoints delegate to line_to, including
    // Lyon's degenerate stroke/cap behavior. Angles are authored degrees.
    push(self,{.verb=Verb.ARC,.a=to,.b=radii,.c={rotation_degrees,(large_arc?1.0f:0)+(sweep?2.0f:0)}})!;
}
fn void? Builder.relative_arc_to(&self,Point radii,float rotation_degrees,bool large_arc,bool sweep,Point offset)
{
    if(!self.active || !self.count || self.count>COMMAND_LIMIT || !point_valid(offset))return INVALID_PATH~;
    Point current=self.commands[self.count-1].a;
    self.arc_to(radii,rotation_degrees,large_arc,sweep,{current.x+offset.x,current.y+offset.y})!;
}
