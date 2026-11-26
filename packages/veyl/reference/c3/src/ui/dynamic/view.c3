// Owned erased views retain their checked model identity when attached.
module ui::dynamic;
import ui::views @public;
import ui::elements @public, gpui;
alias el=module ui::elements;
alias views=module ui::views;
fn void* view_value(void* payload) @private => payload;
fn void view_drop(void* payload) @private { views::AnyView* value=payload; value.dispose(); }
fn void view_free(void* payload) @private { mem::free(payload); }
fn el::Node? view_attach(Data* data, el::Frame frame, el::Node parent) @private
{
    views::AnyView* value=data.payload; return value.mount(frame,parent,data.description.value);
}
fn AnyElement? Registry.view(&self, el::Element source, views::AnyView* value)
{
    registry_ok(self)!;
    if (!value) return el::INVALID_VIEW~;
    (void)value.id()!;
    if (value.registry.app != self.app) return gpui::WRONG_APP~;
    Description* copy=description(self,source)!; defer catch drop_description(copy);
    views::AnyView* box=mem::new(views::AnyView); defer catch mem::free(box); *box=*value;
    AnyElement result=register_value(self,views::AnyView,copy,box,{&view_attach,&view_value,&view_drop,&view_free})!;
    *value={}; return result;
}
