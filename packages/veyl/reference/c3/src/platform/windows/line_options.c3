// Private native line-spacing and optional character-spacing application.
// GPUI baseline centering adapted under Apache-2.0; tracking is original.
module platform::windows::dwrite;
import text, std::math, platform::windows::dwrite::slots @public;
alias slots=module platform::windows::dwrite::slots;
alias SetLineSpacing=fn int(Object*,uint,float,float);
alias GetLineSpacing=fn int(Object*,uint*,float*,float*);
alias SetCharacterSpacing=fn int(Object*,float,float,float,TextRange);
alias GetCharacterSpacing=fn int(Object*,uint,float*,float*,float*,TextRange*);
Guid layout1_guid={0x9064d822,0x80a7,0x465c,{0xa9,0x86,0xdf,0x65,0xf7,0x8b,0x8f,0xeb}};
fn bool Layout.apply_options(&self,text::LineOptions options,uint length)
{
    if (!options.valid() || !self.layout) return false;
    if (options.tracking && length)
    {
        Object* extended; defer release(&extended);
        int status=((QueryObject)self.layout.table[0])(self.layout,&layout1_guid,&extended);
        if (!acquired(status,extended)) return false;
        if (((SetCharacterSpacing)extended.table[slots::IDWRITETEXTLAYOUT1_SETCHARACTERSPACING])(extended,0,options.tracking,0,{0,length})<0) return false;
        if (!self.refresh_metrics()) return false;
    }
    if (options.height)
    {
        float baseline=self.baseline+(options.height-self.metrics.height)/2;
        if (!math::is_finite(baseline)) return false;
        if (((SetLineSpacing)self.layout.table[slots::IDWRITETEXTFORMAT_SETLINESPACING])(self.layout,1,options.height,baseline)<0) return false;
        self.uniform=true;
        if (!self.refresh_metrics()) return false;
    }
    return true;
}
