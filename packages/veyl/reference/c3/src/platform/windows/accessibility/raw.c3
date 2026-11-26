module platform::a11y_native @private;
import platform::windows::raw @public;
struct Stamp { ulong tree,revision,id,incarnation; }
struct Range { uint offset,length,present; }
struct Node
{
    ulong id,incarnation,parent; uint role,flags,actions; uint[6] states; uint number_mask; double[11] numbers;
    uint index_mask; ulong[9] indices; Range[20] strings;
    uint geometry; double[4] bounds; uint character_offset,character_count,characters,selection;
    ulong anchor; uint anchor_character; ulong focus; uint focus_character;
}
struct Relation { ulong source,target; uint kind; }
struct Snapshot
{
    uint abi,node_count,text_count,character_count,relation_count,reserved; ulong tree,revision,focus;
    Node[256] nodes; Relation[256] relations; char[65536] text; char[8192] characters;
}
struct Request
{
    Stamp target; uint action,kind; int custom_id; uint unit,hint,length; double number,x,y;
    ulong anchor; uint anchor_character; ulong focus; uint focus_character; char[2048] value;
}
alias Wake=fn int(usz target,ulong generation,ulong identity,uint message);
struct Target { usz hwnd; ulong identity,generation,demand; uint message,thread,focused,reserved; Wake wake; }
struct Status { uint flags,pending; ulong generation,demand,tree,revision,dropped,unsupported,failed_wakes; }
alias Message=fn int(void* provider,uint message,usz wp,iptr lp,iptr* result);
alias Release=fn ulong(void* provider);
extern fn uint fact(uint index) @cname("ptah_accessibility_fact");
extern fn int create(Target* target,Snapshot* snapshot,void** output) @cname("ptah_accessibility_create");
extern fn int publish(void* provider,Snapshot* snapshot) @cname("ptah_accessibility_publish");
extern fn int query(void* provider,Status* status) @cname("ptah_accessibility_status");
extern fn int drain(void* provider,Request* output,uint capacity,uint* count) @cname("ptah_accessibility_drain");
extern fn int message(void* provider,uint message,usz wp,iptr lp,iptr* result) @cname("ptah_accessibility_message");
extern fn ulong release(void* provider) @cname("ptah_accessibility_release");
extern fn int window_get(raw::NativeWindow* window,void** provider,Target* target,ulong* serial,int prepare) @cname("platform_window_accessibility_get");
extern fn int window_attach(raw::NativeWindow* window,ulong generation,void* provider,Message message,Release release) @cname("platform_window_accessibility_attach");
extern fn int window_clear(raw::NativeWindow* window) @cname("platform_window_accessibility_clear");
alias FactFn=fn uint(uint);
alias CreateFn=fn int(Target*,Snapshot*,void**);
alias PublishFn=fn int(void*,Snapshot*);
alias QueryFn=fn int(void*,Status*);
alias DrainFn=fn int(void*,Request*,uint,uint*);
alias GetFn=fn int(raw::NativeWindow*,void**,Target*,ulong*,int);
alias AttachFn=fn int(raw::NativeWindow*,ulong,void*,Message,Release);
alias ClearFn=fn int(raw::NativeWindow*);
struct Api
{
    FactFn fact; CreateFn create; PublishFn publish;
    QueryFn query; DrainFn drain; Message message; Release release;
    GetFn get; AttachFn attach; ClearFn clear;
}
Api api={&fact,&create,&publish,&query,&drain,&message,&release,&window_get,&window_attach,&window_clear};
fn bool verify_abi()
{
    uint[29] expected={2,(uint)Range::size,(uint)Node::size,(uint)Snapshot::size,(uint)Request::size,(uint)Target::size,(uint)Status::size,
        (uint)$reflect(Node.states).offset,(uint)$reflect(Node.numbers).offset,(uint)$reflect(Node.indices).offset,(uint)$reflect(Node.strings).offset,
        (uint)$reflect(Node.bounds).offset,(uint)$reflect(Node.anchor).offset,(uint)$reflect(Node.focus).offset,(uint)$reflect(Snapshot.nodes).offset,
        (uint)$reflect(Snapshot.relations).offset,(uint)$reflect(Snapshot.text).offset,(uint)$reflect(Snapshot.characters).offset,
        (uint)$reflect(Request.number).offset,(uint)$reflect(Request.anchor).offset,(uint)$reflect(Request.focus).offset,(uint)$reflect(Request.value).offset,
        (uint)$reflect(Target.wake).offset,256,65536,8192,256,2048,128};
    foreach (i,value:expected) if(api.fact((uint)i)!=value)return false;return true;
}
