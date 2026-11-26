module testing;
import std::math,text::unicode,ui,ui::windows,ui::elements @public,input;
alias el=module ui::elements;
fn uint copy_prefix(String value,char[] output) @private
{
    usz count=value.len<output.len ? value.len:output.len;
    while(count && count<value.len && (value[count]&0xc0)==0x80)count--;
    foreach(i,byte:value[:count])output[i]=byte;return (uint)count;
}
fn void failure(State* state,Failure value,String message) @private
{value.message_length=copy_prefix(message,value.message[..]);state.failure=value;state.last_error=ASSERTION_FAILED;}
fn void? Context.expect(&self,bool condition,String message="Condition failed")
{
    State* state=context_state(self)!;if(condition)return;
    failure(state,{.kind=AssertionKind.CONDITION,.expected=1},message);return ASSERTION_FAILED~;
}
fn void? Context.expect_action(&self,ui::Action actual,ui::Action expected,String message="Action differs")
{
    State* state=context_state(self)!;if(actual==expected)return;
    failure(state,{.kind=AssertionKind.ACTION,.expected=(ulong)expected,.actual=(ulong)actual},message);return ASSERTION_FAILED~;
}
fn void? Visual.expect_text(self,el::ElementId id,String expected,String message="Committed text differs")
{
    if(!unicode::valid_utf8(expected))return input::INVALID_EVENT~;
    Inspection read=begin_inspection(self)!;defer end_inspection(read);
    String actual=read.tree.text_value(id)!;if(actual==expected)return;
    Failure value={.kind=AssertionKind.TEXT,.expected=expected.len,.actual=actual.len};
    value.expected_length=copy_prefix(expected,value.expected_text[..]);value.actual_length=copy_prefix(actual,value.actual_text[..]);
    failure(read.state,value,message);return ASSERTION_FAILED~;
}
fn void? Visual.expect_focus(self,el::ElementId expected,String message="Focus differs")
{
    Inspection read=begin_inspection(self)!;defer end_inspection(read);el::ElementId actual=read.tree.focused()!;
    if(actual.equals(expected))return;
    failure(read.state,{.kind=AssertionKind.FOCUS,.expected=expected.slot,.actual=actual.slot,.expected_id=expected,.actual_id=actual},message);return ASSERTION_FAILED~;
}
fn bool near_rect(ui::Rect actual,ui::Rect expected,float tolerance) @private =>
    math::abs(actual.x-expected.x)<=tolerance && math::abs(actual.y-expected.y)<=tolerance &&
    math::abs(actual.width-expected.width)<=tolerance && math::abs(actual.height-expected.height)<=tolerance;
fn void? Visual.expect_bounds(self,el::ElementId id,ui::Rect expected,float tolerance=0.001f,String message="Layout bounds differ")
{
    if(!math::is_finite(tolerance) || tolerance<0 || !el::finite_rect(expected))return ui::windows::INVALID_BOUNDS~;
    Geometry actual=self.geometry(id)!;if(near_rect(actual.bounds,expected,tolerance))return;
    State* state=visual_state(self)!;failure(state,{.kind=AssertionKind.BOUNDS,.expected_bounds=expected,.actual_bounds=actual.bounds},message);return ASSERTION_FAILED~;
}
fn void? Visual.expect_quads(self,uint expected,String message="Scene quad count differs")
{
    SceneInfo actual=self.scene_info()!;if(actual.quads==expected)return;
    State* state=visual_state(self)!;failure(state,{.kind=AssertionKind.QUAD_COUNT,.expected=expected,.actual=actual.quads},message);return ASSERTION_FAILED~;
}
