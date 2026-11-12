// Real retained Tree/listener bank with authored copied external file packets.
// No native registration, file access, window or desktop input is used.
module file_drop_checks;
import gpui @public,gpui::entity,input,input::listeners @public,input::listeners::files,input::listeners::capture;
import ui,ui::elements @public,platform::services,ownership,std::io,libc;
alias el=module ui::elements;alias ls=module input::listeners;alias entity=module gpui::entity;
alias files=module input::listeners::files;alias capture=module input::listeners::capture;
struct Model {uint drops,parent,over,exits,can;bool reject,fail;}
struct Payload {uint tag;uint* disposed;el::Tree* tree;}
fn void Payload.dispose(&self){if(self.disposed)(*self.disposed)++;*self={};}
fn Payload? Payload.clone(self){return self;}
alias View=capture::View{Model,Payload};
ls::Control escaped;View escaped_capture;
excuse { EXPECTED_FAILURE }
fn void check(bool condition,String message){if(!condition){io::eprintfn("FILE DROP FAILED: %s",message);libc::exit(1);}}
macro bool @fault_is(#expression,fault expected){if(catch error=#expression)return error==expected;return false;}
fn bool? can_drop(View payload,entity::Context{Model} context,ls::Control control,ls::Event event)
{Model value=context.read()!;value.can++;context.set(value)!;return !value.reject;}
fn void? dropped(View capture_value,entity::Context{Model} context,ls::Control control,ls::Event event)
{
    Payload payload=capture_value.clone_owned()!;payload.disposed=null;defer payload.dispose();
    services::Path* storage=mem::new_array(services::Path,32);defer mem::free(storage);
    check(control.copy_file_paths(storage[:32])! == 2,"Listener copies complete entered path list during scoped Submit callback");
    check(storage[0].value()! == "C:/a.txt"&&storage[1].value()! == "D:/folder/é","Paths retain original UTF8 bytes through split event packets");
    Model value=context.read()!;if(payload.tag==1){value.parent++;}else{value.drops++;}context.set(value)!;
    escaped=control;escaped_capture=capture_value;
    check(@fault_is(payload.tree.close(),el::FRAME_BUSY)&&@fault_is(payload.tree.dispatch(event.input),el::FRAME_BUSY),"Scoped file callback cannot free/reenter its Tree");
    if(value.fail)return EXPECTED_FAILURE~;
}
fn void? over(View capture_value,entity::Context{Model} context,ls::Control control,ls::Event event)
{Model value=context.read()!;if(event.kind==ls::Kind.FILE_EXIT){value.exits++;}else{value.over++;}context.set(value)!;}
struct Fixture {gpui::App app;entity::Store{Model} store;entity::Entity{Model} model;ls::Registry listeners;el::Tree tree;input::Batch packet;uint disposed;}
fn void Fixture.init(&self)
{self.app.init()!!;self.store.init(&self.app)!!;self.model=self.store.new({})!!;self.listeners.init(&self.app)!!;self.tree.init(&self.app)!!;}
fn ls::Listener listener(Fixture* f,uint tag)
{Payload payload={tag,&f.disposed,&f.tree};return files::adopt{Model,Payload}(&f.listeners,f.model.downgrade()!!,&payload,&dropped,&can_drop)!!;}
fn void Fixture.frame(&self,bool child=true)
{
    ls::Listener parent=listener(self,1);ls::Listener drop=listener(self,2);defer parent.dispose();defer drop.dispose();
    Payload payload={0,&self.disposed,&self.tree};ls::Listener hover=capture::adopt{Model,Payload}(&self.listeners,ls::file_drag_over(),self.model.downgrade()!!,&payload,&over)!!;defer hover.dispose();
    Payload exit_payload={0,&self.disposed,&self.tree};ls::Listener exit=capture::adopt{Model,Payload}(&self.listeners,ls::file_drag_exit(),self.model.downgrade()!!,&exit_payload,&over)!!;defer exit.dispose();
    el::Element root=el::box((el::Key)1,100).column(0,0).on_file_drop(parent)!!;
    self.tree.@frame({0,0,100,100},root;el::Frame frame){
        el::Element value=el::box((el::Key)2,40).width(el::px(80)).listen(hover)!!.listen(exit)!!;
        if(child)value=value.on_file_drop(drop)!!;(void)frame.add(frame.root()!!,value)!!;frame.finish()!!;
    }!!;
}
fn void Fixture.close(&self)
{self.tree.close()!!;self.listeners.close()!!;self.model.release()!!;self.store.close()!!;self.app.close()!!;}
fn void enter(Fixture* f,ulong session=1,float x=5)
{
    f.packet.files.count=0;f.packet.files.used=0;f.packet.files.append("C:/a.txt")!!;f.packet.files.append("D:/folder/é")!!;f.packet.count=1;
    f.packet.storage[0]={.kind=input::Kind.FILE_ENTER,.x=x,.y=5,.file_window=7,.file_session=session,.file_count=2};
    (void)f.tree.dispatch_batch_event(&f.packet,0)!!;
}
fn el::EventResult? terminal(Fixture* f,input::Kind kind=input::Kind.FILE_SUBMIT,ulong session=1,float x=5)
{
    f.packet.files.count=0;f.packet.files.used=0;f.packet.storage[0]={.kind=kind,.x=x,.y=5,.file_window=7,.file_session=session};
    return f.tree.dispatch_batch_event(&f.packet,0);
}
fn void run() @noinline
{
    Fixture* f=mem::new(Fixture);f.init();f.frame();enter(f);check(f.model.read(&f.app)!!.over==1,"Entered paths route typed hover plus source left-pressed motion");
    el::FileSession* retained=f.tree.state.file_drop;f.frame();check(f.tree.state.file_drop==retained,"Current copied session survives retained re-render");
    check(terminal(f)!!.consumed&&f.model.read(&f.app)!!.drops==1&&!f.model.read(&f.app)!!.parent&&!f.tree.state.file_drop,"First eligible child consumes source bubbling drop and clears session");
    services::Path[1] small;check(@fault_is(escaped.copy_file_paths(small[..]),ls::STALE_LISTENER_SCOPE)&&@fault_is(escaped_capture.clone_owned(),ls::STALE_LISTENER_SCOPE),"Saved file callback control/capture expire with the original generic listener scope");
    check(!terminal(f)!!.consumed&&f.model.read(&f.app)!!.drops==1,"Late duplicated Submit cannot revive consumed payload");
    f.model.@update(&f.app;entity::Context{Model} value){Model model=value.read()!!;model.reject=true;value.set(model)!!;}!!;
    enter(f,2);check(!terminal(f,input::Kind.FILE_SUBMIT,2)!!.consumed&&f.model.read(&f.app)!!.can==2&&f.model.read(&f.app)!!.drops==1&&!f.model.read(&f.app)!!.parent&&!f.tree.state.file_drop,"Source can_drop rejection consumes session without calling child or falling through to parent");
    f.model.@update(&f.app;entity::Context{Model} value){Model model=value.read()!!;model.reject=false;value.set(model)!!;}!!;
    enter(f,3,90);check(terminal(f,input::Kind.FILE_SUBMIT,3,90)!!.consumed&&f.model.read(&f.app)!!.parent==1,"Clipped child does not intercept a parent-only hit");
    enter(f,4);(void)terminal(f,input::Kind.FILE_EXIT,4)!!;check(!f.tree.state.file_drop&&f.model.read(&f.app)!!.exits==1,"Exited drops copied payload and invokes typed exit route");
    enter(f,5);check(!terminal(f,input::Kind.FILE_SUBMIT,999)!!.consumed&&f.tree.state.file_drop.session==5,"Stale Submit cannot consume current payload without matching session identity");
    f.packet.storage[0]={.kind=input::Kind.FILE_ENTER,.file_window=7,.file_session=6,.file_count=33};
    check(@fault_is(f.tree.dispatch_batch_event(&f.packet,0),input::INVALID_EVENT)&&f.tree.state.file_drop.session==5,"Malformed replacement is atomic and preserves existing copied session");
    f.model.@update(&f.app;entity::Context{Model} value){Model model=value.read()!!;model.fail=true;value.set(model)!!;}!!;
    check(@fault_is(terminal(f,input::Kind.FILE_SUBMIT,5),EXPECTED_FAILURE)&&!f.tree.state.file_drop&&!el::listener_tree_busy(&f.tree),"Faulting accepted callback still releases copied session and scoped dispatch authority");
    f.close();check(f.disposed>0,"Committed copied captures release explicitly on Tree cleanup");mem::free(f);
    input::FilePaths* paths=mem::new(input::FilePaths);defer mem::free(paths);paths.append("x")!!;services::Path output=services::path("sentinel")!!;
    check(@fault_is(paths.copy(0,2,(&output)[:1]),input::INVALID_EVENT)&&output.value()!!=="sentinel","Invalid copied path range preserves caller output");
    paths.count=0;paths.used=0;char[4096] full;foreach(&byte:full)*byte='x';
    for(uint i=0;i<16;i++)paths.append((String)full[..])!!;
    check(paths.used==65536&&@fault_is(paths.append("x"),input::OVERFLOW)&&paths.count==16&&paths.used==65536,"Exact64KiB payload boundary is accepted; overflow cannot truncate or alter prior paths");
    paths.count=0;paths.used=0;for(uint i=0;i<32;i++)paths.append("x")!!;
    check(@fault_is(paths.append("y"),input::OVERFLOW)&&paths.count==32&&paths.used==32,"Independent32path limit preserves complete prior payload");
    io::printn("File-drop portable route passed: copied bounded paths, retained split sessions, source child/can-drop consumption, clips, exit, stale/malformed/fault cleanup and checked capture lifetime");
}
