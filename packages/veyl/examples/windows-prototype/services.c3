module waypoint;
import platform::services,platform::desktop @public,gpui::desktop,ui,std::io;
alias svc=module platform::services;
fn void? Session.complete_folder(&self,svc::PathSelection result,svc::Path[] selected)
{
    Model value=self.model.read(&self.app)!;value.folder_result(result,selected)!;
    if(result.state==svc::DialogState.ACCEPTED)self.folder=selected[0];self.publish(value)!;
}
fn void? Session.complete_export(&self,svc::DialogState result,svc::Path selected)
{
    Model value=self.model.read(&self.app)!;value.export_result(result,selected)!;
    if(result==svc::DialogState.ACCEPTED)self.export_path=selected;self.publish(value)!;
}
fn void? Session.native_service(&self,ui::Action action)
{
    if(action==SHOW_ABOUT)
    {
        if(self.info_prompt.token.app)
        {
            Model value=self.model.read(&self.app)!;
            value.set_service_note("Information dialog already open.");self.publish(value)!;return;
        }
        svc::PromptButton[1] buttons={svc::button("OK",svc::ButtonKind.OK)!};
        self.info_prompt=self.desktop.prompt_async(self.window,{.level=svc::PromptLevel.INFO,.message=svc::message("Waypoint / GPUI C3 workbench")!,
            .detail=svc::message("Native layout, text, images, focus and input. Sample preparation verifies embedded content on real background workers. No game installation, network service or external process is used.")!},buttons[..])!;
        return;
    }
    if(action==CHOOSE_FOLDER)
    {
        if(self.folder_dialog.token.app)
        {
            Model value=self.model.read(&self.app)!;
            value.set_service_note("Folder dialog already open.");self.publish(value)!;return;
        }
        self.folder_dialog=self.desktop.choose_path_async(self.window,{.kind=svc::OpenKind.FOLDERS,.prompt=svc::label("Choose a sample folder")!})!;
    }
    else if(action==CHOOSE_EXPORT)
    {
        if(self.export_dialog.token.app)
        {
            Model value=self.model.read(&self.app)!;
            value.set_service_note("Export dialog already open.");self.publish(value)!;return;
        }
        self.export_dialog=self.desktop.save_path_async(self.window,{.directory=self.folder,.suggested_name=svc::label("waypoint-activity.txt")!})!;
    }
}
fn void? Session.poll_path_dialog(&self,desktop::PathTask* pending,bool exporting)
{
    if(!pending.token.app || !pending.is_finished()!)return;
    svc::SinglePathSelection? result=pending.take_result();pending.release()!;
    if(catch error=result)
    {
        Model value=self.model.read(&self.app)!;char[256] message;
        value.set_service_note((String)io::bprintf(&message,"%s dialog failed: %s",exporting?"Export":"Folder",error)!);
        self.publish(value)!;return;
    }
    if(exporting){self.complete_export(result.state,result.path)!;}
    else
    {
        svc::Path[1] selected={result.path};
        self.complete_folder({result.state,result.state==svc::DialogState.ACCEPTED?1:0},selected[..])!;
    }
}
fn void? Session.poll_path_dialogs(&self)
{self.poll_path_dialog(&self.folder_dialog,false)!;self.poll_path_dialog(&self.export_dialog,true)!;}
fn void? Session.poll_info_prompt(&self)
{
    if(!self.info_prompt.token.app || !self.info_prompt.is_finished()!)return;
    svc::PromptSelection? result=self.info_prompt.take_result();self.info_prompt.release()!;
    Model value=self.model.read(&self.app)!;
    if(catch error=result)
    {
        char[256] message;value.set_service_note((String)io::bprintf(&message,"Information dialog failed: %s",error)!);
    }
    else {value.set_service_note(result.state==svc::DialogState.CANCELLED?"Information dialog cancelled":"Information dialog acknowledged");}
    self.publish(value)!;
}

