module desktop_checks;
import gpui, gpui::desktop @public, gpui::entity, ui, ui::windows @public, ui::view, ui::views, ui::elements;
import platform::desktop @public, platform::wake @public, input, gpu, ownership, std::io, libc;
alias host=module gpui::desktop;
alias driver=module platform::desktop;
alias windows=module ui::windows;
alias view=module ui::view;
alias views=module ui::views;
alias entity=module gpui::entity;
alias el=module ui::elements;
excuse { OPEN_FAILED, DRAW_FAILED, KEY_FAILED, POLL_FAILED }
struct Model { uint height; }
struct Terminal
{
    uint id, width, height, polls, draws, count;
    input::Event[8] events;
    input::KeyTicket pending;
    bool closed, alive, dirty, skip_draw, fail_draw, fail_key, fail_poll;
    float last_height;
}
struct Trace
{
    host::Host* host;
    Terminal[8] terminals;
    uint opened, closed, keys, waits, timeout, texts;
    bool fail_open, wake_peer, reentrant_rejected;
    windows::AnyWindowHandle current;
    char[255] title;
    sz title_length;
}
fn void check(bool value, String message)
{
    if (!value) { io::eprintfn("DESKTOP V126 CHECK FAILED: %s",message); libc::exit(1); }
}
macro bool @fault_is(#expression, fault expected)
{
    if (catch err=#expression) return err == expected;
    return false;
}
fn void*? open(void* user, String title, uint width, uint height)
{
    Trace* trace=user;
    if (trace.fail_open) return OPEN_FAILED~;
    trace.title_length=title.len; foreach (i,byte : title) trace.title[i]=byte;
    Terminal* terminal=&trace.terminals[trace.opened++];
    *terminal={.id=trace.opened,.width=width,.height=height,.alive=true,.dirty=true}; return terminal;
}
fn void close(void* user, void* target)
{
    Trace* trace=user; Terminal* terminal=target;
    check(!terminal.closed,"Native target closes once"); terminal.closed=true; trace.closed++;
}
fn bool? poll(void* user, void* target, input::Batch* output, bool wait, uint timeout, wake::Signal signal)
{
    Trace* trace=user; Terminal* terminal=target; terminal.polls++;
    if (terminal.fail_poll) return POLL_FAILED~;
    check(!terminal.pending.present(),"Host does not poll a native target before pending key is decided");
    if (wait)
    {
        trace.waits++; trace.timeout=timeout;
        if (trace.wake_peer) { trace.wake_peer=false; trace.terminals[1].events[0]={.kind=input::Kind.TEXT,.scalar=(input::Scalar)'w'}; trace.terminals[1].count=1; }
    }
    if (!terminal.alive) return false;
    *output={.size={terminal.width,terminal.height},.dirty=terminal.dirty,.count=terminal.count};
    foreach (i,event : terminal.events[:terminal.count])
    { output.storage[i]=event; if (event.key_ticket.present()) terminal.pending=event.key_ticket; }
    terminal.count=0; terminal.dirty=false; return true;
}
fn bool? draw(void* user, void* target, gpu::Quad[] quads, char[] text, char[] images)
{
    Trace* trace=user; Terminal* terminal=target;
    check(@fault_is(trace.host.close(),host::HOST_BUSY),"Driver callback cannot close active Host");
    if (trace.current.registry && windows::access(trace.current)!!.desktop.target == target)
    { trace.reentrant_rejected=@fault_is(trace.current.remove(),windows::WINDOW_BUSY) && @fault_is(trace.current.render(),windows::WINDOW_BUSY); }
    if (terminal.fail_draw) return DRAW_FAILED~;
    if (terminal.skip_draw) return false;
    gpu::validate_scene(quads,text,images)!;
    terminal.draws++; terminal.last_height=quads.len ? quads[0].height : 0; return true;
}
fn void? key(void* user, void* target, input::KeyTicket ticket, bool consumed)
{
    Trace* trace=user; Terminal* terminal=target;
    if (terminal.fail_key) return KEY_FAILED~;
    check(ticket.window == terminal.pending.window && ticket.sequence == terminal.pending.sequence,"Native key decision stays with correct target");
    terminal.pending={}; trace.keys++;
}
fn bool? text_input(void* user, void* target, input::TextInput settings)
{
    Trace* trace=user; trace.texts++; return false;
}
fn driver::Driver ops(Trace* trace) => {trace,&open,&close,&poll,&draw,&key,&text_input,null,null};
fn void? render(entity::Context{Model} value, el::ComposeContext context)
{
    Model model=value.read()!;
    (void)context.add(el::box((el::Key)3,(float)model.height).bg(ui::rgb(0xffffff)))!;
}
fn void run()
{
    gpui::App app; app.init()!!;
    entity::Store{Model} store; store.init(&app)!!;
    views::Registry erased; erased.init(&app)!!;
    entity::Entity{Model} model=store.new({12})!!;
    view::View{Model} root=view::adopt{Model}(&app,&model,&render)!!;
    views::AnyView prepared=view::erase{Model}(&erased,&root)!!;
    host::Host desktop; Trace* trace=mem::new(Trace); defer mem::free(trace); trace.host=&desktop;
    host::init_driver(&desktop,&app,ops(trace))!!;
    host::RoutedBatch* batch=mem::new(host::RoutedBatch); defer mem::free(batch);
    check(desktop.next(batch,false)!! == host::Step.EMPTY,"Empty Host returns without waiting");
    trace.fail_open=true;
    check(@fault_is(desktop.open(&prepared),OPEN_FAILED) && prepared.registry && !desktop.state.windows.count,"Failed native open preserves caller root and unwinds CPU record"); trace.fail_open=false;
    views::AnyView second_root=prepared.clone()!!;
    windows::AnyWindowHandle a=desktop.open(&prepared,"First café",100,80)!!;
    windows::AnyWindowHandle b=desktop.open(&second_root,"Second",120,90)!!;
    check(!prepared.registry && !second_root.registry && trace.opened == 2,"Native admission transfers each root explicitly");
    check(desktop.next(batch,false)!! == host::Step.INPUT && batch.window.id.equals(a.id),"First native batch carries exact shared window identity");
    check(desktop.next(batch,false)!! == host::Step.INPUT && batch.window.id.equals(b.id),"Round-robin scan admits other dirty target");
    trace.current=a;
    check(desktop.draw()!! == 2 && trace.terminals[0].last_height == 12 && trace.reentrant_rejected,"Actual shared root scene reaches both private drivers with lifecycle guards"); trace.current={};
    check(desktop.draw()!! == 0,"Clean native targets do not redraw");
    trace.terminals[0].events[0]={.kind=input::Kind.KEY_DOWN,.key=input::Key.F5,.key_ticket={1,1}}; trace.terminals[0].count=1;
    trace.terminals[1].events[0]={.kind=input::Kind.TEXT,.scalar=(input::Scalar)'B'}; trace.terminals[1].count=1;
    check(desktop.next(batch,false)!! == host::Step.INPUT && batch.window.id.equals(a.id) && batch.input.storage[0].key_ticket.sequence == 1,"Routed key packet preserves explicit translation ticket");
    check(desktop.next(batch,false)!! == host::Step.INPUT && batch.window.id.equals(b.id),"Pending key in one window does not block other window input");
    check(@fault_is(desktop.next(batch,false),input::KEY_PENDING),"All-idle scan reports unresolved key without blocking wait");
    check(@fault_is(desktop.key_decision(b,{1,1},true),input::STALE_KEY),"Foreign key ack cannot change another target");
    trace.terminals[0].fail_key=true;
    check(@fault_is(desktop.key_decision(a,{1,1},true),KEY_FAILED) && windows::access(a)!!.desktop.pending.present(),"Failed native key decision keeps pending ticket"); trace.terminals[0].fail_key=false;
    desktop.key_decision(a,{1,1},true)!!;
    check(@fault_is(desktop.key_decision(a,{1,1},true),input::STALE_KEY) && trace.keys == 1,"Duplicate key decision rejects");
    check(!desktop.text_input(a,{})!! && trace.texts == 1,"IME availability remains a typed optional capability");
    trace.terminals[0].width=150; trace.terminals[0].dirty=true;
    check(desktop.next(batch,false)!! == host::Step.INPUT && a.info()!!.bounds.width == 150,"Native dimensions update correct shared viewport");
    trace.terminals[0].skip_draw=true;
    check(desktop.draw()!! == 0 && windows::access(a)!!.desktop.needs_present,"False presentation retains committed scene for retry");
    trace.terminals[0].skip_draw=false; trace.terminals[0].fail_draw=true;
    check(@fault_is(desktop.draw(),DRAW_FAILED) && windows::access(a)!!.desktop.needs_present,"Presentation fault preserves retry and clears Host busy guard"); trace.terminals[0].fail_draw=false;
    check(desktop.draw()!! == 1,"Pending presentation retries without rebuilding a clean tree");
    trace.terminals[0].width=0; trace.terminals[0].height=0; trace.terminals[0].dirty=true;
    check(desktop.next(batch,false)!! == host::Step.INPUT && desktop.draw()!! == 0,"Zero native viewport defers drawing");
    trace.terminals[0].width=100; trace.terminals[0].height=80; trace.terminals[0].dirty=true;
    check(desktop.next(batch,false)!! == host::Step.INPUT && desktop.draw()!! == 1,"Restored viewport renders and presents again");
    (void)app.take_redraw()!!; trace.wake_peer=true;
    check(desktop.next(batch,true,17)!! == host::Step.INPUT && batch.window.id.equals(b.id) && trace.waits == 1 && trace.timeout == 17,"One bounded thread wait rescans other windows on wake");
    host::Host moved=desktop;
    check(@fault_is(moved.close(),host::HOST_MOVED),"Moved desktop Host cannot own its embedded registry");
    trace.terminals[0].fail_poll=true;
    check(@fault_is(desktop.next(batch,false),POLL_FAILED) && !desktop.state.busy && !windows::access(a)!!.desktop_busy,"Poll failure expires host/target busy guards"); trace.terminals[0].fail_poll=false;
    // Fake native close is observed independently of shared direct removal.
    trace.terminals[0].alive=false;
    check(desktop.next(batch,false)!! == host::Step.CLOSED && batch.window.id.equals(a.id),"Native close reports original identity and retires only that shared window");
    check(trace.closed == 1 && @fault_is(a.info(),windows::STALE_WINDOW) && b.info()!!.root_type == Model,"Native removal releases matching target and leaves other window live");
    views::AnyView third=b.root_clone()!!; windows::AnyWindowHandle c=desktop.open(&third,"Third")!!;
    c.remove()!!;
    check(trace.closed == 2 && @fault_is(c.info(),windows::STALE_WINDOW),"Direct shared removal releases attached renderer immediately");
    desktop.close()!!;
    check(b.registry == &desktop.windows && !desktop.state,"Closed Host keeps registry tombstone in stable caller-owned storage after freeing scratch state");
    check(trace.closed == 3 && @fault_is(b.info(),windows::REGISTRY_CLOSED) && @fault_is(desktop.draw(),host::HOST_CLOSED),"Host teardown releases remaining native/root/tree owners exactly once");
    erased.close()!!; store.close()!!; app.close()!!;
    io::printn("Desktop V126 checks passed with fake private driver: native ownership admission, fair routed batches/key gates, bounded wake rescans, resize/presentation retry and close/provenance guards");
}
