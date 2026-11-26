module async_prompt_checks;
import gpui @public,gpui::desktop @public,gpui::entity,gpui::tasks @public,ui::windows @public,ui::view,ui::views;
import platform::desktop @public,platform::services @public,desktop_checks @public,std::io,libc;
alias host=module gpui::desktop;alias windows=module ui::windows;alias svc=module platform::services;alias driver=module platform::desktop;alias fake=module desktop_checks;
struct Pending {fake::Terminal* owner;svc::PromptOptions options;svc::PromptButton[svc::BUTTON_LIMIT] buttons;bool ready,cancelled;uint polls;}
struct Fixture {gpui::App app;gpui::entity::Store{fake::Model} store;ui::views::Registry erased;host::Host desktop;fake::Trace trace;windows::AnyWindowHandle window;Pending*[8] pending;uint opened,released;}
Fixture* current;ulong now_ms;
fn ulong clock()=>now_ms;
fn void check(bool value,String message){if(!value){io::eprintfn("ASYNC PROMPT CHECK FAILED: %s",message);libc::exit(1);}}
macro bool @fault_is(#expression,fault expected){if(catch error=#expression)return error==expected;return false;}
fn bool? poll(void* value,svc::PromptSelection* output)
{Pending* pending=value;pending.polls++;if(!pending.ready && !pending.cancelled)return false;*output={pending.cancelled?svc::DialogState.CANCELLED:svc::DialogState.ACCEPTED,0};return true;}
fn void release(void* value)
{Pending* pending=value;foreach(&entry:current.pending){if(*entry==pending)*entry=null;}current.released++;mem::free(pending);}
fn driver::Prompt? begin(void* user,void* target,svc::PromptOptions options,svc::PromptButton[] buttons)
{
    Pending* pending=mem::new(Pending);pending.owner=target;pending.options=options;foreach(i,button:buttons)pending.buttons[i]=button;
    current.pending[current.opened++]=pending;return{pending,&poll,&release};
}
fn void close_target(void* user,void* target)
{foreach(pending:current.pending){if(pending && pending.owner==target)pending.cancelled=true;}fake::close(user,target);}
fn void Fixture.init(&self)
{
    current=self;now_ms=0;self.app.init(&clock)!!;self.store.init(&self.app)!!;self.erased.init(&self.app)!!;
    gpui::entity::Entity{fake::Model} model=self.store.new({12})!!;ui::view::View{fake::Model} root=ui::view::adopt{fake::Model}(&self.app,&model,&fake::render)!!;
    ui::views::AnyView prepared=ui::view::erase{fake::Model}(&self.erased,&root)!!;
    driver::Driver ops=fake::ops(&self.trace);ops.close=&close_target;
    host::init_driver(&self.desktop,&self.app,ops,{.prompt=&begin})!!;self.trace.host=&self.desktop;
    self.window=self.desktop.open(&prepared,"Prompt fake",100,80)!!;(void)self.app.flush()!!;
}
fn void Fixture.close(&self)
{self.desktop.close()!!;(void)self.app.flush()!!;self.erased.close()!!;self.store.close()!!;self.app.close()!!;check(self.opened==self.released,"Every private pending request releases exactly once");current=null;}
fn svc::PromptOptions options()=>{svc::PromptLevel.INFO,svc::message("Copied prompt")!!,svc::message("Copied detail")!!};
fn void run()
{
    Fixture* f=mem::new(Fixture);f.init();svc::PromptButton[1] buttons={svc::button("Go")!!};svc::PromptOptions request=options();
    f.desktop.state.services.prompt=null;
    check(@fault_is(f.desktop.prompt_async(f.window,request,buttons[..]),driver::UNAVAILABLE),"Portable/backend absence rejects before native admission");f.desktop.state.services.prompt=&begin;
    check(@fault_is(f.desktop.prompt_async(f.window,request,buttons[:0]),svc::INVALID_OPTIONS),"Invalid options reject before native admission");
    host::PromptTask task=f.desktop.prompt_async(f.window,request,buttons[..])!!;request.message.bytes[0]='X';buttons[0].label.bytes[0]='X';
    check(f.pending[0].options.message.bytes[0]=='C' && f.pending[0].buttons[0].label.bytes[0]=='G',"Native boundary owns copied options and labels");
    (void)f.app.flush()!!;check(!task.is_finished()!! && f.pending[0].polls==1,"Public Task remains pending without synchronous native wait");
    host::PromptTask clone=task.clone()!!;clone.release()!!;check(!f.released,"Explicit clone owns a distinct checked lease");
    f.pending[0].ready=true;now_ms+=10;(void)f.app.flush()!!;(void)f.app.flush()!!;
    check(task.is_finished()!! && f.released==1,"Completion disposes private request before ready result");
    svc::PromptSelection result=task.take_result()!!;check(result.state==svc::DialogState.ACCEPTED && !result.index,"Typed owned result transfers once");
    check(@fault_is(task.take_result(),gpui::RESULT_TAKEN),"Repeated result take is checked");task.release()!!;
    buttons[0]=svc::button("Go")!!;host::PromptTask cancelled=f.desktop.prompt_async(f.window,options(),buttons[..])!!;
    cancelled.cancel()!!;check(f.released==2 && @fault_is(cancelled.read_result(),gpui::TASK_CANCELLED),"Task.cancel explicitly releases native pending request");cancelled.release()!!;(void)f.app.flush()!!;
    host::PromptTask dropped=f.desktop.prompt_async(f.window,options(),buttons[..])!!;dropped.release()!!;check(f.released==3,"Last lease release cancels native work");(void)f.app.flush()!!;
    host::PromptTask removed=f.desktop.prompt_async(f.window,options(),buttons[..])!!;windows::AnyWindowHandle stale=f.window;f.window.remove()!!;(void)f.app.flush()!!;
    check(removed.take_result()!!.state==svc::DialogState.CANCELLED && f.released==4,"Owner removal completes surviving Task as cancelled");removed.release()!!;
    check(@fault_is(f.desktop.prompt_async(stale,options(),buttons[..]),windows::STALE_WINDOW),"Stale checked owner rejects before native access");
    (void)f.app.take_redraw()!!;
    check(f.app.timer_wait()!!==uint::max && !f.app.pending_tasks_count && !f.app.needs_work()!!,"No prompt remains to produce idle polling wakes");f.close();mem::free(f);io::printn("Async prompt public Host/Task ownership checks passed");
}