// Serial, injected workbench proof: the real About action and Host Task adapter
// run against copied service values, without creating an OS window or dialog.
struct AboutPromptCheck
{
    Session* session;bool ready,cancelled,fail,admission_fail;
    uint opened,released,polls;svc::PromptOptions options;svc::PromptButton button;
}
AboutPromptCheck* about_prompt_check;
fn bool? about_prompt_poll(void* state,svc::PromptSelection* output)
{
    AboutPromptCheck* check=state;check.polls++;
    if(check.fail)return svc::NATIVE_FAILED~;
    if(!check.ready)return false;
    *output={check.cancelled?svc::DialogState.CANCELLED:svc::DialogState.ACCEPTED,0};return true;
}
fn void about_prompt_release(void* state)
{
    AboutPromptCheck* check=state;
    ensure(check.session.app_ready && check.session.desktop_ready && check.session.model.store,
        "About Task retires its native request before Host/root/App teardown");
    check.released++;
}
fn platform::desktop::Prompt? about_prompt_open(void* user,void* target,svc::PromptOptions options,svc::PromptButton[] buttons)
{
    AboutPromptCheck* check=about_prompt_check;
    ensure(target==&check.session.test_desktop.targets[0],"About uses its real checked primary owner");
    if(check.admission_fail)return platform::desktop::UNAVAILABLE~;
    check.opened++;check.options=options;check.button=buttons[0];
    return {check,&about_prompt_poll,&about_prompt_release};
}
fn bool about_note(Session* session,String expected)
{Model value=session.model.read(&session.app)!!;return (String)value.service_note[:value.service_note_length]==expected;}
fn bool about_note_prefix(Session* session,String expected)
{Model value=session.model.read(&session.app)!!;return value.service_note_length>=expected.len && (String)value.service_note[:expected.len]==expected;}
fn void? about_refresh(Session* session)
{(void)session.refresh()!;}
fn void? about_action(Session* session)
{
    // Only the production service-action gate uses this flag here. Both the
    // driver and prompt hook remain injected; all refreshes stay headless.
    session.headless=false;defer session.headless=true;session.action(SHOW_ABOUT)!;
}
fn void? about_prompt_workbench_check() @noinline
{
    Session* probe=mem::new(Session);defer mem::free(probe);
    AboutPromptCheck check={.session=probe};about_prompt_check=&check;defer about_prompt_check=null;
    platform::desktop::Driver driver={.user=&probe.test_desktop,.open=&test_open,.close=&test_close,.poll=&test_poll,.draw=&test_draw,.key=&test_key,.text=&test_text,.draw_pages=&test_draw_pages};
    platform::desktop::WindowServices services={.query=&test_query,.prompt=&about_prompt_open};
    probe.init(true,&driver,&services)!;defer probe.dispose();
    about_action(probe)!;about_refresh(probe)!;
    ensure(probe.info_prompt.token.app && !probe.info_prompt.is_finished()! && check.opened==1 && check.polls==1,
        "Production About returns while the injected prompt Task remains pending");
    ensure(check.options.message.value()! == "Waypoint / GPUI C3 workbench" && check.button.label.value()! == "OK" && check.button.kind==svc::ButtonKind.OK,
        "Production About supplies the expected copied message and button");
    about_action(probe)!;
    ensure(check.opened==1 && about_note(probe,"Information dialog already open."),"Repeated About action deduplicates the pending request");
    check.ready=true;headless_time+=10;about_refresh(probe)!;
    ensure(!probe.info_prompt.token.app && check.released==1 && about_note(probe,"Information dialog acknowledged"),
        "Production refresh takes the accepted About result and releases its Task");
    check.ready=false;check.cancelled=true;about_action(probe)!;about_refresh(probe)!;
    check.ready=true;headless_time+=10;about_refresh(probe)!;
    ensure(!probe.info_prompt.token.app && check.released==2 && about_note(probe,"Information dialog cancelled"),
        "Production refresh reports native About cancellation");
    check.ready=false;check.cancelled=false;check.fail=true;about_action(probe)!;about_refresh(probe)!;
    ensure(!probe.info_prompt.token.app && check.released==3 && about_note_prefix(probe,"Information dialog failed: "),
        "Production refresh reports a failed About Task and releases the request");
    check.fail=false;check.admission_fail=true;about_action(probe)!;
    ensure(!probe.info_prompt.token.app && check.opened==3 && about_note_prefix(probe,"Native service failed: "),
        "Production About reports admission failure without retaining a Task");
    check.admission_fail=false;about_action(probe)!;about_refresh(probe)!;
    ensure(probe.info_prompt.token.app && check.opened==4,"Teardown proof owns one pending About request");
    probe.dispose();
    ensure(!probe.info_prompt.token.app && check.released==check.opened && probe.test_desktop.closes==2,
        "Production teardown cancels/releases the pending About Task before both injected windows close");
    io::printn("Workbench About passed: async pending/dedup, accepted/cancelled/failure, checked teardown (no OS dialog).");
}

