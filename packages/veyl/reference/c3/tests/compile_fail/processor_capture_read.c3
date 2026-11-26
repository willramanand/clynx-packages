module invalid_processor_capture_read;
import ui::processor;
struct Resource {uint id;}
fn void Resource.dispose(&self){}
fn int main(){processor::View{uint,Resource,uint,uint} capture;Resource copied=capture.read()!!;return (int)copied.id;}
