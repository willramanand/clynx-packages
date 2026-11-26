// Source ScrollDelta conversion, using the existing checked residual-chain
// transaction. The default16 logical px is explicit C3 policy: upstream Div
// captures Window.line_height() from its inherited text style instead.
module ui::elements;
import input;
fn ScrollResult2D? Tree.dispatch_scroll(&self,input::ScrollEvent event,float logical_line_height=16)
{
 if(!event.valid())return input::INVALID_EVENT~;
 input::ScrollPoint delta=event.delta.pixel_delta(logical_line_height)!;
 ScrollResult2D result=self.scroll_by(event.position.x,event.position.y,{-delta.x,-delta.y})!;
 self.state.pointer.x=event.position.x;self.state.pointer.y=event.position.y;return result;
}