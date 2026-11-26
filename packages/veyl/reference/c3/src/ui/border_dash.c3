// Selected dash-space fitting/perimeter rules adapted from pinned GPUI Windows
// shaders.hlsl. Copyright Zed Industries, Apache-2.0; see port-map.md.
module ui;
import std::math;
enum BorderStyle : uint { SOLID, DASHED }
fn bool BorderStyle.valid(self) => self>=BorderStyle.SOLID && self<=BorderStyle.DASHED;
fn float corner_velocity(float first,float second) @private
    => first == 0 ? second : second == 0 ? first : math::min(first,second);
fn float dash_alpha(float phase,float period,float length,float velocity) @private
{
    if (velocity<=0 || period<=0) return 1;
    float value=phase+period/2-length/2;
    float centered=value-math::trunc(value/period)*period-period/2;
    return math::clamp(0.5f-(math::abs(centered)-length/2)/velocity,0.0f,1.0f);
}
fn float dashed_coverage(BorderWidths widths,Rect original,Corners radii,float x,float y) @private
{
    float px=x-original.x; float py=y-original.y;
    float dx=px-original.width/2; float dy=py-original.height/2;
    float radius=radii.pick(dx,dy);
    float cx=math::abs(dx)-original.width/2+radius; float cy=math::abs(dy)-original.height/2+radius;
    bool unrounded=!radii.nonzero();
    bool horizontal=cx<cy;
    float phase=0; float extent=0; float velocity=0;
    if (unrounded)
    {
        float horizontal_width=math::max(widths.top,widths.bottom);
        float vertical_width=math::max(widths.left,widths.right);
        // The pinned shader notes a single-side corner limitation. Select the
        // remaining nonzero orientation instead of dividing by zero there.
        if ((horizontal && !horizontal_width) || (!horizontal && !vertical_width)) horizontal=!horizontal;
        float width=horizontal ? horizontal_width : vertical_width;
        if (!width) return 1;
        velocity=(1.0f/3.0f)/width;
        phase=(horizontal ? px : py)*velocity;
        extent=(horizontal ? original.width : original.height)*velocity;
    }
    else
    {
        float vt=widths.top>0 ? (1.0f/3.0f)/widths.top : 0;
        float vr=widths.right>0 ? (1.0f/3.0f)/widths.right : 0;
        float vb=widths.bottom>0 ? (1.0f/3.0f)/widths.bottom : 0;
        float vl=widths.left>0 ? (1.0f/3.0f)/widths.left : 0;
        float vtr=corner_velocity(vt,vr); float vbr=corner_velocity(vb,vr);
        float vbl=corner_velocity(vb,vl); float vtl=corner_velocity(vt,vl);
        float tr=(original.width-radii.top_left-radii.top_right)*vt;
        float right=tr+radii.top_right*1.57079632679f*vtr;
        float br=right+(original.height-radii.top_right-radii.bottom_right)*vr;
        float bottom=br+radii.bottom_right*1.57079632679f*vbr;
        float bl=bottom+(original.width-radii.bottom_right-radii.bottom_left)*vb;
        float left=bl+radii.bottom_left*1.57079632679f*vbl;
        float tl=left+(original.height-radii.bottom_left-radii.top_left)*vl;
        extent=tl+radii.top_left*1.57079632679f*vtl;
        if (cx>=0 && cy>=0)
        {
            float arc=radius>0 ? math::atan2(cy,cx)*radius : 0;
            if (dx>=0)
            {
                if (dy<0) { velocity=vtr; phase=right-arc*velocity; }
                else { velocity=vbr; phase=br+arc*velocity; }
            }
            else
            {
                if (dy>=0) { velocity=vbl; phase=left-arc*velocity; }
                else { velocity=vtl; phase=tl+arc*velocity; }
            }
        }
        else if (horizontal)
        {
            if (dy<0) { velocity=vt; phase=(px-radii.top_left)*velocity; }
            else { velocity=vb; phase=bl-(px-radii.bottom_left)*velocity; }
        }
        else
        {
            if (dx<0) { velocity=vl; phase=tl-(py-radii.top_left)*velocity; }
            else { velocity=vr; phase=right+(py-radii.top_right)*velocity; }
        }
    }
    if (velocity<=0) return 1;
    float length=2.0f/3.0f;
    if (unrounded) extent-=length;
    if (extent>=1) return dash_alpha(phase,extent/math::floor(extent),length,velocity);
    if (unrounded && extent>length) return dash_alpha(phase,extent,length,velocity);
    return 1;
}
