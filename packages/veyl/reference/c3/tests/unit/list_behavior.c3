module list_behavior_checks;
import gpui @public,ui,ui::list @public,ui::elements @public,ui::text_input,text,text::backend @public,text::editing,input,ownership,std::io,libc;
alias li=module ui::list;alias el=module ui::elements;alias edit=module text::editing;
excuse { ROW_FAILURE }
fn void check(bool value,String message){if(!value){io::eprintfn("LIST BEHAVIOR FAILED: %s",message);libc::exit(1);}}
macro bool @fault_is(#expression,fault expected){if(catch error=#expression)return error==expected;return false;}
struct Fixture
{
    gpui::App app;li::Registry models;li::State model;el::ScrollRegistry scrolls;el::ScrollHandle handle;el::Tree tree;
    float[64] heights;bool[64] ready;uint[64] order;uint count,samples,fail_row,focus_index;bool fail;
    gpui::FocusHandle owner;text::Font font;edit::Buffer buffer;ui::text_input::Controller editor;
}
fn void Fixture.init(&self,uint count=6)
{
    self.app.init()!!;self.models.init(&self.app)!!;self.model=self.models.create(count)!!;
    self.scrolls.init(&self.app)!!;self.handle=self.scrolls.create()!!;self.tree.init(&self.app)!!;
    li::Size[64] values;foreach(i,&height:self.heights){*height=20;self.ready[i]=true;values[i]={100,20};}
    self.model.cache_measurements(0,values[:count])!!;self.buffer=edit::buffer("A")!!;(void)self.buffer.select(0,1)!!;
    text::backend::Layout probe;bool native=probe.open_font("A",20,{});probe.close();
    self.font=native ? (text::Font){}:text::font("GPUI-C3-MetricsProbe")!!;
}
fn void Fixture.close(&self)
{
    self.tree.close()!!;self.owner.dispose();self.handle.release()!!;self.scrolls.close()!!;self.model.release()!!;self.models.close()!!;self.app.close()!!;
}
fn void? Fixture.row(&self,el::Frame frame,el::Node row,uint index,bool measured)
{
    bool sample=frame.tree!=&self.tree;
    if(sample){self.samples++;}else{self.order[self.count++]=index;}
    float height=measured ? self.heights[index]:self.model.item(index)!.size.height;
    el::Element leaf=el::box((el::Key)7,height).bg(ui::rgb(0x102030)).on_click((ui::Action)(index+1));
    if(self.owner.app && index==self.focus_index)
    {leaf=leaf.text_field((ui::Action)8,self.buffer.value()!,20,self.buffer.selection()!,ui::rgb(0xffffff)).font(self.font).track_focus(self.owner);}
    (void)frame.add(row,leaf)!;
    if(measured)frame.variable_row_ready(row,self.ready[index])!;
    if(!sample && self.fail && index==self.fail_row)return ROW_FAILURE~;
}
fn void? Fixture.draw(&self,bool measured=false,float height=40,el::VariableListOptions options={},bool commit=true)
{
    self.count=0;self.samples=0;
    self.tree.@frame({0,0,100,height},el::box((el::Key)1,0).column(0,0);el::Frame frame)
    {
        el::Node list=frame.variable_list(frame.root()!,el::box((el::Key)2,height),self.model,self.handle,options)!;
        frame.layout()!;
        if(measured)
        {frame.@measured_variable_rows(list;el::Frame target,uint index,el::Node row){self.row(target,row,index,true)!;}!;}
        else
        {frame.@variable_rows(list;uint index,el::Node row){self.row(frame,row,index,false)!;}!;}
        frame.prepaint()!;frame.paint()!;if(commit)frame.commit()!;
    }!;
}
fn void Fixture.measure_all(&self,float height)
{li::Size[64] values;uint count=self.model.summary()!!.count;for(uint i=0;i<count;i++){values[i]={100,height};self.heights[i]=height;}self.model.cache_measurements(0,values[:count])!!;}
fn void anchors() @noinline
{
    Fixture* f=mem::new(Fixture);defer mem::free(f);f.init();
    f.handle.set_offset({0,5})!!;f.draw()!!;li::ItemId id=f.model.item(0)!!.id;
    f.model.remeasure()!!;f.measure_all(40);f.draw()!!;
    check(f.handle.offset()!!.y==10 && f.model.item(0)!!.id.equals(id),"Whole-list remeasure retains25percent in same logical row as its height doubles");
    f.model.remeasure_items(0,1)!!;li::Size[1] tall={{100,80}};f.model.cache_measurements(0,tall[..])!!;f.draw()!!;
    check(f.handle.offset()!!.y==10,"Item-range remeasure retains absolute pixels rather than reusing whole-list proportional policy");
    f.model.remeasure_items(0,1,li::AnchorMode.PROPORTIONAL)!!;tall[0].height=40;f.model.cache_measurements(0,tall[..])!!;f.draw()!!;
    check(f.handle.offset()!!.y==5,"Explicit range policy can request a proportional anchor");
    ulong revision=f.model.revision()!!;
    check(@fault_is(f.model.remeasure_items(0,99),li::INVALID_RANGE) && @fault_is(f.model.remeasure_items(0,1,bitcast((uint)99,li::AnchorMode)),li::INVALID_RANGE) && f.model.revision()!!==revision,"Bad ranges/modes reject before model revision or measurements publish");
    f.model.remeasure()!!;f.heights[0]=80;f.ready[0]=false;f.draw(true)!!;
    check(f.handle.variable_info()!!.pending.anchor && f.handle.offset()!!.y==5,"Unready new height preserves old pixel anchor until measurement becomes stable");
    f.ready[0]=true;f.draw(true)!!;
    check(!f.handle.variable_info()!!.pending.anchor && f.handle.offset()!!.y==10,"Ready row consumes preserved proportional fraction exactly once");
    float offset=f.handle.offset()!!.y;ulong epoch=f.tree.state.committed_epoch;sz quads=f.tree.quads()!!.len;
    f.model.remeasure()!!;revision=f.model.revision()!!;f.fail=true;f.fail_row=0;f.heights[0]=120;
    check(@fault_is(f.draw(true),ROW_FAILURE) && f.model.revision()!!==revision && f.handle.offset()!!.y==offset && f.tree.state.committed_epoch==epoch && f.tree.quads()!!.len==quads,"Late row fault cannot consume remeasurement feedback or replace committed offset/layout/paint");
    f.fail=false;f.draw(true)!!;check(f.handle.offset()!!.y==15,"Retry resolves the original retained fraction against final stable height");f.close();
}
fn void tail_and_bottom() @noinline
{
    Fixture* f=mem::new(Fixture);defer mem::free(f);f.init(4);
    f.handle.set_follow_mode(el::ListFollowMode.TAIL)!!;f.draw()!!;
    check(f.handle.is_following_tail()!! && f.handle.offset()!!.y==40,"Tail mode starts with actual end placement");
    f.model.splice(4,4,1)!!;f.model.hint_uniform_height(20)!!;f.draw()!!;
    check(f.handle.offset()!!.y==60 && f.handle.bottom_item()!!==4,"Appending content preserves tail following");
    li::Size[1] last={{100,40}};f.model.cache_measurements(4,last[..])!!;f.draw()!!;
    check(f.handle.offset()!!.y==80,"Growing final row follows its actual bottom instead of its former top");
    f.handle.pause_following_tail()!!;f.model.splice(5,5,1)!!;f.model.hint_uniform_height(20)!!;f.draw()!!;
    check(!f.handle.is_following_tail()!! && f.handle.follow_info()!!.mode==el::ListFollowMode.TAIL && f.handle.offset()!!.y==80,"Pause freezes current position while preserving resumable Tail mode");
    (void)f.tree.scroll(5,5,20)!!;f.draw()!!;check(f.handle.is_following_tail()!! && f.handle.offset()!!.y==100,"Stable return to bottom automatically reengages tail");
    f.model.splice(6,6,1)!!;f.model.hint_uniform_height(20)!!;f.draw()!!;check(f.handle.offset()!!.y==120,"Reengaged tail follows later appended rows");
    (void)f.tree.scroll(5,5,-10)!!;check(!f.handle.is_following_tail()!!,"User scrolling away pauses following before the next layout");f.draw()!!;
    f.model.splice(7,7,1)!!;f.model.hint_uniform_height(20)!!;f.draw()!!;check(f.handle.offset()!!.y==110,"Content arriving while user reads earlier rows does not snap to tail");
    f.handle.scroll_to_bottom()!!;f.draw()!!;check(f.handle.is_following_tail()!!,"Explicit end request can resume a paused tail");
    float offset=f.handle.offset()!!.y;f.model.splice(8,8,1)!!;f.model.hint_uniform_height(20)!!;f.draw(false,40,{},false)!!;
    check(f.handle.offset()!!.y==offset,"Uncommitted tail layout leaves previous viewport state intact");
    f.draw()!!;check(f.handle.offset()!!.y==offset+20,"Committed retry alone publishes new tail offset");f.close();
    Fixture* bottom=mem::new(Fixture);defer mem::free(bottom);bottom.init(2);
    el::VariableListOptions options={.alignment=el::ListAlignment.BOTTOM};bottom.draw(false,60,options)!!;
    check(bottom.handle.child_bounds(0)!!.y==20 && bottom.handle.child_bounds(1)!!.y==40 && bottom.tree.hit(5,25)!!.action==(ui::Action)1,"Short Bottom list aligns to viewport bottom without reversing logical order");
    bottom.model.splice(2,2,2)!!;bottom.model.hint_uniform_height(20)!!;bottom.draw(false,60,options)!!;
    check(bottom.handle.offset()!!.y==20 && bottom.handle.bottom_item()!!==3,"Default Bottom alignment retains end placement as content exceeds viewport");
    (void)bottom.tree.scroll(5,5,-10)!!;bottom.draw(false,60,options)!!;bottom.model.splice(4,4,1)!!;bottom.model.hint_uniform_height(20)!!;bottom.draw(false,60,options)!!;
    check(bottom.handle.offset()!!.y==10,"Explicit scroll away preserves Bottom list reading position across append");bottom.close();
}
fn void focused_row() @noinline
{
    Fixture* f=mem::new(Fixture);defer mem::free(f);f.init(10);f.owner=f.app.focus_handle()!!;
    f.model.set_item_focus(0,f.owner.downgrade()!!)!!;f.draw()!!;f.owner.focus(&f.tree)!!;el::ElementId field=f.tree.focused()!!;
    f.handle.scroll_to_top_of_item(8)!!;f.draw()!!;
    check(f.count==3 && f.order[0]==8 && f.order[1]==9 && f.order[2]==0 && f.tree.focused()!!.equals(field),"Focused offscreen row materializes exactly once after visible rows with its original checked identity");
    f.draw(true)!!;
    check(f.samples==3 && f.count==3 && f.order[2]==0 && f.tree.focused()!!.equals(field),"Measured path samples one offscreen focused row once and preserves its actual field binding");
    check(f.tree.hit(5,5)!!.action==(ui::Action)9 && !f.tree.text_input()!!.target.slot,"Extra focused editor contributes no hit or visible native caret");
    check(f.editor.dispatch(&f.tree,field,&f.buffer,{.kind=input::Kind.TEXT,.scalar=(input::Scalar)'B'})!!.changed(),"Real keyboard/editor route continues through the retained offscreen field");
    f.draw()!!;check(f.tree.text_value(field)!!=="B" && f.tree.focused()!!.equals(field),"Updated offscreen editor content survives the next clipped layout");
    ulong epoch=f.tree.state.committed_epoch;sz quads=f.tree.quads()!!.len;f.fail=true;f.fail_row=0;
    check(@fault_is(f.draw(),ROW_FAILURE) && f.tree.state.committed_epoch==epoch && f.tree.focused()!!.equals(field) && f.tree.quads()!!.len==quads,"Fault in late extra row preserves committed keyboard owner and visible scene");f.fail=false;
    f.model.splice(0,0,1)!!;f.model.hint_uniform_height(20)!!;f.focus_index=1;f.draw()!!;
    check(f.tree.focused()!!.equals(field) && f.order[f.count-1]==1,"Splice transports weak focus association with surviving row identity");
    f.model.set_item_focus(1)!!;f.draw()!!;check(!f.tree.focused()!!.slot && f.owner.is_focused(&f.tree)!!,"Clearing metadata removes only extra field binding while caller-owned logical focus remains unbound");
    gpui::FocusHandle expired=f.app.focus_handle()!!;gpui::WeakFocusHandle weak=expired.downgrade()!!;expired.release()!!;ulong revision=f.model.revision()!!;
    check(@fault_is(f.model.set_item_focus(0,weak),ownership::STALE_HANDLE) && f.model.revision()!!==revision,"Expired focus admission preserves model revision");
    f.close();
}
fn void unknown_tail_and_focus_admission() @noinline
{
    Fixture* f=mem::new(Fixture);defer mem::free(f);f.init();f.model.reset(6)!!;
    f.handle.set_follow_mode(el::ListFollowMode.TAIL)!!;f.draw(true)!!;
    check(f.handle.bottom_item()!!==5 && f.count==2 && f.order[0]==4 && f.order[1]==5 && f.samples<6 && f.handle.info()!!.estimated,"Tail discovers actual final rows backward without inventing or measuring an unrelated unknown prefix");
    f.model.reset(6)!!;f.heights[5]=0;f.ready[5]=false;f.draw(true)!!;
    check(f.handle.variable_info()!!.pending.end && f.handle.is_following_tail()!!,"Zero unready final row preserves end intent instead of treating its provisional height as complete");
    f.ready[5]=true;f.heights[5]=200;f.draw(true)!!;
    ui::Rect last=f.handle.child_bounds(5)!!;
    check(!f.handle.variable_info()!!.pending.end && f.handle.bottom_item()!!==5 && last.y+last.height==40 && last.y<0,"Stable oversized final row reveals its true bottom and resolves retained end intent");
    f.draw(true,0)!!;check(!f.count && !f.tree.quads()!!.len && f.handle.is_following_tail()!!,"Zero viewport suspends row paint without losing configured tail state");
    f.draw(true)!!;check(f.handle.bottom_item()!!==5,"Restored viewport settles actual tail again");
    f.owner=f.app.focus_handle()!!;gpui::WeakFocusHandle weak=f.owner.downgrade()!!;
    f.model.set_item_focus(0,weak)!!;f.owner.release()!!;
    check(@fault_is(weak.upgrade(),ownership::STALE_HANDLE),"Copied model focus metadata does not secretly retain caller FocusHandle owners");
    f.draw(true)!!;check(f.count==1 && f.order[0]==5,"Expired weak row metadata is ignored without dereferencing retired resource data");
    gpui::App foreign;foreign.init()!!;gpui::FocusHandle other=foreign.focus_handle()!!;ulong revision=f.model.revision()!!;
    check(@fault_is(f.model.set_item_focus(0,other.downgrade()!!),gpui::WRONG_APP) && f.model.revision()!!==revision,"Foreign focus authority rejects before model metadata publication");
    other.release()!!;foreign.close()!!;
    gpui::FocusHandle valid=f.app.focus_handle()!!;gpui::WeakFocusHandle[2] mixed={valid.downgrade()!!,weak};uint count=f.model.summary()!!.count;
    check(@fault_is(f.model.splice_focusable(0,0,mixed[..]),ownership::STALE_HANDLE) && f.model.revision()!!==revision && f.model.summary()!!.count==count,"Late invalid focus in a splice rejects the entire copied row insertion atomically");
    mixed[1]=mixed[0];f.model.splice_focusable(0,0,mixed[..])!!;
    check(f.model.item_focus(0)!!.token.slot==mixed[0].token.slot && f.model.item_focus(1)!!.token.slot==mixed[0].token.slot,"Focusable splice publishes checked weak associations with fresh inserted item identities");
    f.model.reset(1)!!;check(!f.model.item_focus(0)!!.app,"Reset clears old weak associations along with old row identities");valid.release()!!;f.close();
}
fn void run(){anchors();tail_and_bottom();focused_row();unknown_tail_and_focus_admission();io::printn("List behavior passed: proportional/absolute anchors, tail pause/resume, Bottom alignment, one clipped focused editor and transactional failures");}
