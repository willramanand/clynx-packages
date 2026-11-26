module native_scroll_input_checks;
import platform::windows::raw @public,input,scroll_value_checks @public,std::io;
alias checks=module scroll_value_checks;
fn void run()
{
 checks::check(raw::verify_input_abi()&&raw::Event::size==2448&&raw::Input::size==379184,"Native/C3 private appended scroll packet facts and version match");
 raw::Input* native=mem::new(raw::Input);defer mem::free(native);input::Batch* batch=mem::new(input::Batch);defer mem::free(batch);
 native.width=100;native.height=100;native.count=2;
 native.events[0]={.kind=(uint)input::Kind.WHEEL,.x=30,.y=45,.delta=-0.5,.scroll={.unit=0,.x=-2,.touch_phase=1,.source=0,.enabled=1}};
 native.events[1]={.kind=(uint)input::Kind.KEY_DOWN,.key=(uint)input::Key.A};raw::normalize(native,batch)!!;
 checks::check(batch.count==2&&batch.storage[0].delta==-0.5&&batch.storage[0].scroll.enabled&&batch.storage[0].scroll_event()!!.delta.x==-2&&batch.storage[1].key==input::Key.A,"Typed source wheel metadata and legacy detents preserve order with key barrier");
 native.events[0].scroll.x=999;checks::check(batch.storage[0].scroll.delta.x==-2,"Normalized metadata copies, no native buffer borrow");native.events[0].scroll.x=-2;
 for(uint field=0;field<6;field++){
  raw::Scroll valid=native.events[0].scroll;
  switch(field){case 0:native.events[0].scroll.unit=2;case 1:native.events[0].scroll.touch_phase=4;case 2:native.events[0].scroll.source=2;case 3:native.events[0].scroll.enabled=2;case 4:native.events[0].scroll.x=bitcast(0x7fc00000U,float);case 5:native.events[0].scroll.enabled=0;}
  checks::check(checks::@fault_is(raw::normalize(native,batch),input::INVALID_EVENT)&&batch.count==2&&batch.storage[0].scroll.delta.x==-2,"Malformed typed metadata rejects whole publication including canonical disabled representation");native.events[0].scroll=valid;
 }
 native.events[1].scroll=native.events[0].scroll;checks::check(checks::@fault_is(raw::normalize(native,batch),input::INVALID_EVENT)&&batch.storage[1].key==input::Key.A,"Typed metadata on nonwheel rejects before publication");native.events[1].scroll={};
 native.events[0].scroll={};raw::normalize(native,batch)!!;checks::check(!batch.storage[0].scroll.enabled&&batch.storage[0].scroll_event()!!.delta.y==-24,"Legacy private raw wheel packets retain48pixel adapter conversion");
 io::printn("Native scroll input PASS: ABI2/prefix, copied metadata, ordered atomic admission, enum/bool/nonfinite/canonical guards; no user input or settings");
}