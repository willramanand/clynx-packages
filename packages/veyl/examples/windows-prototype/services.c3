module waypoint;
import platform::services, ui;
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
    svc::Context services;services.init()!;defer services.dispose();
    if(action==CHOOSE_FOLDER)
    {
        svc::Path[1] selected;
        svc::PathSelection result=services.choose_paths({.kind=svc::OpenKind.FOLDERS,.prompt=svc::label("Choose a sample folder")!},selected[..])!;
        self.complete_folder(result,selected[..])!;
    }
    else if(action==CHOOSE_EXPORT)
    {
        svc::Path selected;
        svc::DialogState result=services.save_path({.directory=self.folder,.suggested_name=svc::label("waypoint-activity.txt")!},&selected)!;
        self.complete_export(result,selected)!;
    }
    else
    {
        svc::PromptButton[1] buttons={svc::button("OK",svc::ButtonKind.OK)!};
        svc::PromptSelection result=services.prompt({.level=svc::PromptLevel.INFO,.message=svc::message("Waypoint / GPUI C3 workbench")!,
            .detail=svc::message("Native layout, text, images, focus and input. Sample preparation verifies embedded content on real background workers. No game installation, network service or external process is used.")!},buttons[..])!;
        Model value=self.model.read(&self.app)!;
        value.set_service_note(result.state==svc::DialogState.CANCELLED?"Information dialog cancelled":"Information dialog acknowledged");self.publish(value)!;
    }
}
