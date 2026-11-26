// Mechanical selected GPUI anchored.rs fitting rules; copied C3 validation.
module ui::anchored;
import ui,std::math;
fn float side(Anchor anchor,bool vertical) @private
{
    switch (anchor)
    {
        case TOP_LEFT: return 0;
        case TOP_RIGHT: return vertical ? 0 : 1;
        case BOTTOM_LEFT: return vertical ? 1 : 0;
        case BOTTOM_RIGHT: return 1;
        case TOP_CENTER: return vertical ? 0 : 0.5f;
        case BOTTOM_CENTER: return vertical ? 1 : 0.5f;
        case LEFT_CENTER: return vertical ? 0.5f : 0;
        case RIGHT_CENTER: return vertical ? 0.5f : 1;
    }
}
fn Anchor flip(Anchor anchor,bool vertical) @private
{
    float x=side(anchor,false); float y=side(anchor,true);
    if (vertical) { y=1-y; } else { x=1-x; }
    for (uint i=0;i<8;i++) { Anchor value=bitcast(i,Anchor); if (side(value,false)==x && side(value,true)==y) return value; }
    unreachable();
}
fn Point corner(ui::Rect bounds,Anchor anchor) @private => {bounds.x+bounds.width*side(anchor,false),bounds.y+bounds.height*side(anchor,true)};
fn ui::Rect from_anchor(Point point,Anchor anchor,float width,float height) @private => {point.x-width*side(anchor,false),point.y-height*side(anchor,true),width,height};
fn ui::Rect desired(Options options,ui::Rect natural,Anchor anchor,Anchor target,Point offset,Point* origin) @private
{
    Point point=options.placement==Placement.AT ? options.point : (options.placement==Placement.ATTACHED ? corner(options.target,target) : (options.position_mode==Position.WINDOW ? (Point){natural.x,natural.y} : (Point){}));
    *origin=point;
    if (options.position_mode==Position.LOCAL) { point.x+=natural.x; point.y+=natural.y; }
    point.x+=offset.x; point.y+=offset.y;
    return from_anchor(point,anchor,natural.width,natural.height);
}
fn float overflow(ui::Rect bounds,ui::Rect visible,bool vertical) @private
{
    return vertical ? math::max(visible.y-bounds.y,0.0f)+math::max(bounds.y+bounds.height-visible.y-visible.height,0.0f) : math::max(visible.x-bounds.x,0.0f)+math::max(bounds.x+bounds.width-visible.x-visible.width,0.0f);
}
fn Result? fit(Options options,ui::Rect natural,ui::Rect viewport)
{
    options.validate()!;
    if (!bounds_valid(natural) || !bounds_valid(viewport) || 2*options.client_inset>math::min(viewport.width,viewport.height)) return INVALID_ANCHOR~;
    Anchor anchor=options.anchor; Anchor target=options.target_corner; Point offset=options.offset; Point origin;
    ui::Rect result=desired(options,natural,anchor,target,offset,&origin);
    bool flipped_x=false; bool flipped_y=false;
    if (options.placement==Placement.ATTACHED)
    {
        ui::Rect visible={viewport.x+options.client_inset,viewport.y+options.client_inset,viewport.width-2*options.client_inset,viewport.height-2*options.client_inset};
        for (uint axis=0;axis<2;axis++)
        {
            bool vertical=axis==1; float target_side=side(target,vertical);
            float excess=overflow(result,visible,vertical);
            if (target_side==0.5f || side(anchor,vertical)!=1-target_side || !excess) continue;
            Anchor other_target=flip(target,vertical); Anchor other_anchor=flip(anchor,vertical); Point other_offset=offset;
            if (vertical) { other_offset.y=-other_offset.y; } else { other_offset.x=-other_offset.x; }
            Point ignored; ui::Rect other=desired(options,natural,other_anchor,other_target,other_offset,&ignored);
            if (overflow(other,visible,vertical)<excess)
            { anchor=other_anchor; target=other_target; offset=other_offset; result=other; if (vertical) { flipped_y=true; } else { flipped_x=true; } }
        }
    }
    else if (options.fit_mode==Fit.SWITCH_ANCHOR)
    {
        for (uint axis=0;axis<2;axis++)
        {
            bool vertical=axis==1;
            if (!overflow(result,viewport,vertical)) continue;
            // Pinned source recomputes from its returned raw anchor origin here:
            // explicit offset/local-origin terms are not reapplied on a switch.
            Anchor other_anchor=flip(anchor,vertical); ui::Rect other=from_anchor(origin,other_anchor,natural.width,natural.height);
            if (!overflow(other,viewport,vertical))
            { anchor=other_anchor; result=other; if (vertical) { flipped_y=true; } else { flipped_x=true; } }
        }
    }
    Edges edges=options.fit_mode==Fit.SNAP_WITH_MARGIN ? options.margin : (Edges){};
    edges.left+=options.client_inset; edges.top+=options.client_inset; edges.right+=options.client_inset; edges.bottom+=options.client_inset;
    if (result.x+result.width>viewport.x+viewport.width) result.x-=result.x+result.width-viewport.x-viewport.width+edges.right;
    if (result.x<viewport.x) result.x=viewport.x+edges.left;
    if (result.y+result.height>viewport.y+viewport.height) result.y-=result.y+result.height-viewport.y-viewport.height+edges.bottom;
    if (result.y<viewport.y) result.y=viewport.y+edges.top;
    if (!bounds_valid(result)) return INVALID_ANCHOR~;
    Point translation={math::round(result.x-natural.x),math::round(result.y-natural.y)};
    result.x=natural.x+translation.x; result.y=natural.y+translation.y;
    if (!bounds_valid(result)) return INVALID_ANCHOR~;
    return {result,translation,anchor,target,flipped_x,flipped_y};
}
