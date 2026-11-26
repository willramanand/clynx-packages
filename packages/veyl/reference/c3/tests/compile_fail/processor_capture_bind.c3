module invalid_processor_capture_bind;
import ui::processor,gpui::entity,ui::windows;
struct Resource {uint id;}
fn void Resource.dispose(&self){}
fn uint? callback(processor::View{uint,Resource,uint,uint} capture,entity::Context{uint} model,uint event,windows::Context window)=>event;
fn int main(){processor::Registry{uint,Resource,uint,uint} registry;entity::Context{uint} context;(void)processor::bind{uint,Resource,uint,uint}(&registry,context,{1},&callback)!!;return 0;}
