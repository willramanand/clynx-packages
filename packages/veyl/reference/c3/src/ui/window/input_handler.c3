// Focused committed provider queries share the checked Window identity.
module ui::windows;
import ui::input_handler @public,input;
fn bool? AnyWindowHandle.input_request(self,ui::input_handler::Request request,ui::input_handler::Reply* output)
{return access(self)!.tree.input_request(request,output);}
fn bool? Context.input_request(self,ui::input_handler::Request request,ui::input_handler::Reply* output)
{return context_data(self)!.tree.input_request(request,output);}
fn bool? AnyWindowHandle.has_input_handler(self)=>access(self)!.tree.has_input_handler();
fn input::TextInput? AnyWindowHandle.input_handler_configuration(self)=>access(self)!.tree.provider_text_input();
