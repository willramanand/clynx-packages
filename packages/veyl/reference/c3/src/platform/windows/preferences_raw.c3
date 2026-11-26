module platform::windows::preferences @private;
struct Packet {uint abi,appearance,flags;uint foreground,background,accent,contrast_foreground,contrast_background,highlight,highlight_text,disabled_text;}
alias QueryFn=fn int(uint abi,Packet* output);alias FactFn=fn uint(uint field);
extern fn int query(uint abi,Packet* output) @cname("platform_preferences_query");
extern fn uint fact(uint field) @cname("platform_preferences_fact");
struct Api {QueryFn query;FactFn fact;}
Api api={&query,&fact};
fn bool verify_abi()
{
    uint[12] expected={1,(uint)Packet::size,(uint)$reflect(Packet.foreground).offset,(uint)$reflect(Packet.contrast_foreground).offset,(uint)$reflect(Packet.disabled_text).offset,4,1,0,5,0x42,0x1042,1};
    if(!api.query||!api.fact)return false;foreach(i,value:expected)if(api.fact((uint)i)!=value)return false;return true;
}