// Exercise the production actions, Host Task adapter and refresh/teardown paths.
// Each injected request owns separate state, so both selectors may be pending.
struct PathRequestCheck
{
    Session* session;bool ready,cancelled,fail,admission_fail;
    uint opened,released,polls;svc::Path selected;
}
struct PathDialogCheck
{PathRequestCheck folder,exporting;svc::OpenOptions open_options;svc::SaveOptions save_options;}
PathDialogCheck* path_dialog_check;
fn bool? workbench_path_poll(void* state,svc::SinglePathSelection* output)
{
    PathRequestCheck* check=state;check.polls++;
    if(check.fail)return svc::NATIVE_FAILED~;
    if(!check.ready)return false;
    *output={check.cancelled?svc::DialogState.CANCELLED:svc::DialogState.ACCEPTED,check.selected};return true;
}
fn void workbench_path_release(void* state)
{
    PathRequestCheck* check=state;
    ensure(check.session.app_ready && check.session.desktop_ready && check.session.model.store && !check.session.test_desktop.closes,
        "Path Task releases its native request before any Host window/root/App teardown");
    check.released++;
}
fn platform::desktop::PathDialog? workbench_choose_path(void* user,void* target,svc::OpenOptions options)
{
    PathDialogCheck* check=path_dialog_check;
    ensure(target==&check.folder.session.test_desktop.targets[0],"Folder picker uses the checked primary window owner");
    if(check.folder.admission_fail)return platform::desktop::UNAVAILABLE~;
    check.folder.opened++;check.open_options=options;
    return {&check.folder,&workbench_path_poll,&workbench_path_release};
}
fn platform::desktop::PathDialog? workbench_save_path(void* user,void* target,svc::SaveOptions options)
{
    PathDialogCheck* check=path_dialog_check;
    ensure(target==&check.exporting.session.test_desktop.targets[0],"Export picker uses the checked primary window owner");
    if(check.exporting.admission_fail)return platform::desktop::UNAVAILABLE~;
    check.exporting.opened++;check.save_options=options;
    return {&check.exporting,&workbench_path_poll,&workbench_path_release};
}
fn void? workbench_path_action(Session* session,ui::Action action)
{session.headless=false;defer session.headless=true;session.action(action)!;}
fn void? path_dialog_workbench_check() @noinline
{
    Session* probe=mem::new(Session);defer mem::free(probe);
    PathDialogCheck check={.folder.session=probe,.exporting.session=probe};
    check.folder.selected=svc::path("C:/Waypoint injected samples")!;
    check.exporting.selected=svc::path("C:/Waypoint injected activity.txt")!;
    path_dialog_check=&check;defer path_dialog_check=null;
    platform::desktop::Driver driver={.user=&probe.test_desktop,.open=&test_open,.close=&test_close,.poll=&test_poll,.draw=&test_draw,.key=&test_key,.text=&test_text,.draw_pages=&test_draw_pages};
    platform::desktop::WindowServices services={.query=&test_query,.choose_path=&workbench_choose_path,.save_path=&workbench_save_path};
    probe.init(true,&driver,&services)!;defer probe.dispose();
    for(uint index=0;index<2;index++)
    {
        bool exporting=index==1;ui::Action action=exporting?CHOOSE_EXPORT:CHOOSE_FOLDER;
        PathRequestCheck* request=exporting?&check.exporting:&check.folder;
        desktop::PathTask* pending=exporting?&probe.export_dialog:&probe.folder_dialog;
        workbench_path_action(probe,action)!;about_refresh(probe)!;
        ensure(pending.token.app && !pending.is_finished()! && request.opened==1 && request.polls==1,
            "Production selector returns while its injected path Task remains pending");
        if(exporting)
        {
            ensure(check.save_options.directory.value()! == check.folder.selected.value()! && check.save_options.suggested_name.value()! == "waypoint-activity.txt",
                "Production export copies the accepted folder and suggested filename");
        }
        else
        {
            ensure(check.open_options.kind==svc::OpenKind.FOLDERS && !check.open_options.multiple && check.open_options.prompt.value()! == "Choose a sample folder",
                "Production folder picker copies the single-folder options");
        }
        workbench_path_action(probe,action)!;
        ensure(request.opened==1 && about_note(probe,exporting?"Export dialog already open.":"Folder dialog already open."),
            "Repeated production path action deduplicates its pending request");
        request.ready=true;headless_time+=10;about_refresh(probe)!;
        svc::Path selected=exporting?probe.export_path:probe.folder;
        ensure(!pending.token.app && request.released==1 && selected.value()! == request.selected.value()! &&
            about_note(probe,exporting?"Export destination selected / no file written":"Folder selected for this session / no files written"),
            "Production refresh consumes the accepted path and releases its Task");
        if(!exporting)
        {
            Model value=probe.model.read(&probe.app)!;
            ensure((String)value.folder_display[:value.folder_display_length] == selected.value()!,"Accepted folder updates the production preference display");
        }
        request.ready=false;request.cancelled=true;workbench_path_action(probe,action)!;about_refresh(probe)!;
        request.ready=true;headless_time+=10;about_refresh(probe)!;
        svc::Path after_cancel=exporting?probe.export_path:probe.folder;
        ensure(!pending.token.app && request.released==2 && after_cancel.value()! == selected.value()! &&
            about_note(probe,exporting?"Export destination cancelled / no file written":"Folder selection cancelled / preference unchanged"),
            "Native path cancellation preserves the prior selection and releases the Task");
        request.ready=false;request.cancelled=false;request.fail=true;workbench_path_action(probe,action)!;about_refresh(probe)!;
        ensure(!pending.token.app && request.released==3 && about_note_prefix(probe,exporting?"Export dialog failed: ":"Folder dialog failed: "),
            "Production path completion reports backend failure and releases the request");
        request.fail=false;request.admission_fail=true;workbench_path_action(probe,action)!;
        ensure(!pending.token.app && request.opened==3 && about_note_prefix(probe,"Native service failed: "),
            "Production path admission failure retains no Task");
        request.admission_fail=false;
    }
    workbench_path_action(probe,CHOOSE_FOLDER)!;workbench_path_action(probe,CHOOSE_EXPORT)!;about_refresh(probe)!;
    ensure(probe.folder_dialog.token.app && probe.export_dialog.token.app && check.folder.opened==4 && check.exporting.opened==4,
        "Both production path selectors can own a pending request before teardown");
    probe.dispose();
    ensure(!probe.folder_dialog.token.app && !probe.export_dialog.token.app && check.folder.released==check.folder.opened &&
        check.exporting.released==check.exporting.opened && probe.test_desktop.closes==2,
        "Production teardown cancels/releases both path Tasks before closing either window");
    io::printn("Workbench paths passed: async folder/export pending/dedup, copied acceptance/cancellation/failure/admission, checked teardown (no OS dialogs).");
}
