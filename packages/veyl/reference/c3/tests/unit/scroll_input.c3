module scroll_value_checks;
import input,std::io,libc,scroll_route_checks;
fn void check(bool value,String message){if(!value){io::eprintfn("SCROLL VALUE FAILED: %s",message);libc::exit(1);}}
macro bool @fault_is(#expression,fault expected){if(catch error=#expression)return error==expected;return false;}
fn void run()
{
 input::ScrollEvent defaults=input::scroll_event()!!;
 check(defaults.position.x==0&&defaults.position.y==0&&defaults.delta.unit==input::ScrollUnit.LINES&&defaults.delta.x==0&&defaults.delta.y==0&&defaults.modifiers==(input::Modifiers)0&&defaults.touch_phase==input::TouchPhase.MOVED&&defaults.source==input::ScrollSource.POINTER,"Explicit checked factory matches complete pinned ScrollEvent default, including MOVED rather than zero struct STARTED");
 check(@fault_is(input::scroll_event({0,0},input::lines(1,2),bitcast(32U,input::Modifiers)),input::INVALID_EVENT)&&@fault_is(input::scroll_event({0,0},{},(input::Modifiers)0,bitcast(4U,input::TouchPhase)),input::INVALID_EVENT),"Copied factory checks modifiers and phase before returning authored event");
 input::ScrollDelta a=input::lines(2,-3);input::ScrollPoint result=a.pixel_delta(16)!!;
 check(!a.precise()&&result.x==32&&result.y==-48,"Lines use supplied logical line height on both axes");
 a=input::pixels(0.25,-0.5);result=a.pixel_delta(200)!!;check(a.precise()&&result.x==0.25&&result.y==-0.5,"Precise pixels bypass line multiplier");
 a=input::lines(2,-3).coalesce(input::lines(4,-5))!!;check(a.x==6&&a.y==-8,"Same direction adds independently per axis");
 a=a.coalesce(input::lines(-4,7))!!;check(a.x==-4&&a.y==7,"Direction changes replace independently per axis");
 a=a.coalesce(input::pixels(1,2))!!;check(a.precise()&&a.x==1&&a.y==2,"Different unit replaces whole delta");
 float minus_zero=bitcast(0x80000000U,float);a=input::lines(1,-1).coalesce(input::lines(minus_zero,0))!!;
 check(bitcast(a.x,uint)==0x80000000U&&bitcast(a.y,uint)==0,"Rust signed-zero signum behavior matches independent pinned expression oracle");
 float nan=bitcast(0x7fc00000U,float);
 check(@fault_is(input::lines(nan,0).pixel_delta(16),input::INVALID_EVENT)&&@fault_is(input::lines(1,0).pixel_delta(nan),input::INVALID_EVENT),"Nonfinite values reject explicitly");
 check(@fault_is(input::lines(float::max,0).pixel_delta(2),input::INVALID_EVENT)&&@fault_is(input::lines(float::max,0).coalesce(input::lines(float::max,0)),input::INVALID_EVENT),"Arithmetic overflow rejects without publishing nonfinite deltas");
 scroll_route_checks::run();
 io::printn("Scroll value helpers PASS: source units, logical conversion, axis coalesce, mixed replacement, Rust signed-zero oracle and checked nonfinite/overflow policy");
}
module scroll_route_checks;
import input,gpui @public,gpui::entity,ui,ui::elements @public,input::listeners @public,input::listeners::capture,scroll_value_checks;
alias el=module ui::elements;alias checks=module scroll_value_checks;alias entity=module gpui::entity;alias ls=module input::listeners;alias lc=module input::listeners::capture;
struct Model {uint calls;bool prevent;input::ScrollEvent last;}
fn void? received(lc::View{Model,uint} capture,entity::Context{Model} context,ls::Control control,ls::Event event)
{Model value=context.read()!;value.calls++;value.last=event.input.scroll_event()!;context.set(value)!;if(value.prevent)control.prevent_default()!;}
fn void? plane(el::Tree* tree,ls::Listener listener={})
{
 el::Element root=el::box((el::Key)1,0).column(0,0).scroll_xy();if(listener.registry)root=root.listen(listener)!;
 tree.@frame({0,0,100,80},root;el::Frame frame){(void)frame.add(frame.root()!,el::box((el::Key)2,400).width(el::px(400)))!;frame.finish()!;}!;
}
fn el::ElementId root_id(el::Tree* tree){el::Key[1] path={(el::Key)1};return tree.find(path[..])!!;}
fn input::Event wheel(float x,float y,input::ScrollUnit unit=input::ScrollUnit.LINES)=>{.kind=input::Kind.WHEEL,.x=10,.y=10,.delta=-0.5,.scroll={{unit,x,y},input::TouchPhase.MOVED,input::ScrollSource.POINTER,true}};
fn void run() @noinline
{
 gpui::App app;app.init()!!;el::Tree tree;tree.init(&app)!!;plane(&tree)!!;el::ElementId root=root_id(&tree);
 (void)tree.dispatch_event(wheel(-2,-3))!!;checks::check(tree.scroll_info_x(root)!!.offset==32&&tree.scroll_info(root)!!.offset==48,"Typed lines route both axes once with explicit16logicalpx default");plane(&tree)!!;
 (void)tree.dispatch_event(wheel(1,2,input::ScrollUnit.PIXELS))!!;checks::check(tree.scroll_info_x(root)!!.offset==31&&tree.scroll_info(root)!!.offset==46,"Precise fractional route uses logical pixels directly");plane(&tree)!!;
 (void)tree.dispatch_scroll(wheel(-1,-2).scroll_event()!!,10)!!;checks::check(tree.scroll_info_x(root)!!.offset==41&&tree.scroll_info(root)!!.offset==66,"Explicit caller lineheight overrides C3 default independently of typography");plane(&tree)!!;
 tree.set_scale(1.5)!!;plane(&tree)!!;input::Event raw=wheel(-1,-1);raw.x=15;raw.y=15;input::Event logical=tree.logical_event(raw)!!;
 checks::check(logical.x==10&&logical.y==10&&logical.scroll.delta.x==-1,"DPI maps positions exactly once while typed line values stay unchanged");(void)tree.dispatch_event(logical)!!;checks::check(tree.scroll_info_x(root)!!.offset==57&&tree.scroll_info(root)!!.offset==82,"144dpi produces unchanged logical scroll distance");plane(&tree)!!;
 (void)tree.dispatch_event({.kind=input::Kind.WHEEL,.x=10,.y=10,.delta=-1})!!;checks::check(tree.scroll_info(root)!!.offset==130,"Legacy authored vertical detent keeps48px behavior");plane(&tree)!!;
 (void)tree.dispatch_event({.kind=input::Kind.WHEEL_HORIZONTAL,.x=10,.y=10,.delta=1})!!;checks::check(tree.scroll_info_x(root)!!.offset==105,"Legacy authored horizontal sign keeps48px behavior");plane(&tree)!!;
 input::ScrollEvent large=wheel(-40,-50).scroll_event()!!;el::ScrollResult2D residual=tree.dispatch_scroll(large,10)!!;checks::check(residual.consumed.x==195&&residual.remaining.x==205&&residual.consumed.y==190&&residual.remaining.y==310,"Typed twoaxis dispatch preserves saturated residual transaction");plane(&tree)!!;
 float nan=bitcast(0x7fc00000U,float);input::Event invalid=wheel(0,0);invalid.scroll.delta.y=nan;checks::check(checks::@fault_is(tree.dispatch_event(invalid),input::INVALID_EVENT)&&tree.scroll_info(root)!!.offset==320,"Invalid metadata rejects before retained offsets change");
 (void)tree.scroll_by(10,10,{-300,-320})!!;plane(&tree)!!;
 entity::Store{Model} models;models.init(&app)!!;entity::Entity{Model} model=models.new({.prevent=true})!!;ls::Registry listeners;listeners.init(&app)!!;ls::Listener listener=lc::bind{Model,uint}(&listeners,ls::scroll(),model.downgrade()!!,1,&received)!!;
 plane(&tree,listener)!!;root=root_id(&tree);input::Event event=wheel(-1,-2);event.scroll.touch_phase=input::TouchPhase.ENDED;event.scroll.source=input::ScrollSource.TOUCH;
 el::EventResult result=tree.dispatch_event(event)!!;Model value=model.read(&app)!!;checks::check(result.default_prevented&&value.calls==1&&value.last.delta.unit==input::ScrollUnit.LINES&&value.last.touch_phase==input::TouchPhase.ENDED&&value.last.source==input::ScrollSource.TOUCH&&!tree.scroll_info(root)!!.offset,"Generic listener receives original typed metadata and preventDefault suppresses both axes once");
 model.@update(&app;entity::Context{Model} context){Model copy=context.read()!!;copy.prevent=false;context.set(copy)!!;}!!;
 result=tree.dispatch_event(event)!!;checks::check(!result.default_prevented&&model.read(&app)!!.calls==2&&tree.scroll_info_x(root)!!.offset==16&&tree.scroll_info(root)!!.offset==32,"Unblocked generic listener and default route deliver once, both axes before stale geometry");
 tree.close()!!;listener.release()!!;listeners.close()!!;model.release()!!;models.close()!!;app.close()!!;
}
