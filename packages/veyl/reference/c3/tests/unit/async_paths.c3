module async_paths_checks;
import gpui @public,gpui::desktop @public,gpui::entity,gpui::tasks @public,ui::windows @public,ui::view,ui::views;
import platform::desktop @public,platform::services @public,ownership,desktop_checks @public,std::io,libc;
alias host=module gpui::desktop;alias windows=module ui::windows;alias svc=module platform::services;alias driver=module platform::desktop;alias fake=module desktop_checks;
struct Pending {fake::Terminal* owner;svc::OpenOptions open;svc::SaveOptions save;bool saving,ready,cancelled,fail;uint polls;}
struct Fixture {gpui::App app;gpui::entity::Store{fake::Model} store;ui::views::Registry erased;host::Host desktop;fake::Trace trace;windows::AnyWindowHandle window;Pending*[24] pending;uint opened,released;}
Fixture* current;ulong now_ms;
fn ulong clock()=>now_ms;
fn void check(bool value,String message){if(!value){io::eprintfn("ASYNC PATH CHECK FAILED: %s",message);libc::exit(1);}}
macro bool @fault_is(#expression,fault expected){if(catch error=#expression)return error==expected;return false;}
fn bool? poll(void* value,svc::SinglePathSelection* output)
{
    Pending* pending=value;pending.polls++;if(pending.fail)return svc::NATIVE_FAILED~;
    if(!pending.ready && !pending.cancelled)return false;
    if(pending.cancelled){*output={.state=svc::DialogState.CANCELLED};}else{*output={svc::DialogState.ACCEPTED,svc::path("C:/Copied/\xC3\xA9.txt")!};}return true;
}
fn void release(void* value)
{Pending* pending=value;foreach(&entry:current.pending){if(*entry==pending)*entry=null;}current.released++;mem::free(pending);}
fn driver::PathDialog? choose(void* user,void* target,svc::OpenOptions options)
{Pending* pending=mem::new(Pending);pending.owner=target;pending.open=options;current.pending[current.opened++]=pending;return{pending,&poll,&release};}
fn driver::PathDialog? save(void* user,void* target,svc::SaveOptions options)
{Pending* pending=mem::new(Pending);pending.owner=target;pending.save=options;pending.saving=true;current.pending[current.opened++]=pending;return{pending,&poll,&release};}
fn bool? poll_multiple(void* value,svc::PathResults* registry,svc::PathsSelection* output)
{
    Pending* pending=value;pending.polls++;if(pending.fail)return svc::NATIVE_FAILED~;
    if(!pending.ready&&!pending.cancelled)return false;
    if(pending.cancelled){*output={.state=svc::DialogState.CANCELLED};return true;}
    svc::Path[] staged=mem::new_array(svc::Path,40);defer mem::free(staged);
    foreach(i,&entry:staged){*entry=svc::path("C:/Copied/00-\xC3\xA9.txt")!;entry.bytes[10]=(char)('0'+i/10);entry.bytes[11]=(char)('0'+i%10);}
    svc::Paths owned=svc::adopt_paths(registry,&staged)!;*output={svc::DialogState.ACCEPTED,owned.take()};return true;
}
fn driver::PathsDialog? choose_multiple(void* user,void* target,svc::OpenOptions options)
{Pending* pending=mem::new(Pending);pending.owner=target;pending.open=options;current.pending[current.opened++]=pending;return{pending,&poll_multiple,&release};}
fn void close_target(void* user,void* target)
{foreach(pending:current.pending){if(pending && pending.owner==target)pending.cancelled=true;}fake::close(user,target);}
fn void Fixture.init(&self)
{
    current=self;now_ms=0;self.app.init(&clock)!!;self.store.init(&self.app)!!;self.erased.init(&self.app)!!;
    gpui::entity::Entity{fake::Model} model=self.store.new({12})!!;ui::view::View{fake::Model} root=ui::view::adopt{fake::Model}(&self.app,&model,&fake::render)!!;
    ui::views::AnyView prepared=ui::view::erase{fake::Model}(&self.erased,&root)!!;
    driver::Driver ops=fake::ops(&self.trace);ops.close=&close_target;
    host::init_driver(&self.desktop,&self.app,ops,{.choose_path=&choose,.save_path=&save,.choose_paths=&choose_multiple})!!;self.trace.host=&self.desktop;
    self.window=self.desktop.open(&prepared,"Path fake",100,80)!!;(void)self.app.flush()!!;
}
fn void Fixture.close(&self)
{self.desktop.close()!!;(void)self.app.flush()!!;self.erased.close()!!;self.store.close()!!;self.app.close()!!;check(self.opened==self.released,"Every private pending request releases once");current=null;}
fn void ready(Fixture* f,uint index)
{f.pending[index].ready=true;now_ms+=10;(void)f.app.flush()!!;(void)f.app.flush()!!;}
fn void run()
{
    Fixture* f=mem::new(Fixture);f.init();svc::OpenOptions options={svc::OpenKind.FILES,false,svc::label("Select")!!};
    f.desktop.state.services.choose_path=null;
    check(@fault_is(f.desktop.choose_path_async(f.window,options),driver::UNAVAILABLE),"Optional choose hook rejects before admission");f.desktop.state.services.choose_path=&choose;
    svc::OpenOptions multiple=options;multiple.multiple=true;
    check(@fault_is(f.desktop.choose_path_async(f.window,multiple),svc::INVALID_OPTIONS) && !f.opened,"Multiple selection explicitly unsupported");
    svc::OpenOptions invalid=options;*((uint*)&invalid.kind)=9;
    check(@fault_is(f.desktop.choose_path_async(f.window,invalid),svc::INVALID_OPTIONS),"Invalid kind rejects before native work");
    host::PathTask first=f.desktop.choose_path_async(f.window,options)!!;options.prompt.bytes[0]='X';
    check(f.pending[0].open.prompt.bytes[0]=='S',"Open options copied at admission");(void)f.app.flush()!!;
    check(!first.is_finished()!! && f.pending[0].polls==1,"Task yields while native work is pending");
    host::PathTask clone=first.clone()!!;host::PathTask moved=clone.take();check(!clone.token.app,"Task.take clears source handle");moved.release()!!;
    check(!f.released,"Distinct task leases keep native work attached");ready(f,0);
    svc::SinglePathSelection result=first.take_result()!!;
    check(result.state==svc::DialogState.ACCEPTED && result.path.value()!!=="C:/Copied/\xC3\xA9.txt" && f.released==1,"Copied UTF8 selected path transfers from completed Task");
    check(@fault_is(first.take_result(),gpui::RESULT_TAKEN),"Result transfers once");first.release()!!;
    options.kind=svc::OpenKind.FOLDERS;host::PathTask folder=f.desktop.choose_path_async(f.window,options)!!;
    check(f.pending[1].open.kind==svc::OpenKind.FOLDERS,"Folder selection uses same public typed facade");ready(f,1);check(folder.read_result()!!.state==svc::DialogState.ACCEPTED,"Folder result accepted");folder.release()!!;
    svc::SaveOptions suggestion={svc::path("C:/Copied")!!,svc::label("export.txt")!!};
    f.desktop.state.services.save_path=null;check(@fault_is(f.desktop.save_path_async(f.window,suggestion),driver::UNAVAILABLE),"Optional save hook rejects before native work");f.desktop.state.services.save_path=&save;
    host::PathTask saving=f.desktop.save_path_async(f.window,suggestion)!!;suggestion.directory.bytes[0]='X';suggestion.suggested_name.bytes[0]='X';
    check(f.pending[2].saving && f.pending[2].save.directory.bytes[0]=='C' && f.pending[2].save.suggested_name.bytes[0]=='e',"Save directory and name copied at admission");ready(f,2);check(saving.take_result()!!.path.length>0,"Save returns selection without writing a file");saving.release()!!;
    host::PathTask cancelled=f.desktop.choose_path_async(f.window,options)!!;cancelled.cancel()!!;
    check(f.released==4 && @fault_is(cancelled.read_result(),gpui::TASK_CANCELLED),"Explicit cancellation retires native request");cancelled.release()!!;(void)f.app.flush()!!;
    host::PathTask dropped=f.desktop.choose_path_async(f.window,options)!!;dropped.release()!!;check(f.released==5,"Final attached lease release cancels work");(void)f.app.flush()!!;
    host::PathTask failed=f.desktop.choose_path_async(f.window,options)!!;f.pending[5].fail=true;(void)f.app.flush()!!;
    check(@fault_is(failed.take_result(),svc::NATIVE_FAILED) && f.released==6,"Native failure retires request and reaches Task");failed.release()!!;
    host::PathTask removed=f.desktop.choose_path_async(f.window,options)!!;windows::AnyWindowHandle stale=f.window;f.window.remove()!!;(void)f.app.flush()!!;
    result=removed.take_result()!!;check(result.state==svc::DialogState.CANCELLED && !result.path.length && f.released==7,"Owner removal yields empty cancelled selection");removed.release()!!;
    check(@fault_is(f.desktop.choose_path_async(stale,options),windows::STALE_WINDOW),"Stale owner rejects before admission");
    check(@fault_is(f.desktop.save_path_async(stale,{}),windows::STALE_WINDOW),"Save validates checked owner");
    (void)f.app.take_redraw()!!;check(f.app.timer_wait()!!==uint::max && !f.app.pending_tasks_count && !f.app.needs_work()!!,"Completed/cancelled path tasks leave no polling wakes");
    svc::PathResults results;results.init()!!;
    check(@fault_is(f.desktop.choose_paths_async(stale,multiple,&results),windows::STALE_WINDOW),"Multiple API checks owner before admission");
    // Reopen an owner after the original single-path owner removal checks.
    gpui::entity::Entity{fake::Model} model=f.store.new({12})!!;ui::view::View{fake::Model} root=ui::view::adopt{fake::Model}(&f.app,&model,&fake::render)!!;
    ui::views::AnyView prepared=ui::view::erase{fake::Model}(&f.erased,&root)!!;f.window=f.desktop.open(&prepared,"Multiple",100,80)!!;
    f.desktop.state.services.choose_paths=null;check(@fault_is(f.desktop.choose_paths_async(f.window,multiple,&results),driver::UNAVAILABLE),"Missing collection hook rejects");f.desktop.state.services.choose_paths=&choose_multiple;
    uint next=f.opened;host::PathsTask collection=f.desktop.choose_paths_async(f.window,multiple,&results)!!;
    check(@fault_is(results.close(),ownership::OWNERS_REMAIN)&&results.pending==1,"Registry close rejects pending collection task");ready(f,next);
    check(!results.pending&&@fault_is(results.close(),ownership::OWNERS_REMAIN),"Completed task result keeps registry authority");
    svc::PathsSelection copied=collection.clone_result()!!;svc::PathsSelection selected=collection.take_result()!!;
    check(selected.paths.count()!!==40&&selected.paths.path_at(39)!!.value()!!=="C:/Copied/39-\xC3\xA9.txt"&&selected.paths.path_at(0)!!.value()!!=="C:/Copied/00-\xC3\xA9.txt","Dynamic ordered result supports more than former synchronous count bound");
    svc::Path[1] short_output={svc::path("untouched")!!};
    check(@fault_is(selected.paths.copy_paths(short_output[..]),svc::CAPACITY)&&short_output[0].value()!!=="untouched","Collection copy capacity failure preserves output");
    check(@fault_is(selected.paths.path_at(40),svc::INVALID_OPTIONS),"Collection index bounds checked");
    svc::PathsSelection aliased=selected;selected.release()!!;check(@fault_is(aliased.paths.count(),ownership::STALE_HANDLE),"Copied owner aliases fail checked access after release");
    check(copied.paths.count()!!==40,"Explicit result clone retains independently");copied.dispose();collection.release()!!;
    next=f.opened;host::PathsTask cancelled_many=f.desktop.choose_paths_async(f.window,multiple,&results)!!;cancelled_many.cancel()!!;check(!results.pending,"Cancel releases pending registry pin");cancelled_many.release()!!;
    next=f.opened;host::PathsTask failed_many=f.desktop.choose_paths_async(f.window,multiple,&results)!!;f.pending[next].fail=true;(void)f.app.flush()!!;check(@fault_is(failed_many.take_result(),svc::NATIVE_FAILED)&&!results.pending,"Failure releases pending pin");failed_many.release()!!;
    host::PathsTask dropped_many=f.desktop.choose_paths_async(f.window,multiple,&results)!!;dropped_many.release()!!;check(!results.pending,"Last lease drop releases pending pin");
    svc::Paths[64] filled;
    foreach(&entry:filled){svc::Path[] one=mem::new_array(svc::Path,1);one[0]=svc::path("C:/one")!!;*entry=svc::adopt_paths(&results,&one)!!;check(!one.len,"Explicit collection adoption clears source");}
    next=f.opened;host::PathsTask full=f.desktop.choose_paths_async(f.window,multiple,&results)!!;ready(f,next);
    check(@fault_is(full.take_result(),ownership::CAPACITY)&&!results.pending,"Late result admission failure unwinds native request and registry pin");full.release()!!;
    foreach(&entry:filled)entry.release()!!;
    host::PathsTask removed_many=f.desktop.choose_paths_async(f.window,multiple,&results)!!;f.window.remove()!!;(void)f.app.flush()!!;svc::PathsSelection cancelled_result=removed_many.take_result()!!;
    check(cancelled_result.state==svc::DialogState.CANCELLED&&!cancelled_result.paths.registry&&!results.pending,"Owner removal returns empty collection and unpins registry");cancelled_result.dispose();removed_many.release()!!;
    results.close()!!;
    f.close();mem::free(f);io::printn("Async single/multiple-path public Host/Task checks passed");
}

