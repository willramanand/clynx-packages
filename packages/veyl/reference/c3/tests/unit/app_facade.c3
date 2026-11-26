module app_facade_checks;
import gpui @public, platform::application @public, platform::application::callbacks, platform::application::callback_values;
import ui, ui::view, ui::views, ui::windows @public, ui::elements, gpui::entity, std::io, libc;
alias app=module platform::application;
alias w=module ui::windows;
alias e=module ui::elements;
excuse { FAKE_FAILURE }
fn void check(bool valid,String message) { if (!valid) { io::eprintfn("APP FACADE CHECK FAILED: %s",message); libc::exit(1); } }
macro bool @fault_is(#expression,fault expected) { if (catch error=#expression) return error==expected; return false; }
fn bool same(String a,String b) => app::same_text(a,b);

struct Fake
{
    uint restarts,quits,identities,toast_opens,toast_shows,toast_hides,toast_releases,idle_opens,idle_closes,beeps,commits,aborts,shutdowns;
    char[512] restart_path; char[16384] restart_arguments; uint restart_path_length,restart_arguments_length;
    char[256] identity; uint identity_length; bool packaged,fail_restart;
    int layout_result,auto_hide; app::RawLayout layout; ulong layout_serial;
    char[4096] xml; uint xml_length; char[16] tag; void*[4] toasts; void* last_hidden;
    char[4] idle_tokens;
    app::RawResponse[8] responses; uint response_count,response_head; bool response_overflow;
    app::RawRemoved removed;
    char[8192] links; uint link_used; String[8] recent_arguments,recent_descriptions,recent_titles; uint recent_count;
    String[8] task_arguments,task_descriptions,task_titles; uint task_count;
    app::CallbackKind[8] power_events; uint power_count,power_head; app::PowerMode mode; uint power_opens,power_closes;
}
Fake fake;
fn void? quit_post() { fake.quits++; }
fn void? fake_restart(String path,String arguments)
{
    if (fake.fail_restart) return FAKE_FAILURE~;
    fake.restarts++;
    fake.restart_path[:path.len]=path[..]; fake.restart_path_length=(uint)path.len;
    fake.restart_arguments[:arguments.len]=arguments[..]; fake.restart_arguments_length=(uint)arguments.len;
}
fn int fake_layout(app::RawLayout* output) { *output=fake.layout; return fake.layout_result; }
fn ulong fake_layout_serial() => fake.layout_serial;
fn int fake_auto_hide() => fake.auto_hide;
fn bool fake_packaged() => fake.packaged;
fn void? fake_identity(String identifier)
{ fake.identities++; fake.identity[:identifier.len]=identifier[..]; fake.identity_length=(uint)identifier.len; }
fn void*? fake_idle_open(String reason) { return &fake.idle_tokens[fake.idle_opens++%4]; }
fn void fake_idle_close(void* request) { fake.idle_closes++; }
fn void fake_beep() { fake.beeps++; }
fn void? fake_toast_open(bool packaged,String identifier,String name) { fake.toast_opens++; }
fn void*? fake_toast_show(String xml,String tag)
{
    check(xml.len<=fake.xml.len && tag.len==16,"toast packet bounded");
    fake.xml[:xml.len]=xml[..]; fake.xml_length=(uint)xml.len; fake.tag[..]=tag[..];
    return &fake.toasts[fake.toast_shows++%4];
}
fn void? fake_toast_hide(void* toast) { fake.toast_hides++; fake.last_hidden=toast; }
fn void fake_toast_release(void* toast) { fake.toast_releases++; }
fn uint? fake_response_count()
{
    if (fake.response_overflow) { fake.response_overflow=false; return app::EVENT_QUEUE_FULL~; }
    return fake.response_count-fake.response_head;
}
fn void? fake_response_next(app::RawResponse* output) { *output=fake.responses[fake.response_head++]; }
fn void*? fake_jump_begin(app::RawRemoved* output) { *output=fake.removed; return &fake; }
fn String keep(String value)
{
    check(fake.link_used+value.len<=fake.links.len,"fake link storage");
    fake.links[fake.link_used:value.len]=value[..];
    String copy=(String)fake.links[fake.link_used:value.len]; fake.link_used+=(uint)value.len; return copy;
}
fn void? fake_jump_commit(void* list,app::JumpLink[] recent,app::JumpLink[] tasks)
{
    fake.commits++; fake.link_used=0; fake.recent_count=(uint)recent.len; fake.task_count=(uint)tasks.len;
    foreach (i,link : recent)
    {
        check(link.folder_icon==1,"recent folders use the folder icon");
        fake.recent_arguments[i]=keep((String)link.arguments[:link.arguments_length]);
        fake.recent_descriptions[i]=keep((String)link.description[:link.description_length]);
        fake.recent_titles[i]=keep((String)link.title[:link.title_length]);
    }
    foreach (i,link : tasks)
    {
        check(link.folder_icon==0,"tasks use the executable icon");
        fake.task_arguments[i]=keep((String)link.arguments[:link.arguments_length]);
        fake.task_descriptions[i]=keep((String)link.description[:link.description_length]);
        fake.task_titles[i]=keep((String)link.title[:link.title_length]);
    }
}
fn void fake_jump_abort(void* list) { fake.aborts++; }
fn void fake_shutdown() { fake.shutdowns++; }
fn void*? power_open() { fake.power_opens++; return &fake; }
fn void power_close(void* source) { fake.power_closes++; }
fn uint? power_count(void* source) => fake.power_count-fake.power_head;
fn app::CallbackKind? power_next(void* source) => fake.power_events[fake.power_head++];
fn app::PowerMode? power_mode(void* source) => fake.mode;
fn app::FacadeDriver driver() => {
    &fake_restart,&fake_layout,&fake_layout_serial,&fake_auto_hide,&fake_packaged,&fake_identity,&fake_idle_open,&fake_idle_close,&fake_beep,
    &fake_toast_open,&fake_toast_show,&fake_toast_hide,&fake_toast_release,&fake_response_count,&fake_response_next,
    &fake_jump_begin,&fake_jump_commit,&fake_jump_abort,&fake_shutdown,&power_mode };
fn app::PowerDriver power() => {&power_open,&power_close,&power_count,&power_next};

struct Trace { app::CallbackKind[16] kinds; gpui::action::Id[16] actions; uint count; app::NotificationResponse response; bool fail,restart_in_handler,quit_in_handler,flush_in_handler,restarted,quit; }
Trace trace;
struct Probe { Trace* trace; }
fn bool? on_event(callback_values::View{Probe} view,app::Runtime* runtime,app::Event event)
{
    Trace* t=view.read()!.trace;
    t.kinds[t.count]=event.kind; t.actions[t.count++]=event.action;
    if (event.kind==app::CallbackKind.NOTIFICATION_RESPONSE) t.response=runtime.notification_response()!;
    if (t.restart_in_handler && event.kind!=app::CallbackKind.RESTART) { t.restarted=runtime.restart()!; if (t.flush_in_handler) (void)runtime.app.flush()!; }
    if (t.quit_in_handler) { t.quit=runtime.request_quit()!; if (t.flush_in_handler) (void)runtime.app.flush()!; }
    if (t.fail) { t.fail=false; return FAKE_FAILURE~; }
    return false;
}
fn void units(ushort[] output,String ascii) { foreach (i,c : ascii) output[i]=c; }
fn void subscribe(app::Runtime* runtime,app::CallbackKind kind) { (void)callbacks::subscribe{Probe}(runtime,kind,{&trace},&on_event)!!; }
fn void open(gpui::App* core,app::Runtime* runtime)
{
    fake={}; trace={}; fake.auto_hide=-1; *core={}; *runtime={};
    core.init()!!; app::init_driver(runtime,core,&quit_post,power(),driver())!!;
}
fn void shut(gpui::App* core,app::Runtime* runtime)
{
    if (runtime.status()!!.phase==app::Phase.RUNNING) runtime.finish()!!;
    runtime.close()!!; core.close()!!;
}

fn void encoding()
{
    char[256] output;
    check(app::encode_restart_arguments({},&output)!!==0,"Empty restart arguments encode to empty");
    usz length=app::encode_restart_arguments({"--user-data-dir","C:\\Zed Data"},&output)!!;
    check(same((String)output[:length],"\"--user-data-dir\" \"C:\\Zed Data\""),"Pinned vector: quoted arguments with spaces");
    length=app::encode_restart_arguments({"C:\\"},&output)!!;
    check(same((String)output[:length],"\"C:\\\\\""),"Pinned vector: trailing backslash doubled before closing quote");
    length=app::encode_restart_arguments({"a\\\"b"},&output)!!;
    check(same((String)output[:length],"\"a\\\\\\\"b\""),"Backslashes before a quote double plus escape");
    // Mitigations: NUL, invalid UTF-8, count, per-argument and total bounds.
    check(@fault_is(app::encode_restart_arguments({"a\0b"},&output),app::INVALID_ARGUMENT),"Restart argument with embedded NUL rejected");
    char[2] invalid={0xc3,0x28};
    check(@fault_is(app::encode_restart_arguments({(String)invalid[..]},&output),app::INVALID_ARGUMENT),"Restart argument with invalid UTF-8 rejected");
    String[65] many; foreach (&item : many) *item="x";
    char[16384] big;
    check(@fault_is(app::encode_restart_arguments(many[..],&big),app::LIMIT_EXCEEDED),"More than 64 restart arguments rejected");
    char[4097] long_argument; foreach (&c : long_argument) *c='a';
    check(@fault_is(app::encode_restart_arguments({(String)long_argument[..]},&big),app::LIMIT_EXCEEDED),"Restart argument over 4096 bytes rejected");
    char[4096] slashes; foreach (&c : slashes) *c='\\';
    String s=(String)slashes[..];
    check(@fault_is(app::encode_restart_arguments({s,s},&big),app::LIMIT_EXCEEDED),"Encoded restart arguments bounded by output");
}
fn void utf16()
{
    char[16] output;
    ushort[2] pair={0xd83d,0xde00};
    check(app::utf16_to_utf8(pair[..],&output)!!==4 && output[0]==0xf0 && output[3]==0x80,"Surrogate pair decodes to one 4-byte scalar");
    ushort[1] high={0xd800}; ushort[2] high_text={0xd800,'a'}; ushort[1] low={0xdc00}; ushort[3] nul={'a',0,'b'};
    check(@fault_is(app::utf16_to_utf8(high[..],&output),app::INVALID_ARGUMENT),"Trailing high surrogate rejected");
    check(@fault_is(app::utf16_to_utf8(high_text[..],&output),app::INVALID_ARGUMENT),"High surrogate without low rejected");
    check(@fault_is(app::utf16_to_utf8(low[..],&output),app::INVALID_ARGUMENT),"Unpaired low surrogate rejected");
    check(@fault_is(app::utf16_to_utf8(nul[..],&output),app::INVALID_ARGUMENT),"Embedded NUL rejected");
    ushort[17] long_units; foreach (&u : long_units) *u='a';
    check(@fault_is(app::utf16_to_utf8(long_units[..],&output),app::LIMIT_EXCEEDED),"UTF-16 decode bounded by output");
}
fn void restart()
{
    gpui::App core; app::Runtime runtime; open(&core,&runtime);
    subscribe(&runtime,app::CallbackKind.RESTART);
    check(@fault_is(runtime.restart(),app::INVALID_PHASE),"Restart requires a started Runtime");
    check(@fault_is(runtime.set_restart_path("C:\\a\nb.exe"),app::INVALID_ARGUMENT),"Restart path with a line break rejected");
    check(@fault_is(runtime.set_restart_path("C:\\a\0.exe"),app::INVALID_ARGUMENT),"Restart path with NUL rejected");
    check(@fault_is(runtime.set_restart_path("C:\\App\\launch.cmd"),app::INVALID_ARGUMENT),"Restart .cmd path rejected (cmd re-parses arguments)");
    check(@fault_is(runtime.set_restart_path("C:\\App\\launch.bat"),app::INVALID_ARGUMENT),"Restart .bat path rejected");
    check(@fault_is(runtime.set_restart_path("exe"),app::INVALID_ARGUMENT),"Restart path without .exe rejected");
    runtime.set_restart_path("C:\\App\\APP.EXE")!!;
    runtime.set_restart_path("C:\\App\\app.exe")!!;
    runtime.set_restart_arguments({"--flag","two words"})!!;
    check(@fault_is(runtime.set_restart_arguments({"bad\0"}),app::INVALID_ARGUMENT),"Rejected arguments are reported");
    runtime.start()!!;
    check(runtime.restart()!! && trace.count==1 && trace.kinds[0]==app::CallbackKind.RESTART,"Restart notifies observers first");
    check(!runtime.restart()!! && trace.count==1,"Pending restart coalesces");
    check(!fake.restarts && !fake.quits,"Spawn waits for the deferred flush");
    (void)core.flush()!!;
    check(fake.restarts==1 && fake.quits==1 && runtime.status()!!.quit_posted,"Deferred spawn then posts quit");
    check(same((String)fake.restart_path[:fake.restart_path_length],"C:\\App\\app.exe"),"Restart path forwarded");
    check(same((String)fake.restart_arguments[:fake.restart_arguments_length],"\"--flag\" \"two words\""),"Earlier valid arguments survive a rejected update");
    check(!runtime.restart()!!,"Restart after quit is a no-op");
    shut(&core,&runtime);
    open(&core,&runtime); runtime.start()!!; fake.fail_restart=true;
    check(runtime.restart()!!,"Restart scheduled");
    check(@fault_is(core.flush(),FAKE_FAILURE) && !fake.quits && runtime.status()!!.last_error==FAKE_FAILURE,"Failed spawn reports and does not quit");
    shut(&core,&runtime);
    open(&core,&runtime); runtime.start()!!;
    check(runtime.restart()!!,"Restart scheduled before close");
    runtime.finish()!!; runtime.close()!!;
    (void)core.flush(); check(!fake.restarts,"Close cancels a pending restart");
    core.close()!!;

    // Pinned restart works from any action handler: observers wait for the spawn.
    open(&core,&runtime); subscribe(&runtime,app::CallbackKind.COMMAND); subscribe(&runtime,app::CallbackKind.RESTART);
    app::DockMenuItem[1] menu={{"Restart",(gpui::action::Id)3}};
    runtime.update_jump_list(menu[..],{})!!; runtime.start()!!;
    trace.restart_in_handler=true; runtime.perform_dock_menu_action(0)!!;
    check(runtime.poll_events()!!==1 && trace.restarted && trace.count==1,"Restart accepted inside a COMMAND callback");
    (void)core.flush()!!;
    check(trace.count==2 && trace.kinds[1]==app::CallbackKind.RESTART && fake.restarts==1 && fake.quits==1,"Deferred observers run, then spawn and quit");
    shut(&core,&runtime);
    open(&core,&runtime); subscribe(&runtime,app::CallbackKind.COMMAND); subscribe(&runtime,app::CallbackKind.RESTART);
    runtime.update_jump_list(menu[..],{})!!; runtime.start()!!;
    trace.restart_in_handler=true; trace.flush_in_handler=true; runtime.perform_dock_menu_action(0)!!;
    check(runtime.poll_events()!!==1 && trace.restarted && !fake.restarts && !runtime.status()!!.last_error,"Spawn flushed inside a callback is kept, not dropped");
    trace.restart_in_handler=false;
    (void)runtime.poll_events()!!;
    check(fake.restarts==1 && fake.quits==1 && trace.count==2 && trace.kinds[1]==app::CallbackKind.RESTART,"Kept spawn finishes on the next poll");
    shut(&core,&runtime);
    // A restart requested during a failed launch is cancelled with it.
    open(&core,&runtime); subscribe(&runtime,app::CallbackKind.LAUNCH);
    trace.restart_in_handler=true; trace.fail=true;
    check(@fault_is(runtime.start(),FAKE_FAILURE) && trace.restarted,"Launch callback requested restart, then failed");
    check(!runtime.state.facade.restart_pending,"Failed start cancels the pending restart");
    (void)core.flush(); check(!fake.restarts && !fake.quits,"Failed start never spawns");
    runtime.close()!!; core.close()!!;
    // close_facade cancels on its own (no finish first).
    open(&core,&runtime); runtime.start()!!;
    check(runtime.restart()!!,"Restart scheduled before facade close");
    app::close_facade(runtime.state)!!;
    check(!@fault_is(core.flush(),app::CLOSED) && !fake.restarts && fake.shutdowns==1,"Facade close cancels the pending restart (no stale spawn)");
    shut(&core,&runtime);
}
// Pinned App::quit works from any action handler, even when effects flush inside it.
fn void quit_in_callback()
{
    gpui::App core; app::Runtime runtime; open(&core,&runtime); subscribe(&runtime,app::CallbackKind.COMMAND);
    app::DockMenuItem[1] menu={{"Quit",(gpui::action::Id)4}};
    runtime.update_jump_list(menu[..],{})!!; runtime.start()!!;
    trace.quit_in_handler=true; trace.flush_in_handler=true; runtime.perform_dock_menu_action(0)!!;
    check(runtime.poll_events()!!==1 && trace.quit && !fake.quits && runtime.status()!!.quit_requested,"Quit flushed inside a COMMAND callback is kept, not dropped");
    trace.quit_in_handler=false;
    (void)runtime.poll_events()!!;
    check(fake.quits==1 && runtime.status()!!.quit_posted && !runtime.status()!!.quit_requested,"Kept quit posts on the next poll");
    shut(&core,&runtime);
}
fn void shared_shutdown()
{
    gpui::App core_a; app::Runtime a; open(&core_a,&a);
    gpui::App core_b; app::Runtime b; core_b.init()!!; app::init_driver(&b,&core_b,&quit_post,power(),driver())!!;
    a.close()!!;
    check(!fake.shutdowns,"Process-wide native facade survives while another Runtime is open");
    b.close()!!;
    check(fake.shutdowns==1,"Last Runtime shuts the native facade once");
    core_a.close()!!; core_b.close()!!;
}
fn void toast_limits()
{
    gpui::App core; app::Runtime runtime; open(&core,&runtime);
    runtime.set_app_identity("Company.App","App")!!;
    app::NotificationAction[1] action={{"a\"'<&>","It's"}};
    runtime.show_system_notification({"x","t","b",action[..]})!!;
    check(same((String)fake.xml[:fake.xml_length],"<toast><visual><binding template=\"ToastGeneric\"><text>t</text><text>b</text></binding></visual><actions><action content=\"It&apos;s\" arguments=\"a&quot;&apos;&lt;&amp;&gt;\"/></actions><audio silent=\"true\"/></toast>"),"Action id attribute and apostrophes escaped");
    runtime.dismiss_system_notification("x")!!;
    fake.toast_hides=0; fake.toast_releases=0; fake.toast_shows=0;
    for (uint i=0;i<=app::ACTIVE_NOTIFICATION_LIMIT;i++)
    {
        char[3] tag={'e',(char)('0'+i/10),(char)('0'+i%10)};
        runtime.show_system_notification({(String)tag[..],"t","b",{}})!!;
    }
    check(fake.toast_shows==app::ACTIVE_NOTIFICATION_LIMIT+1 && fake.toast_releases==1 && !fake.toast_hides,"Toast past 32 evicts the oldest handle without hiding it");
    runtime.dismiss_system_notification("e00")!!;
    check(!fake.toast_hides,"Evicted toast is no longer tracked");
    runtime.dismiss_system_notification("e01")!!;
    check(fake.toast_hides==1,"Next-oldest toast still tracked");
    shut(&core,&runtime);
}
fn void layout()
{
    gpui::App core; app::Runtime runtime; open(&core,&runtime);
    app::KeyboardLayout value=runtime.keyboard_layout()!!;
    check(same(value.id(),"unknown") && same(value.name(),"unknown"),"Layout failure is unknown/unknown");
    fake.layout_result=1; units(&fake.layout.id,"00000409"); fake.layout.id_length=8; units(&fake.layout.name,"US"); fake.layout.name_length=2;
    value=runtime.keyboard_layout()!!;
    check(same(value.id(),"00000409") && same(value.name(),"US"),"Layout id and name decoded");
    fake.layout.name[0]=0xd800;
    check(same(runtime.keyboard_layout()!!.id(),"unknown"),"Invalid UTF-16 layout name falls back to unknown");
    fake.layout.name[0]='U'; fake.layout.name[1]=0;
    check(same(runtime.keyboard_layout()!!.id(),"unknown"),"Layout name with NUL falls back to unknown");
    fake.layout.name[1]='S'; fake.layout.id_length=17;
    check(same(runtime.keyboard_layout()!!.id(),"unknown"),"Oversized raw layout length rejected");
    fake.layout.id_length=8; fake.layout_result=2;
    check(same(runtime.keyboard_layout()!!.name(),"unknown"),"Missing layout name is unknown like pinned");
    subscribe(&runtime,app::CallbackKind.KEYBOARD_LAYOUT_CHANGE);
    runtime.start()!!;
    check(runtime.poll_events()!!==0 && !trace.count,"No layout notification without a change");
    fake.layout_serial+=2;
    check(runtime.poll_events()!!==1 && trace.count==1 && trace.kinds[0]==app::CallbackKind.KEYBOARD_LAYOUT_CHANGE,"Layout changes coalesce into one notification");
    check(runtime.poll_events()!!==0,"Layout change delivered once");
    shut(&core,&runtime);
}
fn void identity_and_toasts()
{
    gpui::App core; app::Runtime runtime; open(&core,&runtime);
    app::SystemNotification note={"build","<a&b>","done",{}};
    check(@fault_is(runtime.show_system_notification(note),app::MISSING_APP_IDENTITY) && !fake.toast_opens,"Unpackaged toast without identity never touches the registry/notifier");
    check(@fault_is(runtime.set_app_identity("Company\\App","App"),app::INVALID_ARGUMENT),"AUMID with backslash rejected (registry path)");
    check(@fault_is(runtime.set_app_identity("Company.App\0","App"),app::INVALID_ARGUMENT),"AUMID with NUL rejected");
    check(@fault_is(runtime.set_app_identity("Company.\x01App","App"),app::INVALID_ARGUMENT),"AUMID with control rejected");
    check(@fault_is(runtime.set_app_identity("","App"),app::INVALID_ARGUMENT),"Empty AUMID rejected");
    char[129] long_id; foreach (&c : long_id) *c='a';
    check(@fault_is(runtime.set_app_identity((String)long_id[..],"App"),app::LIMIT_EXCEEDED),"AUMID over 128 UTF-16 units rejected");
    check(!fake.identities,"Rejected identities never reach the OS");
    runtime.set_app_identity("Company.App","App")!!;
    check(fake.identities==1 && same((String)fake.identity[:fake.identity_length],"Company.App"),"Valid AUMID applied");
    note.actions={{"open","Open \"it\""}};
    runtime.show_system_notification(note)!!;
    check(fake.toast_opens==1 && fake.toast_shows==1,"First toast opens the notifier once");
    check(same((String)fake.xml[:fake.xml_length],"<toast><visual><binding template=\"ToastGeneric\"><text>&lt;a&amp;b&gt;</text><text>done</text></binding></visual><actions><action content=\"Open &quot;it&quot;\" arguments=\"open\"/></actions><audio silent=\"true\"/></toast>"),"Toast XML matches pinned shape with escaping");
    char[16] hashed=app::hash_tag("build");
    char[16] other=app::hash_tag("build2");
    check(same((String)fake.tag[..],(String)hashed[..]) && !same((String)hashed[..],(String)other[..]),"Tag hashed to 16 hex digits");
    foreach (c : hashed) check((c>='0' && c<='9') || (c>='a' && c<='f'),"Hashed tag is lowercase hex");
    app::SystemNotification bad=note; bad.title="a\0b";
    check(@fault_is(runtime.show_system_notification(bad),app::INVALID_ARGUMENT),"Toast title with NUL rejected");
    bad=note; bad.body="a\x07b";
    check(@fault_is(runtime.show_system_notification(bad),app::INVALID_ARGUMENT),"Toast body with control rejected");
    bad=note; bad.tag="t\nx";
    check(@fault_is(runtime.show_system_notification(bad),app::INVALID_ARGUMENT),"Toast tag with line break rejected");
    app::NotificationAction[6] actions; foreach (&a : actions) *a={"x","y"};
    bad=note; bad.actions=actions[..];
    check(@fault_is(runtime.show_system_notification(bad),app::LIMIT_EXCEEDED),"More than 5 toast actions rejected");
    char[2049] long_text; foreach (&c : long_text) *c='a';
    bad=note; bad.body=(String)long_text[..];
    check(@fault_is(runtime.show_system_notification(bad),app::LIMIT_EXCEEDED),"Toast body over 2048 bytes rejected");
    check(fake.toast_shows==1,"Rejected toasts never reach the OS");
    void* first=&fake.toasts[0];
    runtime.show_system_notification(note)!!;
    check(fake.toast_hides==1 && fake.last_hidden==first && fake.toast_releases==1 && fake.toast_opens==1,"Same tag hides and replaces the previous toast");
    runtime.dismiss_system_notification("missing")!!;
    check(fake.toast_hides==1,"Unknown tag dismiss is a no-op");

    subscribe(&runtime,app::CallbackKind.NOTIFICATION_RESPONSE);
    runtime.start()!!;
    app::RawResponse raw; raw.tag=hashed; units(&raw.units,"open"); raw.length=4;
    fake.responses[0]=raw;
    raw.length=0; fake.responses[1]=raw;
    raw.length=4; raw.truncated=1; fake.responses[2]=raw;
    raw.truncated=0; raw.units[1]=0xdc00; fake.responses[3]=raw;
    raw.units[1]=0; fake.responses[4]=raw;
    raw.units[1]='p'; raw.tag=app::hash_tag("other"); fake.responses[5]=raw;
    raw.tag=hashed; raw.length=9999; fake.responses[6]=raw;
    raw.length=2; units(&raw.units,"a\n"); fake.responses[7]=raw;
    fake.response_count=8;
    check(runtime.poll_events()!!==2 && trace.count==2,"Only valid responses delivered");
    check(same(trace.response.tag(),"build") && !trace.response.has_action && !trace.response.action_id().len,"Body activation has no action id");
    check(@fault_is(runtime.notification_response(),app::STALE_CALLBACK),"Response readable only inside its callback");
    check(runtime.state.facade.rejected_inputs==6,"Truncated, invalid UTF-16, NUL, unknown tag, oversized and multi-line responses rejected");
    fake={.response_overflow=true,.auto_hide=-1};
    check(@fault_is(runtime.poll_events(),app::EVENT_QUEUE_FULL),"Response queue overflow reported");
    runtime.dismiss_system_notification("build")!!;
    check(fake.toast_hides==1 && fake.toast_releases==1,"Dismiss hides and releases");
    runtime.show_system_notification(note)!!;
    shut(&core,&runtime);
    check(fake.toast_releases==2 && fake.toast_hides==1 && fake.shutdowns==1,"Close releases toasts without hiding and shuts the notifier");
}
fn void packaged()
{
    gpui::App core; app::Runtime runtime;
    fake={}; trace={}; fake.packaged=true; core.init()!!; app::init_driver(&runtime,&core,&quit_post,power(),driver())!!;
    runtime.set_app_identity("Company.App","App")!!;
    check(!fake.identities,"Packaged process keeps its system AUMID");
    runtime.show_system_notification({"t","a","b",{}})!!;
    check(fake.toast_opens==1,"Packaged process posts without explicit identity");
    shut(&core,&runtime);
}
fn void jump_list()
{
    gpui::App core; app::Runtime runtime; open(&core,&runtime);
    app::DockMenuItem[2] menus={{"New Window",(gpui::action::Id)7},{"Settings",(gpui::action::Id)9}};
    app::JumpListEntry[3] entries={{{"C:\\a","C:\\b"}},{{"D:\\removed"}},{{"C:\\"}}};
    check(@fault_is(runtime.update_jump_list(menus[..],{{{"C:\\x\" --evil"}}}),app::INVALID_ARGUMENT),"Jump path with quote rejected (argument injection)");
    check(@fault_is(runtime.update_jump_list(menus[..],{{{"C:\\x\nC:\\y"}}}),app::INVALID_ARGUMENT),"Jump path with line break rejected");
    check(@fault_is(runtime.update_jump_list(menus[..],{{{"C:\\x\0"}}}),app::INVALID_ARGUMENT),"Jump path with NUL rejected");
    check(@fault_is(runtime.update_jump_list(menus[..],{{{}}}),app::INVALID_ARGUMENT),"Empty jump entry rejected");
    String[9] nine; foreach (&p : nine) *p="C:\\p";
    check(@fault_is(runtime.update_jump_list(menus[..],{{nine[..]}}),app::LIMIT_EXCEEDED),"More than 8 paths per jump entry rejected");
    char[1000] wide_path; foreach (&c : wide_path) *c='p';
    String[2] wide={(String)wide_path[..],(String)wide_path[..]};
    check(@fault_is(runtime.update_jump_list(menus[..],{{wide[..]}}),app::LIMIT_EXCEEDED),"Jump description over INFOTIPSIZE rejected");
    app::DockMenuItem[17] many_menus; foreach (&m : many_menus) *m={"x",(gpui::action::Id)1};
    check(@fault_is(runtime.update_jump_list(many_menus[..],{}),app::LIMIT_EXCEEDED),"More than 16 dock tasks rejected");
    check(!fake.commits && !fake.aborts,"Rejected updates never begin a native list");

    // OS-removed entries: one valid (filtered), one invalid UTF-16, one NUL, one overlong, plus overflow.
    units(fake.removed.units[0:10],"D:\\removed"); fake.removed.lengths[0]=10;
    fake.removed.units[app::JUMP_DESCRIPTION_UNITS]=0xd800; fake.removed.lengths[1]=1;
    units(fake.removed.units[2*app::JUMP_DESCRIPTION_UNITS:3],"a\0b"); fake.removed.lengths[2]=3;
    fake.removed.lengths[3]=app::JUMP_DESCRIPTION_UNITS;
    units(fake.removed.units[4*app::JUMP_DESCRIPTION_UNITS:4],"a\"b"); fake.removed.lengths[4]=4;
    fake.removed.count=5; fake.removed.overflow=1;
    app::RemovedJumpList removed;
    runtime.update_jump_list(menus[..],entries[..],&removed)!!;
    check(fake.commits==1 && !fake.aborts,"Jump list committed once");
    check(removed.count==1 && removed.path_count(0)==1 && same(removed.path(0,0)!!,"D:\\removed"),"Valid removed entry copied out");
    check(removed.rejected==5,"Invalid UTF-16, NUL, overlong, quoted and overflow removed entries rejected");
    check(@fault_is(removed.path(1,0),app::INVALID_ARGUMENT),"Removed accessor bounds-checked");
    check(fake.recent_count==2,"User-removed entry filtered from recent folders");
    check(same(fake.recent_arguments[0],"\"C:\\a\" \"C:\\b\"") && same(fake.recent_descriptions[0],"C:\\a\nC:\\b") && same(fake.recent_titles[0],"a, b"),"Recent folder link matches pinned shape");
    check(same(fake.recent_titles[1],"C:\\") && same(fake.recent_arguments[1],"\"C:\\\\\""),"Root path title keeps whole path; trailing backslash cannot escape its quote");
    check(fake.task_count==2 && same(fake.task_arguments[1],"--dock-action 1") && same(fake.task_descriptions[0],"Opens a new window") && same(fake.task_titles[0],"New Window") && same(fake.task_descriptions[1],"Settings"),"Dock tasks match pinned shape");
    fake.removed={};
    for (uint i=0;i<app::JUMP_REMOVED_LIMIT;i++) { units(fake.removed.units[i*app::JUMP_DESCRIPTION_UNITS:4],"E:\\x"); fake.removed.lengths[i]=4; }
    fake.removed.count=app::JUMP_REMOVED_LIMIT+1;
    runtime.update_jump_list(menus[..],entries[..],&removed)!!;
    check(removed.count==app::JUMP_REMOVED_LIMIT && removed.rejected==1,"Raw removed count past the packet limit rejected, never read past it");
    fake.removed={};
    runtime.set_dock_menu(menus[:1])!!;
    check(fake.commits==3 && fake.task_count==1 && fake.recent_count==3,"set_dock_menu recommits stored recent entries");

    check(@fault_is(runtime.perform_dock_menu_action(1),app::INVALID_ARGUMENT),"Out-of-range dock action index rejected");
    runtime.update_jump_list(menus[..],{})!!;
    subscribe(&runtime,app::CallbackKind.COMMAND);
    runtime.start()!!;
    runtime.perform_dock_menu_action(1)!!; runtime.perform_dock_menu_action(0)!!;
    check(runtime.poll_events()!!==2 && trace.count==2 && trace.kinds[0]==app::CallbackKind.COMMAND && trace.actions[0]==(gpui::action::Id)9 && trace.actions[1]==(gpui::action::Id)7,"Dock actions deliver COMMAND in order");
    for (uint i=0;i<app::DOCK_ACTION_QUEUE;i++) runtime.perform_dock_menu_action(0)!!;
    check(@fault_is(runtime.perform_dock_menu_action(0),app::EVENT_QUEUE_FULL),"Dock action queue bounded");
    runtime.update_jump_list(menus[:0],{})!!; trace.count=0;
    check(runtime.poll_events()!!==0 && !trace.count && runtime.state.facade.rejected_inputs>=app::DOCK_ACTION_QUEUE,"Stale dock indices rechecked on delivery");
    shut(&core,&runtime);
}
fn void idle()
{
    gpui::App core; app::Runtime runtime; open(&core,&runtime);
    check(@fault_is(runtime.prevent_idle_sleep("a\0b"),app::INVALID_ARGUMENT),"Idle reason with NUL rejected");
    app::IdleSleepGuard guard=runtime.prevent_idle_sleep("Exporting")!!;
    app::IdleSleepGuard copy=guard;
    guard.release()!!;
    check(fake.idle_opens==1 && fake.idle_closes==1,"Guard release clears the power request");
    check(@fault_is(copy.release(),app::STALE_GUARD) && fake.idle_closes==1,"Copied guard cannot double release");
    app::IdleSleepGuard[app::IDLE_GUARD_LIMIT] guards;
    foreach (&g : guards) *g=runtime.prevent_idle_sleep("x")!!;
    check(@fault_is(runtime.prevent_idle_sleep("x"),app::LIMIT_EXCEEDED),"Idle guards bounded");
    guards[0].release()!!;
    shut(&core,&runtime);
    check(fake.idle_closes==app::IDLE_GUARD_LIMIT+1,"Close releases outstanding idle requests");
    check(@fault_is(guards[1].release(),app::CLOSED),"Guard after close reports closed");
}
fn void policy()
{
    gpui::App core; app::Runtime runtime; open(&core,&runtime);
    check(runtime.quit_mode()!!==app::QuitMode.DEFAULT && runtime.cursor_hide_mode()!!==app::CursorHideMode.ON_TYPING_AND_ACTION,"Pinned defaults");
    runtime.set_cursor_hide_mode(app::CursorHideMode.NEVER)!!;
    check(runtime.cursor_hide_mode()!!==app::CursorHideMode.NEVER,"Cursor hide mode stored");
    check(runtime.thermal_state()!!==app::ThermalState.NOMINAL,"Windows thermal state is nominal");
    check(@fault_is(runtime.register_url_scheme("zed"),app::UNSUPPORTED),"URL scheme registration unsupported like pinned");
    subscribe(&runtime,app::CallbackKind.OPEN_URLS);
    check(!runtime.should_auto_hide_scrollbars()!!,"UISettings failure reads false");
    fake.auto_hide=1; check(runtime.should_auto_hide_scrollbars()!!,"Auto-hide scrollbars read");
    runtime.play_system_bell()!!; check(fake.beeps==1,"System bell forwarded");
    fake.mode=app::PowerMode.LOW_POWER;
    check(runtime.power_mode()!!==app::PowerMode.LOW_POWER,"Power mode query");
    subscribe(&runtime,app::CallbackKind.POWER_MODE_CHANGE);
    check(fake.power_opens==1,"Power mode subscription opens the power source");
    runtime.start()!!;
    fake.power_events[0]=app::CallbackKind.POWER_MODE_CHANGE; fake.power_count=1;
    check(runtime.poll_events()!!==1 && trace.count==1 && trace.kinds[0]==app::CallbackKind.POWER_MODE_CHANGE,"Power mode change delivered");
    runtime.set_quit_mode(app::QuitMode.EXPLICIT)!!;
    check(!runtime.quit_if_last_window_closed()!!,"Explicit quit mode keeps running");
    runtime.set_quit_mode(app::QuitMode.DEFAULT)!!;
    check(runtime.quit_if_last_window_closed()!! && runtime.status()!!.quit_requested,"Default quit mode quits with no windows");
    shut(&core,&runtime);
    check(fake.shutdowns==1,"Close shuts the facade driver");
    gpui::App bare; app::Runtime plain; bare.init()!!;
    app::init_driver(&plain,&bare,&quit_post)!!;
    check(@fault_is(plain.play_system_bell(),app::UNSUPPORTED) && @fault_is(plain.prevent_idle_sleep("x"),app::UNSUPPORTED) && @fault_is(plain.show_system_notification({"t","a","b",{}}),app::UNSUPPORTED),"Missing driver is explicit");
    check(same(plain.keyboard_layout()!!.id(),"unknown"),"Missing layout driver is unknown");
    plain.close()!!; bare.close()!!;
}

struct Model { uint value; }
fn void? render(gpui::entity::Context{Model} model,e::ComposeContext builder) { (void)builder.add(e::box((e::Key)1,10))!; }
fn void refresh()
{
    gpui::App* core=mem::new(gpui::App); defer mem::free(core);
    core.init()!!;
    gpui::entity::Store{Model} models; models.init(core)!!;
    gpui::entity::Entity{Model} model=models.new({1})!!;
    ui::views::Registry views; views.init(core)!!;
    w::Registry* registry=mem::new(w::Registry); defer mem::free(registry);
    registry.init(core)!!;
    check(core.refresh_windows()!!==0,"No windows to refresh");
    w::AnyWindowHandle[2] handles;
    foreach (&handle : handles)
    {
        ui::view::View{Model} root=ui::view::clone_entity{Model}(core,model,&render)!!;
        ui::views::AnyView erased=ui::view::erase{Model}(&views,&root)!!;
        *handle=registry.create(&erased)!!;
        (void)handle.render()!!;
    }
    check(!handles[0].info()!!.dirty && !handles[1].info()!!.dirty,"Rendered windows clean");
    core.dirty=false;
    check(core.refresh_windows()!!==2 && handles[0].info()!!.dirty && handles[1].info()!!.dirty && core.dirty,"refresh_windows marks every window dirty");
    registry.remove_all()!!; registry.close()!!; views.close()!!; model.release()!!; models.close()!!; core.close()!!;
}
fn void run()
{
    encoding(); utf16(); restart(); quit_in_callback(); shared_shutdown(); layout(); identity_and_toasts(); toast_limits(); packaged(); jump_list(); idle(); policy(); refresh();
    io::printn("App facade checks passed: restart encoding, bounded OS input, toasts, jump list, idle guards, policy, refresh");
}
