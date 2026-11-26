module platform::windows::cursor @private;
extern fn int hide() @cname("platform_cursor_hide_until_mouse_moves");
extern fn int visible(uint* output) @cname("platform_cursor_visible");
extern fn uint fact(uint field) @cname("platform_cursor_fact");
alias HideFn=fn int();alias ReadFn=fn int(uint*);alias FactFn=fn uint(uint);
struct Api {HideFn hide;ReadFn visible;FactFn fact;}
Api api={&hide,&visible,&fact};
fn bool verify(){return api.hide&&api.visible&&api.fact&&api.fact(0)==1&&api.fact(1)==4&&api.fact(2)==20;}
