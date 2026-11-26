module text;
import input, ownership, std::math, text::backend @public;
fn void clear_line_wrappers(TextSystem* system) @private
{
    LineWrapperPool* pool=&system.state.wrappers;
    foreach (&idle : pool.idle) { mem::free(idle.data); *idle={}; }
    pool.idle_count=0; pool.idle_next=0;
}
fn void? close_line_wrappers(TextSystem* system) @private
{
    foreach (slot : system.state.wrappers.slots) if (slot.data) return ownership::OWNERS_REMAIN~;
    clear_line_wrappers(system);
}
fn WrapperSlot*? wrapper_slot(LineWrapperHandle value) @private
{
    if (!value.system) return ownership::STALE_HANDLE~;
    text_system_ok(value.system)!;
    if (value.identity!=value.system.identity || !value.slot || value.slot>LINE_WRAPPER_LIMIT) return ownership::STALE_HANDLE~;
    WrapperSlot* slot=&value.system.state.wrappers.slots[value.slot-1];
    if (!slot.data || slot.generation!=value.generation) return ownership::STALE_HANDLE~;
    return slot;
}
fn WrapperData*? wrapper_data(LineWrapperHandle value) @private
{
    WrapperData* data=wrapper_slot(value)!.data;
    // Font clear expires measurement authority even when every width was cached.
    (void)font_entry(value.system,data.font)!;
    return data;
}
fn LineWrapperHandle? TextSystem.line_wrapper(&self,Font font,float size)
{
    text_system_ok(self)!; valid("",size)!;
    LineWrapperPool* pool=&self.state.wrappers;
    uint index=LINE_WRAPPER_LIMIT;
    foreach (i,slot : pool.slots) if (!slot.data && slot.generation<ulong::max) { index=(uint)i; break; }
    if (index==LINE_WRAPPER_LIMIT) return TEXT_FULL~;
    FontId id=self.resolve_font(font)!;
    WrapperData* data=null;
    foreach (&idle : pool.idle)
    {
        if (!idle.data || !idle.data.font.equals(id) || idle.data.size!=size) continue;
        data=idle.data; *idle={}; pool.idle_count--; break;
    }
    if (!data) { data=mem::new(WrapperData); data.font=id; data.size=size; }
    WrapperSlot* slot=&pool.slots[index]; slot.data=data; slot.generation++;
    return {self,self.identity,slot.generation,index+1};
}
fn LineWrapperHandle LineWrapperHandle.take(&self)
{ LineWrapperHandle value=*self; *self={}; return value; }
fn void? LineWrapperHandle.release(&self)
{
    WrapperSlot* slot=wrapper_slot(*self)!;
    WrapperData* data=slot.data; LineWrapperPool* pool=&self.system.state.wrappers;
    slot.data=null;
    if (data.font.epoch!=self.system.epoch) { mem::free(data); }
    else
    {
        uint index=LINE_WRAPPER_POOL_LIMIT;
        foreach (i,idle : pool.idle) if (!idle.data) { index=(uint)i; break; }
        if (index==LINE_WRAPPER_POOL_LIMIT)
        { index=pool.idle_next; mem::free(pool.idle[index].data); }
        else { pool.idle_count++; }
        pool.idle[index].data=data; pool.idle_next=(index+1)%LINE_WRAPPER_POOL_LIMIT;
    }
    *self={};
}
fn void LineWrapperHandle.dispose(&self) { if (self.system) self.release()!!; }
fn float? wrapper_char_width(LineWrapperHandle value,WrapperData* data,uint scalar) @private
{
    if (scalar<128 && data.widths.ascii_set[scalar]) return data.widths.ascii[scalar];
    if (scalar>=128) foreach (entry : data.widths.other[:data.widths.count]) if (entry.scalar==scalar) return entry.width;
    FontEntry* font=font_entry(value.system,data.font)!;
    char[4] bytes; String encoded=input::encode((input::Scalar)scalar,bytes[..])!;
    backend::Layout layout; defer layout.close();
    if (!layout.open_isolated_scalar(encoded,data.size,font.font)) return TEXT_FAILED~;
    float width=layout.metrics.trailing_width;
    if (!math::is_finite(width) || width<0 || width>1000000) return TEXT_FAILED~;
    if (scalar<128) { data.widths.ascii[scalar]=width; data.widths.ascii_set[scalar]=true; }
    else
    {
        uint index=data.widths.count<LINE_WRAPPER_OTHER_LIMIT ? data.widths.count++ : data.widths.next;
        data.widths.other[index]={scalar,width}; data.widths.next=(index+1)%LINE_WRAPPER_OTHER_LIMIT;
    }
    return width;
}



