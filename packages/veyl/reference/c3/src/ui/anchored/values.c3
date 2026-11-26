// Selected anchored.rs geometry, Zed Industries, Apache-2.0.
// Source pin f0d896f2c18a543335eb155f729d36b624695591.
module ui::anchored;
import ui,std::math;
excuse { INVALID_ANCHOR }
enum Anchor : uint { TOP_LEFT,TOP_RIGHT,BOTTOM_LEFT,BOTTOM_RIGHT,TOP_CENTER,BOTTOM_CENTER,LEFT_CENTER,RIGHT_CENTER }
enum Placement : uint { IN_PLACE,AT,ATTACHED }
enum Position : uint { WINDOW,LOCAL }
enum Fit : uint { SWITCH_ANCHOR,SNAP,SNAP_WITH_MARGIN }
struct Point { float x,y; }
struct Edges { float left,top,right,bottom; }
struct Options
{
    Anchor anchor,target_corner;
    Placement placement;
    Position position_mode;
    Fit fit_mode;
    Point point,offset;
    ui::Rect target;
    Edges margin;
    float client_inset;
}
struct Result { ui::Rect bounds; Point translation; Anchor anchor,target_corner; bool flipped_x,flipped_y; }
fn Options anchored() => {};
fn Options Options.at(self,Point point) { self.placement=Placement.AT; self.point=point; return self; }
fn Options Options.attach(self,ui::Rect target,Anchor corner) { self.placement=Placement.ATTACHED; self.target=target; self.target_corner=corner; return self; }
fn Options Options.with_anchor(self,Anchor corner) { self.anchor=corner; return self; }
fn Options Options.with_offset(self,Point offset) { self.offset=offset; return self; }
fn Options Options.local(self,bool local=true) { self.position_mode=local ? Position.LOCAL : Position.WINDOW; return self; }
fn Options Options.snap(self) { self.fit_mode=Fit.SNAP; self.margin={}; return self; }
fn Options Options.snap_with_margin(self,Edges margin) { self.fit_mode=Fit.SNAP_WITH_MARGIN; self.margin=margin; return self; }
fn bool bounded(float value) @private => math::is_finite(value) && math::abs(value)<=1000000;
fn bool bounds_valid(ui::Rect bounds) @private => bounded(bounds.x) && bounded(bounds.y) && bounded(bounds.width) && bounded(bounds.height) && bounds.width>=0 && bounds.height>=0 && bounded(bounds.x+bounds.width) && bounded(bounds.y+bounds.height);
fn void? Options.validate(self)
{
    if ((uint)self.anchor>7 || (uint)self.target_corner>7 || (uint)self.placement>2 || (uint)self.position_mode>1 || (uint)self.fit_mode>2 || !bounded(self.point.x) || !bounded(self.point.y) || !bounded(self.offset.x) || !bounded(self.offset.y) || !bounds_valid(self.target) || !bounded(self.client_inset) || self.client_inset<0) return INVALID_ANCHOR~;
    float[4] edges={self.margin.left,self.margin.top,self.margin.right,self.margin.bottom};
    foreach (edge : edges) if (!bounded(edge) || edge<0) return INVALID_ANCHOR~;
}
