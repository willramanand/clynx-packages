module ui::windows;
import input,ui::elements @public;
fn ui::elements::EventResult? AnyWindowHandle.dispatch_batch_event(self,input::Batch* batch,uint index)
{
    if(!batch||index>=batch.count||batch.count>input::CAPACITY)return input::INVALID_EVENT~;
    if(!input::file_kind(batch.storage[index].kind))return self.dispatch_event(batch.storage[index]);
    Context context=begin_context(self)!;defer end_context(context);Record* record=context_data(context)!;
    ui::elements::EventResult result=record.tree.dispatch_batch_event(batch,index)!;self.refresh()!;return result;
}
