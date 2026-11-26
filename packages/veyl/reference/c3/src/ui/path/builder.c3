// Checked C3 adaptation of pinned GPUI path_builder.rs (40a6e71e...).
module ui::path;
import std::math;
const COMMAND_LIMIT=256;
const TRIANGLE_LIMIT=8192;
const COORDINATE_LIMIT=1000000.0f;
excuse { INVALID_PATH, CAPACITY, TESSELLATION_FAILED, ABI_MISMATCH, REGISTRY_CLOSED, REGISTRY_MOVED, WRONG_THREAD, ALREADY_INITIALIZED }
struct Point { float x,y; }
struct Triangle { Point a,b,c; }
struct Bounds { float x,y,width,height; }
enum Style : uint { FILL, STROKE }
enum FillRule : uint { EVEN_ODD, NON_ZERO }
enum Cap : uint { BUTT, SQUARE, ROUND }
enum Join : uint { MITER, MITER_CLIP, ROUND, BEVEL }
struct Transform { float m11,m12,m21,m22,dx,dy; }
struct DashPattern { float[64] values; uint count; }
struct Options { Style style; FillRule fill_rule; Cap start_cap,end_cap; Join join; float width,tolerance,miter_limit; Transform transform; DashPattern dashes; }
enum Verb : uint { MOVE, LINE, QUADRATIC, CUBIC, CLOSE, ARC }
struct Command { Verb verb; Point a,b,c; }
struct Builder { Command[COMMAND_LIMIT] commands; uint count; Options options; bool active; }
fn bool point_valid(Point p) @private => math::is_finite(p.x) && math::is_finite(p.y) && math::abs(p.x) <= COORDINATE_LIMIT && math::abs(p.y) <= COORDINATE_LIMIT;
fn Transform identity() => {1,0,0,1,0,0};
fn Builder fill(FillRule rule=FillRule.EVEN_ODD) => {.options={.fill_rule=rule,.width=1,.tolerance=0.1,.miter_limit=4,.transform=identity()}};
fn Builder stroke(float width) { Builder result=fill(); result.options.style=Style.STROKE; result.options.width=width; return result; }
fn bool valid_options(Options value) @private => value.style >= Style.FILL && value.style <= Style.STROKE &&
    value.fill_rule >= FillRule.EVEN_ODD && value.fill_rule <= FillRule.NON_ZERO &&
    value.start_cap >= Cap.BUTT && value.start_cap <= Cap.ROUND && value.end_cap >= Cap.BUTT && value.end_cap <= Cap.ROUND &&
    value.join >= Join.MITER && value.join <= Join.BEVEL && math::is_finite(value.width) && value.width > 0 && value.width <= COORDINATE_LIMIT &&
    math::is_finite(value.tolerance) && value.tolerance >= 0.001 && value.tolerance <= 10000 &&
    math::is_finite(value.miter_limit) && value.miter_limit >= 1 && value.miter_limit <= 1000 &&
    math::is_finite(value.transform.m11) && math::is_finite(value.transform.m12) && math::is_finite(value.transform.m21) &&
    math::is_finite(value.transform.m22) && math::is_finite(value.transform.dx) && math::is_finite(value.transform.dy) && valid_dashes(value.dashes);
fn void? Builder.set_options(&self,Options options)
{ if (!valid_options(options)) return INVALID_PATH~; self.options=options; }
fn void? push(Builder* self,Command command) @private
{
    if (self.count >= COMMAND_LIMIT) return CAPACITY~;
    if (!point_valid(command.a) || !point_valid(command.b) || !point_valid(command.c)) return INVALID_PATH~;
    if (command.verb != Verb.MOVE && !self.active) return INVALID_PATH~;
    self.commands[self.count++]=command;
    self.active=command.verb != Verb.CLOSE;
}
fn void? Builder.move_to(&self,Point to) => push(self,{.verb=Verb.MOVE,.a=to});
fn void? Builder.line_to(&self,Point to) => push(self,{.verb=Verb.LINE,.a=to});
fn void? Builder.curve_to(&self,Point to,Point control) => push(self,{.verb=Verb.QUADRATIC,.a=to,.b=control});
fn void? Builder.cubic_bezier_to(&self,Point to,Point first,Point second) => push(self,{.verb=Verb.CUBIC,.a=to,.b=first,.c=second});
fn void? Builder.close(&self) => push(self,{.verb=Verb.CLOSE});
fn void? Builder.add_polygon(&self,Point[] points,bool closed=true)
{
    if (!points.len) return;
    if (points.len > COMMAND_LIMIT || self.count > COMMAND_LIMIT-points.len || (closed && self.count+points.len == COMMAND_LIMIT)) return CAPACITY~;
    foreach (point : points) if (!point_valid(point)) return INVALID_PATH~;
    self.move_to(points[0])!;
    foreach (point : points[1:points.len-1]) self.line_to(point)!;
    if (closed) self.close()!;
}
fn void? Builder.transform(&self,Transform transform)
{ Options next=self.options; next.transform=transform; self.set_options(next)!; }
fn void? Builder.translate(&self,Point point)
{ Transform t=self.options.transform; t.dx+=point.x; t.dy+=point.y; self.transform(t)!; }
fn void? Builder.scale(&self,float amount)
{
    Transform t=self.options.transform;
    t.m11*=amount; t.m12*=amount; t.m21*=amount; t.m22*=amount; t.dx*=amount; t.dy*=amount; self.transform(t)!;
}
fn void? Builder.rotate(&self,float degrees)
{
    if (!math::is_finite(degrees)) return INVALID_PATH~;
    float angle=degrees*0.017453292519943295f;
    float c=math::cos(angle); float s=math::sin(angle); Transform t=self.options.transform;
    self.transform({c*t.m11-s*t.m12,s*t.m11+c*t.m12,c*t.m21-s*t.m22,s*t.m21+c*t.m22,c*t.dx-s*t.dy,s*t.dx+c*t.dy})!;
}
