module tab_group_checks;
import gpui @public,gpui::entity @public,ui,ui::elements @public,ui::views @public,ui::view,input,std::io,libc;
alias el=module ui::elements;alias entity=module gpui::entity;alias views=module ui::views;alias view=module ui::view;
excuse { EXPECTED_TAB_FAULT }
macro bool @fault_is(#expression,fault expected){if(catch error=#expression)return error==expected;return false;}
fn void check(bool value,String message){if(!value){io::eprintfn("TAB GROUP V236 FAILED: %s",message);libc::exit(1);}}
fn void next(el::Tree* tree){tree.focus_next()!!;}
fn void prev(el::Tree* tree){tree.focus_prev()!!;}
fn el::Element leaf(uint key,gpui::FocusHandle handle){return el::box((el::Key)key,15).track_focus(handle);}
fn void? grouped(el::Tree* tree,gpui::FocusHandle[] handles,bool commit=true,int first_group=0)
{
 tree.@frame({0,0,200,200},el::box((el::Key)1,0).column(0,0);el::Frame frame)
 {
  el::Node a=frame.add(frame.root()!,el::box((el::Key)2,65).column(0,0).tab_group(first_group).focus_scope().track_focus(handles[0]))!;
  (void)frame.add(a,leaf(3,handles[1]))!;
  el::Node inner=frame.add(a,el::box((el::Key)4,35).column(0,0).tab_group(-2))!;
  (void)frame.add(inner,leaf(5,handles[2]))!;
  el::Node b=frame.add(frame.root()!,el::box((el::Key)6,50).column(0,0).tab_group(0).track_focus(handles[3]))!;
  (void)frame.add(b,leaf(7,handles[4]))!;(void)frame.add(b,leaf(8,handles[5]))!;
  frame.layout()!;frame.prepaint()!;frame.paint()!;if(commit)frame.commit()!;
 }!;
}
fn void signed_paths_and_snapshots()
{
 gpui::App app;app.init()!!;el::Tree tree;tree.init(&app)!!;gpui::FocusHandle[6] h;foreach(&item:h)*item=app.focus_handle()!!;
 // Groups0/0; paths leaf indices -3, -2/4, 1, and3,2,-4.
 h[1].set_tab_stop(true)!!;h[1].set_tab_index(-3)!!;h[2].set_tab_stop(true)!!;h[2].set_tab_index(4)!!;
 h[0].set_tab_index(1)!!;h[3].set_tab_index(3)!!;h[4].set_tab_index(2)!!;h[4].set_tab_stop(true)!!;h[5].set_tab_index(-4)!!;h[5].set_tab_stop(true)!!;
 grouped(&tree,h[..])!!;uint[4] order={5,1,2,4};tree.blur()!!;
 foreach(i:order){next(&tree);check(h[i].is_focused(&tree)!!,"Signed nested/equal group paths sort lexicographically, not by synthetic group identity");}
 next(&tree);check(h[5].is_focused(&tree)!!,"Forward traversal wraps");prev(&tree);check(h[4].is_focused(&tree)!!,"Reverse traversal shares committed order");
 h[3].focus(&tree)!!;next(&tree);check(h[5].is_focused(&tree)!!,"Container own non-stop handle is inserted inside group before traversal");
 h[1].set_tab_index(100)!!;h[5].set_tab_stop(false)!!;tree.blur()!!;next(&tree);check(h[5].is_focused(&tree)!!,"Live handle mutations cannot rewrite last painted tab metadata");
 grouped(&tree,h[..],false,-8)!!;tree.blur()!!;next(&tree);check(h[5].is_focused(&tree)!!,"Aborted different group/index frame preserves old tab bank");
 grouped(&tree,h[..])!!;tree.blur()!!;next(&tree);check(h[2].is_focused(&tree)!!,"Successful replacement publishes new flag/index snapshot atomically");
 el::FocusTrap trap=tree.push_focus_trap(tree.find({(el::Key)1,(el::Key)2})!!)!!;
 h[2].focus(&tree)!!;next(&tree);check(h[1].is_focused(&tree)!!,"Grouped next filters destinations through the existing active trap");
 tree.pop_focus_trap(trap)!!;
 tree.disable_focus()!!;tree.focus_next()!!;check(!tree.focused()!!.slot,"Disabled focus ignores grouped traversal");
 foreach(&item:h)item.dispose();tree.close()!!;app.close()!!;
}
fn void source_container_regression()
{
 gpui::App app;app.init()!!;el::Tree tree;tree.init(&app)!!;gpui::FocusHandle[4] h;foreach(&item:h)*item=app.focus_handle()!!;
 h[0].set_tab_stop(true)!!;h[1].set_tab_stop(true)!!;h[3].set_tab_stop(true)!!;
 tree.@frame({0,0,100,100},el::box((el::Key)1,0).column(0,0);el::Frame frame)
 {
  el::Node first=frame.add(frame.root()!!,el::box((el::Key)2,40).column(0,0).tab_group(0))!!;
  (void)frame.add(first,leaf(3,h[0]))!!;(void)frame.add(first,leaf(4,h[1]))!!;
  el::Node second=frame.add(frame.root()!!,el::box((el::Key)5,40).column(0,0).tab_group(1).track_focus(h[2]))!!;
  (void)frame.add(second,leaf(6,h[3]))!!;frame.finish()!!;
 }!!;
 h[2].focus(&tree)!!;next(&tree);check(h[3].is_focused(&tree)!!,"Pinned div regression: second group non-stop container enters its own first item");
 foreach(&item:h)item.dispose();tree.close()!!;app.close()!!;
}
struct CachedModel {uint value;}
struct CacheFixture
{
 gpui::App app;entity::Store{CachedModel} models;entity::Entity{CachedModel} model;views::Registry erased;views::AnyView source;
 views::CacheRegistry caches;views::CachedView cached;el::Tree tree;gpui::FocusHandle a,b;uint renders;
}
CacheFixture* painting;
fn void? render_cached(entity::Context{CachedModel} model,el::ComposeContext builder)
{(void)model.read()!;painting.renders++;(void)builder.add(leaf(4,painting.a).bg(ui::rgb(0x315577)))!;}
fn void? cached_frame(CacheFixture* f,int group,bool fail=false)
{
 f.tree.@frame({0,0,100,100},el::box((el::Key)1,0).column(0,0);el::Frame frame)
 {
  el::Node parent=frame.add(frame.root()!,el::box((el::Key)2,30).column(0,0).tab_group(group))!;
  (void)f.cached.mount(frame,parent,el::box((el::Key)3,20).width(el::px(100)).column(0,0))!;
  el::Node sibling=frame.add(frame.root()!,el::box((el::Key)5,30).column(0,0).tab_group(0))!;
  (void)frame.add(sibling,leaf(6,f.b))!;
  frame.layout()!;frame.prepaint()!;frame.paint()!;if(fail)return EXPECTED_TAB_FAULT~;frame.commit()!;
 }!;
}
fn void cached_paths_and_late_failure()
{
 CacheFixture* f=mem::new(CacheFixture);f.app.init()!!;f.models.init(&f.app)!!;f.model=f.models.new({})!!;f.erased.init(&f.app)!!;f.caches.init(&f.app)!!;f.tree.init(&f.app)!!;
 f.a=f.app.focus_handle()!!;f.b=f.app.focus_handle()!!;f.a.set_tab_stop(true)!!;f.b.set_tab_stop(true)!!;painting=f;
 view::View{CachedModel} typed=view::clone_entity{CachedModel}(&f.app,f.model,&render_cached)!!;f.source=view::erase{CachedModel}(&f.erased,&typed)!!;f.cached=f.caches.cache_clone(f.source)!!;
 cached_frame(f,-1)!!;
 el::ElementId a=el::focus_binding(f.tree.state,f.a.downgrade()!!);el::ElementId b=el::focus_binding(f.tree.state,f.b.downgrade()!!);
 check(f.tree.state.tab_order.banks[f.tree.state.tab_order.current].entries[0].id.equals(a),"Initial tab group orders cached descendant first");
 cached_frame(f,1)!!;
 check(f.tree.state.tab_order.banks[f.tree.state.tab_order.current].entries[0].id.equals(b)&&f.renders==1&&f.cached.info()!!.hits==1&&f.cached.info()!!.layouts==1,"Real layout/pixel cache hit rebuilds descendant tab path from changed current ancestor group");
 ulong epoch=f.tree.state.committed_epoch;sz count=f.tree.quads()!!.len;
 check(@fault_is(cached_frame(f,-2,true),EXPECTED_TAB_FAULT)&&f.tree.state.committed_epoch==epoch&&f.tree.quads()!!.len==count,"Late failure after cache replay keeps committed Scene and tab bank");
 check(f.tree.state.tab_order.banks[f.tree.state.tab_order.current].entries[0].id.equals(b),"Aborted staged group cannot replace old path ordering");
 cached_frame(f,-2)!!;check(f.tree.state.tab_order.banks[f.tree.state.tab_order.current].entries[0].id.equals(a)&&f.renders==1,"Successful retry publishes fresh cached group metadata without recomposition");
 // Equal full paths tie by actual paint insertion order, including cache replay.
 cached_frame(f,0)!!;next(&f.tree);check(f.a.is_focused(&f.tree)!!,"Equal group and leaf indices preserve paint insertion order");next(&f.tree);check(f.b.is_focused(&f.tree)!!,"Equal full paths keep later sibling after cached descendant");
 f.tree.close()!!;f.cached.dispose();f.caches.close()!!;f.source.dispose();f.erased.close()!!;f.model.release()!!;f.models.close()!!;f.a.dispose();f.b.dispose();f.app.close()!!;painting=null;mem::free(f);
}
fn void run(){signed_paths_and_snapshots();source_container_regression();cached_paths_and_late_failure();io::printn("Tab groups V236 passed: committed signed paths, equal-group insertion order, container anchors and snapshot rollback");}
