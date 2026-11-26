// Waypoint: app-owned sample workspace. No game installer, external launcher or
// service integration; background jobs verify the bundled sample pack.
module waypoint;
import gpui, gpui::entity, gpui::tasks, gpui::background, text::editing, platform::services, ui, input;
alias edit=module text::editing;
enum Screen : uint { OVERVIEW, LIBRARY, ACTIVITY, SETTINGS }
enum Skin : uint { GLACIER, COPPER }
enum ActivityKind : uint { PREPARING, READY, CANCELLED, OPENED, REMOVED, CLOSED }
struct Item { String title,category,description; uint size; }
const Item[8] CATALOG={
    {"Ember & Ash","Adventure / sample world","A small atmospheric journey through copper forests and forgotten cities.",128},
    {"Lumen Workspace","Tools / sample workspace","A calm workspace for your daily notes, projects and quick decisions.",64},
    {"Northstar Studio","Creative / sample project","Organize a scene, collect references and build something worth sharing.",96},
    {"Arcade Atlas","Arcade / sample collection","A compact collection of playful mechanics and bright geometric worlds.",48},
    {"Signal Notes","Productivity / sample notebook","Capture a thought, sketch a plan and keep the next action close.",32},
    {"Copperfield","Simulation / sample landscape","A tiny landscape of fields, quiet buildings and changing light.",112},
    {"Nightfall","Exploration / sample chapter","Follow the lights across a nocturnal city and discover its hidden paths.",80},
    {"Vector Forge","Creative / sample toolkit","An illustrated playground for simple shapes, color and composition.",40}
};
struct Activity { uint item; ActivityKind kind; uint checksum; }
struct Model
{
    Session* session; // Borrowed address-stable application owner; roots retire first.
    Screen screen; Skin skin; uint selected,job_item,progress,checksum,opened;
    bool[8] ready; bool running,dense,reduced_motion,preview;
    edit::Buffer search,notes;
    char[160] folder_display;uint folder_display_length;bool export_selected;
    char[256] service_note;uint service_note_length,service_requests;
    Activity[10] activity; uint activity_count;
}
alias ModelStore=entity::Store{Model};
alias ModelEntity=entity::Entity{Model};
alias ModelContext=entity::Context{Model};
const ui::Action NAV_OVERVIEW=(ui::Action)1;
const ui::Action NAV_LIBRARY=(ui::Action)2;
const ui::Action NAV_ACTIVITY=(ui::Action)3;
const ui::Action NAV_SETTINGS=(ui::Action)4;
const ui::Action PRIMARY=(ui::Action)20;
const ui::Action CANCEL_JOB=(ui::Action)21;
const ui::Action CHANGE_SKIN=(ui::Action)22;
const ui::Action CHANGE_DENSITY=(ui::Action)23;
const ui::Action CHANGE_MOTION=(ui::Action)24;
const ui::Action CLEAR_SEARCH=(ui::Action)25;
const ui::Action REMOVE_SAMPLE=(ui::Action)26;
const ui::Action CLEAR_ACTIVITY=(ui::Action)28;
const ui::Action WINDOW_MIN=(ui::Action)31;
const ui::Action WINDOW_MAX=(ui::Action)32;
const ui::Action WINDOW_FULL=(ui::Action)33;
const ui::Action WINDOW_CLOSE=(ui::Action)34;
const ui::Action CHOOSE_FOLDER=(ui::Action)35;
const ui::Action SHOW_ABOUT=(ui::Action)36;
const ui::Action CHOOSE_EXPORT=(ui::Action)37;
const ui::Action SEARCH=(ui::Action)50;
const ui::Action NOTES=(ui::Action)51;
const uint ITEM_ACTION=100;
fn Model? initial_model()
{
    Model value; value.ready[0]=true; value.ready[1]=true;
    value.search=edit::buffer()!;value.notes=edit::multiline_buffer("Session notes\nCapture a thought or the next action.")!; return value;
}
fn void Model.record(&self,uint item,ActivityKind kind,uint checksum=0)
{
    if (self.activity_count==10) { for(uint i=1;i<10;i++) self.activity[i-1]=self.activity[i]; self.activity_count=9; }
    self.activity[self.activity_count++]={item,kind,checksum};
}
fn void Model.set_service_note(&self,String value)
{self.service_note_length=(uint)value.len;foreach(i,byte:value)self.service_note[i]=byte;}
fn void? Model.folder_result(&self,platform::services::PathSelection result,platform::services::Path[] paths)
{
    if(result.state==platform::services::DialogState.CANCELLED){self.set_service_note("Folder selection cancelled / preference unchanged");return;}
    if(result.state!=platform::services::DialogState.ACCEPTED || result.count!=1 || paths.len<1)return platform::services::INVALID_OPTIONS~;
    String path=paths[0].value()!;String display=path.len<=160?path:"A sample folder is selected";
    self.folder_display_length=(uint)display.len;foreach(i,byte:display)self.folder_display[i]=byte;
    self.set_service_note("Folder selected for this session / no files written");
}
fn void? Model.export_result(&self,platform::services::DialogState result,platform::services::Path selected)
{
    if(result==platform::services::DialogState.CANCELLED){self.set_service_note("Export destination cancelled / no file written");return;}
    if(result!=platform::services::DialogState.ACCEPTED)return platform::services::INVALID_OPTIONS~;
    (void)selected.value()!;self.export_selected=true;self.set_service_note("Export destination selected / no file written");
}
fn char fold(char value) => value>='A' && value<='Z' ? value+32 : value;
fn bool matches(String title,String query)
{
    if (!query.len) return true;
    if (query.len>title.len) return false;
    for(sz i=0;i<=title.len-query.len;i++)
    {
        bool equal=true;
        foreach(j,byte:query) if(fold(title[i+j])!=fold(byte)){equal=false;break;}
        if(equal)return true;
    }
    return false;
}
fn String screen_name(Screen value)
{
    switch(value){case Screen.LIBRARY:return "Library";case Screen.ACTIVITY:return "Activity";case Screen.SETTINGS:return "Settings";default:return "Overview";}
}
fn String activity_name(ActivityKind value)
{
    switch(value){case ActivityKind.PREPARING:return "Preparing sample pack";case ActivityKind.READY:return "Sample pack verified";case ActivityKind.CANCELLED:return "Preparation cancelled";case ActivityKind.OPENED:return "Sample preview opened";case ActivityKind.CLOSED:return "Sample preview closed";default:return "Sample removed from workspace";}
}
// Each worker owns a copied input and reads only immutable embedded sample data.
struct PackWork { uint item,chunk; bool waiting; uint delay_ms; }
const char[*] SAMPLE_PACK=$embed("assets/sample-pack.txt");
fn gpui::TaskPoll? verify_chunk(background::Context{PackWork,uint} task)
{
    PackWork work=task.read()!;
    if (!work.waiting && work.delay_ms)
    {work.waiting=true;task.set(work)!;task.sleep_for(work.delay_ms)!;return gpui::TaskPoll.PENDING;}
    uint checksum=work.item*97+work.chunk;
    for(uint repeat=0;repeat<128;repeat++)
    {
        if(task.cancelled()!) return gpui::TaskPoll.PENDING;
        foreach(byte:SAMPLE_PACK) checksum=(checksum*31+(uint)byte+work.chunk)%65521;
    }
    task.complete(checksum)!;return gpui::TaskPoll.READY;
}
