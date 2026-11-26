// Private IUnknown drawing-effect markers. Ranged next-up font sizes follow the
// pinned GPUI Windows paint-boundary ligature policy; Zed, Apache-2.0.
module platform::windows::dwrite;
import text, std::math, platform::windows::dwrite::slots @public;
alias slots=module platform::windows::dwrite::slots;
alias EffectQuery=fn int(Effect*,Guid*,void**);
alias EffectRef=fn uint(Effect*);
struct EffectTable { EffectQuery query; EffectRef add,release; }
struct Effect { EffectTable* table; uint refs; bool active; }
alias SetEffect=fn int(Object*,Object*,TextRange);
alias SetSize=fn int(Object*,float,TextRange);
uint live_effects;
fn int effect_query(Effect* self,Guid* iid,void** output)
{
    if (!output) return -2147467261; *output=null;
    if (!self.active || !iid || !equals(*iid,unknown_guid)) return -2147467262;
    *output=self; self.refs++; return 0;
}
fn uint effect_add(Effect* self) { self.refs++; return self.refs; }
fn uint effect_release(Effect* self) { if (self.refs) self.refs--; return self.refs; }
EffectTable effect_table={&effect_query,&effect_add,&effect_release};
fn void Effect.close(&self)
{
    if (!self.active) return;
    self.active=false; (void)effect_release(self); live_effects--;
}
fn bool Layout.set_effects(&self,uint[] lengths,float size)
{
    if (!self.layout || self.effect_count || lengths.len>text::FONT_RUN_LIMIT) return false;
    uint offset=0;
    float native_size=(float)size;
    foreach (i,length : lengths)
    {
        if (!length || length>2048-offset) return false;
        Effect* effect=&self.effects[i]; *effect={&effect_table,1,true}; self.effect_count++; live_effects++;
        TextRange range={offset,length}; offset+=length;
        if (((SetEffect)self.layout.table[slots::IDWRITETEXTLAYOUT_SETDRAWINGEFFECT])(self.layout,(Object*)effect,range)<0) return false;
        if (i && ((SetSize)self.layout.table[slots::IDWRITETEXTLAYOUT_SETFONTSIZE])(self.layout,i%2 ? native_size.nexthigher() : native_size,range)<0) return false;
    }
    return self.refresh_metrics();
}
