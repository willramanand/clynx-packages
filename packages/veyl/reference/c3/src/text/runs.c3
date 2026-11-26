// Selected UTF8 FontRun lengths and single-layout font ranges follow GPUI
// text_system.rs/gpui_windows/direct_write.rs; Zed Industries, Apache-2.0.
// Bounded copied C3 storage and checked weak source identities are original.
module text;
import text::unicode;
const FONT_RUN_LIMIT=16;
struct FontRun { uint length; Font font; }
struct FontRuns { FontRun[FONT_RUN_LIMIT] entries; uint count; }
fn FontRuns? font_runs_value(String value,FontRun[] entries,bool paragraph) @private
{
    if (entries.len>FONT_RUN_LIMIT || value.len>MAX_TEXT || !(paragraph ? paragraph_utf8(value) : unicode::single_line(value))) return INVALID_TEXT~;
    FontRuns result; uint offset=0;
    foreach (entry : entries)
    {
        if (!entry.length || entry.length>value.len-offset) return INVALID_TEXT~;
        offset+=entry.length;
        if (offset<value.len && (value[offset]&0xc0) == 0x80) return INVALID_TEXT~;
        entry.font=canonical_font(entry.font)!;
        if (result.count && same_font(result.entries[result.count-1].font,entry.font)) { result.entries[result.count-1].length+=entry.length; }
        else { result.entries[result.count++]=entry; }
    }
    if (offset != value.len) return INVALID_TEXT~;
    return result;
}
fn FontRuns? font_runs(String value,FontRun[] entries) => font_runs_value(value,entries,false);
fn FontRuns? paragraph_runs(String value,FontRun[] entries) => font_runs_value(value,entries,true);
fn FontRuns? FontRuns.canonical_paragraph(self,String value)
{ if (self.count>FONT_RUN_LIMIT) return INVALID_TEXT~; return paragraph_runs(value,self.entries[:self.count]); }
fn FontRuns? FontRuns.canonical(self,String value)
{
    if (self.count>FONT_RUN_LIMIT) return INVALID_TEXT~;
    return font_runs(value,self.entries[:self.count]);
}
fn uint? FontRuns.copy_entries(self,String value,FontRun[] output)
{
    self=self.canonical(value)!;
    if (output.len<self.count) return TEXT_FULL~;
    foreach (i,entry : self.entries[:self.count]) output[i]=entry;
    return self.count;
}
fn bool same_runs(FontRuns a,FontRuns b) @private
{
    if (a.count != b.count) return false;
    foreach (i,entry : a.entries[:a.count]) if (entry.length != b.entries[i].length || !same_font(entry.font,b.entries[i].font)) return false;
    return true;
}

// Cache keys already live in checked private storage; compare through borrowed
// pointers rather than materializing two complete bounded run arrays.
fn bool same_runs_ref(FontRuns* a,FontRuns* b) @noinline @private
{
    if(a.count!=b.count)return false;
    foreach(i,&entry:a.entries[:a.count])if(entry.length!=b.entries[i].length || !same_font(entry.font,b.entries[i].font))return false;
    return true;
}
