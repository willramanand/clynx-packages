// Selected FontFeatures values/lookup and calt helper adapted from GPUI
// text_system/font_features.rs; Zed Industries, Apache-2.0. Copied C3 storage.
module text;
const FEATURE_LIMIT=16;
excuse { FEATURE_ABSENT }
struct FontFeature { char[4] tag; uint value; }
struct FontFeatures { FontFeature[FEATURE_LIMIT] entries; uint count; }
fn bool valid_feature(FontFeature value) @private
{
    foreach (byte : value.tag)
    {
        if (!((byte>='a' && byte<='z') || (byte>='A' && byte<='Z') || (byte>='0' && byte<='9'))) return false;
    }
    return true;
}
fn bool same_tag(FontFeature a,FontFeature b) @private
{ foreach (i,byte : a.tag) if (byte != b.tag[i]) return false; return true; }
fn FontFeature? feature(String tag,uint value=1)
{
    if (tag.len != 4) return INVALID_TEXT~;
    FontFeature result={.value=value}; foreach (i,byte : tag) result.tag[i]=byte;
    if (!valid_feature(result)) return INVALID_TEXT~;
    return result;
}
fn FontFeatures? FontFeatures.canonical(self)
{
    if (self.count>FEATURE_LIMIT) return INVALID_TEXT~;
    FontFeatures result={.count=self.count};
    foreach (i,entry : self.entries[:self.count])
    {
        if (!valid_feature(entry)) return INVALID_TEXT~;
        result.entries[i]=entry;
    }
    return result;
}
fn FontFeatures? font_features(FontFeature[] entries={})
{
    if (entries.len>FEATURE_LIMIT) return INVALID_TEXT~;
    FontFeatures result={.count=(uint)entries.len};
    foreach (i,entry : entries) result.entries[i]=entry;
    return result.canonical();
}
fn uint? FontFeatures.value(self,String tag)
{
    self=self.canonical()!; FontFeature wanted=feature(tag)!;
    foreach (entry : self.entries[:self.count]) if (same_tag(entry,wanted)) return entry.value;
    return FEATURE_ABSENT~;
}
fn bool? FontFeatures.calt_enabled(self) => self.value("calt")! == 1;
fn FontFeatures disable_ligatures()
{
    FontFeature[1] entries={{{'c','a','l','t'},0}};
    return font_features(entries[..])!!;
}
fn uint? FontFeatures.copy_entries(self,FontFeature[] output)
{
    self=self.canonical()!;
    if (output.len<self.count) return TEXT_FULL~;
    foreach (i,entry : self.entries[:self.count]) output[i]=entry;
    return self.count;
}
fn bool same_features(FontFeatures a,FontFeatures b) @private
{
    if (a.count != b.count) return false;
    foreach (i,entry : a.entries[:a.count]) if (!same_tag(entry,b.entries[i]) || entry.value != b.entries[i].value) return false;
    return true;
}
fn Font? Font.with_features(self,FontFeatures features)
{ self.features=features; return canonical_font(self); }
