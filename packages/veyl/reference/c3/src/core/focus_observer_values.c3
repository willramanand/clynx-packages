// Selected GPUI context.rs/window.rs focus listener contracts, Zed Industries,
// Apache-2.0, f0d896f2c18a543335eb155f729d36b624695591. Copied weak paths;
// no observer retains its watched focus, target entity, or Window.
module gpui;
enum FocusChangeKind : uint { FOCUS, BLUR, IN, OUT, LOST }
const FOCUS_PATH_LIMIT=16;
struct FocusPath { WeakFocusHandle[FOCUS_PATH_LIMIT] ancestors; uint count; WeakFocusHandle leaf; bool focused; }
struct FocusChange { FocusChangeKind kind; FocusPath previous,current; WeakFocusHandle blurred; }
struct FocusQuery { WeakFocusHandle handle; bool found; }
struct FocusSnapshot @private { FocusPath path; bool active; }
alias FocusDeliver @private=fn void?(void* capture,App* app,FocusChange change);
fn bool focus_path_contains(FocusPath* path,WeakFocusHandle watch) @private
{foreach(value:path.ancestors[:path.count])if(same_focus_weak(value,watch))return true;return false;}
fn bool same_focus_path(FocusPath* a,FocusPath* b) @private
{
    if(a.focused!=b.focused || a.count!=b.count || !same_focus_weak(a.leaf,b.leaf))return false;
    for(uint i=0;i<a.count;i++)if(!same_focus_weak(a.ancestors[i],b.ancestors[i]))return false;return true;
}
fn bool focus_matches(FocusChangeKind kind,WeakFocusHandle watch,FocusPath* previous,FocusPath* current) @private
{
    switch(kind){
    case FOCUS:return !same_focus_weak(previous.leaf,watch)&&same_focus_weak(current.leaf,watch);
    case BLUR:return same_focus_weak(previous.leaf,watch)&&!same_focus_weak(current.leaf,watch);
    case IN:return !focus_path_contains(previous,watch)&&focus_path_contains(current,watch);
    case OUT:return focus_path_contains(previous,watch)&&!focus_path_contains(current,watch);
    case LOST:return previous.focused&&!current.focused;
    }
}
fn void retire_focus_observers(App* app,WindowRoute route) @private
{for(uint i=0;i<LIMIT;i++){ObserverSlot* slot=&app.observers[i];if(slot.state&&slot.kind==EffectKind.WINDOW_FOCUS&&same_window_route(slot.lifecycle_route,route))cancel_slot(app,i);}}
