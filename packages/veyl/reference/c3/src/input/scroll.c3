// ScrollDelta helpers adapted from GPUI interactive.rs, Zed Industries,
// Apache-2.0, pinned f0d896f2c18a543335eb155f729d36b624695591.
module input;
import std::math;
struct ScrollPoint {float x,y;}
enum ScrollUnit:uint {LINES,PIXELS}
struct ScrollDelta {ScrollUnit unit;float x,y;}
enum TouchPhase:uint {STARTED,MOVED,ENDED,CANCELLED}
enum ScrollSource:uint {POINTER,TOUCH}
struct ScrollEvent {ScrollPoint position;ScrollDelta delta;Modifiers modifiers;TouchPhase touch_phase;ScrollSource source;}
struct ScrollInput {ScrollDelta delta;TouchPhase touch_phase;ScrollSource source;bool enabled;}
fn ScrollDelta lines(float x,float y)=>{ScrollUnit.LINES,x,y};
fn ScrollDelta pixels(float x,float y)=>{ScrollUnit.PIXELS,x,y};
fn bool ScrollDelta.valid(self)=> (uint)self.unit<=1&&math::is_finite(self.x)&&math::is_finite(self.y);
fn bool ScrollDelta.precise(self)=>self.unit==ScrollUnit.PIXELS;
fn ScrollPoint? ScrollDelta.pixel_delta(self,float logical_line_height)
{
 if(!self.valid()||!math::is_finite(logical_line_height))return INVALID_EVENT~;
 ScrollPoint result={self.x,self.y};
 if(self.unit==ScrollUnit.LINES){result.x*=logical_line_height;result.y*=logical_line_height;}
 if(!math::is_finite(result.x)||!math::is_finite(result.y))return INVALID_EVENT~;
 return result;
}
fn float coalesce_scroll_component(float a,float b) @private
{
 // Rust signum distinguishes +0 from -0. Finite admission precedes this.
 return (bitcast(a,uint)>>31)==(bitcast(b,uint)>>31)?a+b:b;
}
fn ScrollDelta? ScrollDelta.coalesce(self,ScrollDelta other)
{
 if(!self.valid()||!other.valid())return INVALID_EVENT~;
 if(self.unit!=other.unit)return other;
 ScrollDelta result={self.unit,coalesce_scroll_component(self.x,other.x),coalesce_scroll_component(self.y,other.y)};
 if(!result.valid())return INVALID_EVENT~;return result;
}
fn bool ScrollEvent.valid(self)=>math::is_finite(self.position.x)&&math::is_finite(self.position.y)&&self.delta.valid()&&valid_modifiers(self.modifiers)&&(uint)self.touch_phase<=3&&(uint)self.source<=1;
// Explicit source Default equivalent; zero structs do not run Rust hooks.
fn ScrollEvent? scroll_event(ScrollPoint position={},ScrollDelta delta={},Modifiers modifiers={},TouchPhase touch_phase=TouchPhase.MOVED,ScrollSource source=ScrollSource.POINTER)
{
 ScrollEvent result={position,delta,modifiers,touch_phase,source};
 if(!result.valid())return INVALID_EVENT~;return result;
}
fn bool ScrollInput.valid(self)
{
 if(!self.enabled)return self.delta.unit==ScrollUnit.LINES&&!self.delta.x&&!self.delta.y&&self.touch_phase==TouchPhase.STARTED&&self.source==ScrollSource.POINTER;
 return self.delta.valid()&&(uint)self.touch_phase<=3&&(uint)self.source<=1;
}
// Both representations target logical content motion. Zero metadata preserves
// the original authored raw-turn facade and its historical48px multiplier.
fn ScrollEvent? Event.scroll_event(self)
{
 if(!self.valid()||(self.kind!=Kind.WHEEL&&self.kind!=Kind.WHEEL_HORIZONTAL))return INVALID_EVENT~;
 ScrollDelta delta=self.scroll.delta;TouchPhase phase=self.scroll.touch_phase;ScrollSource source=self.scroll.source;
 if(!self.scroll.enabled){delta=self.kind==Kind.WHEEL?pixels(0,self.delta*48):pixels(-self.delta*48,0);phase=TouchPhase.MOVED;source=ScrollSource.POINTER;}
 return input::scroll_event({self.x,self.y},delta,self.modifiers,phase,source);
}
