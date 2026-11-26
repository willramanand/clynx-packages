module app_window_checks;
import gpui @public,gpui::entity,ui,ui::elements,ui::view,ui::views,ui::windows @public,ui::window;
import std::io,libc,ownership;
alias w=module ui::windows;alias e=module ui::elements;
struct Model { uint value; }
struct Other { uint value; }
struct Fixture
{
    gpui::App app;
    gpui::entity::Store{Model} models;
    gpui::entity::Store{Other} others;
    gpui::entity::Entity{Model} model;
    gpui::entity::Entity{Other} other;
    ui::views::Registry views,second_views;
    w::Registry first,second;
}
fn void check(bool value,String message)
{ if(!value){io::eprintfn("APP WINDOWS FAILED: %s",message);libc::exit(1);} }
macro bool @fault_is(#expression,fault expected)
{ if(catch error=#expression)return error==expected;return false; }
fn void? render(gpui::entity::Context{Model} model,e::ComposeContext builder)
{ (void)builder.add(e::box((e::Key)1,10))!; }
fn void? render_other(gpui::entity::Context{Other} model,e::ComposeContext builder) {}
fn w::AnyWindowHandle Fixture.open(&self,w::Registry* registry)
{
    ui::view::View{Model} root=ui::view::clone_entity{Model}(&self.app,self.model,&render)!!;
    ui::views::Registry* erased_registry=registry==&self.second ? &self.second_views : &self.views;
    ui::views::AnyView erased=ui::view::erase{Model}(erased_registry,&root)!!;
    return registry.create(&erased)!!;
}
fn void Fixture.init(&self)
{
    self.app.init()!!;self.models.init(&self.app)!!;self.others.init(&self.app)!!;
    self.model=self.models.new({1})!!;self.other=self.others.new({2})!!;
    self.views.init(&self.app)!!;self.second_views.init(&self.app)!!;self.first.init(&self.app)!!;self.second.init(&self.app)!!;
}
fn void Fixture.close(&self)
{
    self.first.remove_all()!!;self.second.remove_all()!!;self.first.close()!!;self.second.close()!!;
    self.views.close()!!;self.second_views.close()!!;self.model.release()!!;self.other.release()!!;self.models.close()!!;self.others.close()!!;self.app.close()!!;
}
fn void run()
{
    Fixture* f=mem::new(Fixture);defer mem::free(f);f.init();
    w::AnyWindowHandle[66] output;
    check(!f.app.window_count()!! && !f.app.windows(output[:0])!!,"Empty App supports zero-capacity output");
    w::AnyWindowHandle a=f.open(&f.first);
    w::AnyWindowHandle b=f.open(&f.second);
    w::AnyWindowHandle c=f.open(&f.first);
    check(f.app.window_count()!!==3 && f.app.windows(output[..])!!==3,"Snapshot includes all retained registries");
    check(output[0].id.equals(a.id) && output[1].id.equals(c.id) && output[2].id.equals(b.id),"Ordering is deterministic across registry and window slots");
    check(!output[3].registry,"Successful fill preserves unused caller storage");
    w::AnyWindowHandle sentinel=output[0];
    output[0]=b;output[1]=b;
    check(@fault_is(f.app.windows(output[:2]),gpui::CAPACITY) && output[0].id.equals(b.id) && output[1].id.equals(b.id),"Insufficient capacity leaves all caller output unchanged");
    ui::view::View{Other} other_root=ui::view::clone_entity{Other}(&f.app,f.other,&render_other)!!;
    ui::views::AnyView erased=ui::view::erase{Other}(&f.views,&other_root)!!;
    (void)a.replace_root(&erased)!!;
    check(f.app.windows(output[..])!!==3 && output[0].state_type==Other,"Snapshot reports current root type after replacement");
    check(@fault_is(ui::window::downcast{Model}(output[0]),w::TYPE_MISMATCH),"Current erased root type protects typed downcast");
    (void)ui::window::downcast{Other}(output[0])!!;
    a.remove()!!;
    check(@fault_is(sentinel.info(),w::STALE_WINDOW),"Copied snapshot does not retain removed Window");
    w::AnyWindowHandle replacement=f.open(&f.first);
    check(replacement.id.slot==sentinel.id.slot && replacement.id.generation!=sentinel.id.generation,"Reused slots preserve generation checks");
    // Cross the per-registry limit to verify App output is not limited to one
    // registry's 64 records. The caller chooses the output capacity.
    for(uint i=0;i<62;i++)(void)f.open(&f.first);
    check(f.app.window_count()!!==65 && f.app.windows(output[..])!!==65,"App enumeration spans more than 64 Windows");
    output[0]=b;
    ui::views::AnyView saved_root=f.second.slots[0].record.root;f.second.slots[0].record.root={};
    check(@fault_is(f.app.windows(output[..]),ownership::STALE_HANDLE) && output[0].id.equals(b.id),"Later invalid root leaves earlier output unchanged");f.second.slots[0].record.root=saved_root;
    output[0]=b;f.second.mutating=true;
    check(@fault_is(f.app.windows(output[..]),w::WINDOW_BUSY) && output[0].id.equals(b.id),"Busy later registry rejects before writing earlier results");f.second.mutating=false;
    f.second.closed=true;
    check(@fault_is(f.app.windows(output[..]),w::REGISTRY_CLOSED) && output[0].id.equals(b.id),"Closed registered header is checked before publication");f.second.closed=false;
    f.second.anchor=&f.first;
    check(@fault_is(f.app.windows(output[..]),w::REGISTRY_MOVED),"Moved registry header rejects snapshot");f.second.anchor=&f.second;
    f.second.app_identity++;
    check(@fault_is(f.app.windows(output[..]),gpui::WRONG_APP),"Stale registry App generation rejects snapshot");f.second.app_identity--;
    gpui::App* foreign_app=mem::new(gpui::App);foreign_app.init()!!;
    w::Registry foreign;foreign.init(foreign_app)!!;
    gpui::InvalidationSink saved_sink=f.app.window_sinks[f.second.sink];f.app.window_sinks[f.second.sink].state=&foreign;
    check(@fault_is(f.app.windows(output[..]),gpui::WRONG_APP) && output[0].id.equals(b.id),"Foreign live registry cannot enter the App snapshot");f.app.window_sinks[f.second.sink]=saved_sink;
    foreign.close()!!;foreign_app.close()!!;mem::free(foreign_app);
    uint thread=f.app.thread;f.app.thread++;
    check(@fault_is(f.app.window_count(),gpui::WRONG_THREAD),"App ownership is checked before traversal");f.app.thread=thread;
    gpui::App* moved=mem::new(gpui::App);*moved=f.app;
    check(@fault_is(moved.windows(output[..]),gpui::APP_MOVED),"Copied App owner has no enumeration authority");mem::free(moved);
    f.first.remove_all()!!;f.second.remove_all()!!;
    check(!f.app.window_count()!! && !f.app.windows(output[:0])!!,"Removed Windows disappear while snapshots remain nonowning");
    f.close();
    check(@fault_is(f.app.windows(output[..]),gpui::APP_CLOSED),"Closed App rejects cached access");
    io::printfn("Application retained Window enumeration focused checks passed");
}
