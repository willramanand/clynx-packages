module text::backend;
import text @public;
fn bool Layout.open_isolated_scalar(&self,String value,float size,text::Font font)
{ return self.open_font(value,size,font) && self.configure(value,{}); }

module line_wrapper_probe_checks;
import text @public, text::backend @public, line_wrapper_checks, ownership, std::io;
alias checks=module line_wrapper_checks;
fn void seed(text::LineWrapperHandle handle)
{
    text::WrapperData* data=text::wrapper_data(handle)!!;
    for (uint i=0;i<128;i++) { data.widths.ascii[i]=1; data.widths.ascii_set[i]=true; }
    data.widths.ascii['\n']=0; data.widths.ascii['\r']=0;
    data.widths.other[0]={0x301,1}; data.widths.count=1;
}
fn void run()
{
    text::TextSystem system; system.init()!!;
    text::Font font=text::font("GPUI-C3-MetricsProbe")!!;
    text::LineWrapperHandle handle=system.line_wrapper(font,15.5f)!!;
    text::WrapperData* data=text::wrapper_data(handle)!!;
    uint opened=text::backend::face_layout_opened;
    checks::check(text::wrapper_char_width(handle,data,'m')!!==15.5f && text::wrapper_char_width(handle,data,'m')!!==15.5f && text::backend::face_layout_opened==opened+1,"Isolated fractional native-shaped width is cached once per wrapper");
    text::LineWrapperHandle assigned=handle;
    handle.release()!!;
    checks::check(checks::@fault_is(assigned.wrap_line({},10),ownership::STALE_HANDLE),"Explicit release expires assigned aliases");
    handle=system.line_wrapper(font,15.5f)!!; data=text::wrapper_data(handle)!!;
    checks::check(data.widths.ascii_set['m'] && text::wrapper_char_width(handle,data,'m')!!==15.5f && text::backend::face_layout_opened==opened+1,"Release returns reusable width cache without retaining parent");
    text::backend::face_fail_layout=true;
    checks::check(checks::@fault_is(text::wrapper_char_width(handle,data,'B'),text::TEXT_FAILED) && !data.widths.ascii_set['B'],"Failed isolated shaping leaves cache slot unpublished and wrapper usable");
    text::backend::face_fail_layout=false;
    checks::check(text::wrapper_char_width(handle,data,'B')!!>0 && data.widths.ascii_set['B'],"Retry publishes a previously failed scalar once shaping succeeds");
    text::LineWrapperHandle neighbor=system.line_wrapper(font,15.5f.nexthigher())!!;
    checks::check(!text::wrapper_data(neighbor)!!.widths.ascii_set['m'] && text::wrapper_data(neighbor)!!.size!=data.size,"Adjacent fractional sizes never alias pooled width caches");
    neighbor.release()!!;
    seed(handle); checks::behavior(handle);
    checks::check(checks::@fault_is(system.close(),ownership::OWNERS_REMAIN) && system.state.count==1,"Parent close refuses an active wrapper before font mutation");
    text::TextSystem copied=system;
    checks::check(checks::@fault_is(copied.line_wrapper(font,16),text::TEXT_SYSTEM_MOVED),"Moved parent rejects before pool admission");
    uint thread=system.thread; system.thread++;
    checks::check(checks::@fault_is(handle.wrap_line({},10),text::WRONG_THREAD) && checks::@fault_is(handle.release(),text::WRONG_THREAD),"Optimized guards reject wrong-thread measurement and release"); system.thread=thread;
    system.clear()!!;
    checks::check(!system.state.wrappers.idle_count && checks::@fault_is(handle.wrap_line({},10),text::STALE_FONT_ID),"Font clear invalidates even fully cached active wrappers");
    handle.release()!!;
    checks::check(!system.state.wrappers.idle_count,"Stale epoch release drops cache and remains valid cleanup");
    text::LineWrapperHandle[16] owners;
    foreach (&owner : owners) *owner=system.line_wrapper(font,16)!!;
    uint calls=text::backend::face_open_attempts;
    checks::check(checks::@fault_is(system.line_wrapper(font,17),text::TEXT_FULL) && text::backend::face_open_attempts==calls,"Pool admission full rejects before font resolution/native work");
    foreach (&owner : owners) owner.release()!!;
    checks::check(system.state.wrappers.idle_count==8,"Idle return pool remains bounded");
    text::FontId id=system.font_id(font)!!; text::TextLine line=system.layout_line("m",16,id)!!;
    checks::check(checks::@fault_is(system.close(),ownership::OWNERS_REMAIN) && system.state.wrappers.idle_count==8,"Other live child preflight preserves idle wrapper caches on refused parent close");
    line.release()!!;
    system.close()!!;
    io::printn("LineWrapper synthetic checks passed: isolated fractional widths/cache, source boundaries/truncation and explicit bounded parent/thread/clear/alias ownership");
}


