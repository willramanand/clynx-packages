// Selected typography/default policy adapted from GPUI Windows direct_write.rs,
// Zed Industries, Apache-2.0. Native packing and COM ABI remain private.
module platform::windows::dwrite;
import platform::windows::dwrite::slots @public, text;
alias slots=module platform::windows::dwrite::slots;
struct Feature { uint tag,value; }
struct TextRange { uint start,length; }
alias CreateTypography=fn int(Object*,Object**);
alias AddFeature=fn int(Object*,Feature);
alias FeatureCount=fn uint(Object*);
alias GetFeature=fn int(Object*,uint,Feature*);
alias SetTypography=fn int(Object*,Object*,TextRange);
alias GetTypography=fn int(Object*,uint,Object**,TextRange*);
fn Feature native_feature(text::FontFeature feature)
{
    uint tag=(uint)feature.tag[0] | ((uint)feature.tag[1]<<8) | ((uint)feature.tag[2]<<16) | ((uint)feature.tag[3]<<24);
    return {tag,feature.value};
}
fn bool apply_features(Object* factory,Object* layout,text::FontFeatures features,uint length,Object** typography)
    => apply_features_range(factory,layout,features,{0,length},typography);
fn bool apply_features_range(Object* factory,Object* layout,text::FontFeatures features,TextRange range,Object** typography)
{
    if (!factory || !layout || !typography || *typography) return false;
    text::FontFeatures? selected=features.canonical(); if (catch selected) return false;
    int status=((CreateTypography)factory.table[slots::IDWRITEFACTORY_CREATETYPOGRAPHY])(factory,typography);
    if (!acquired(status,*typography)) return false;
    Feature[3] defaults={native_feature(text::feature("liga")!!),native_feature(text::feature("clig")!!),native_feature(text::feature("calt")!!)};
    foreach (entry : selected.entries[:selected.count])
    {
        Feature feature=native_feature(entry); bool disabled=false;
        foreach (&standard : defaults)
        {
            if (standard.tag == feature.tag && !feature.value) { standard.value=0; disabled=true; break; }
        }
        if (!disabled && ((AddFeature)(*typography).table[slots::IDWRITETYPOGRAPHY_ADDFONTFEATURE])(*typography,feature)<0) return false;
    }
    foreach (feature : defaults)
    {
        if (((AddFeature)(*typography).table[slots::IDWRITETYPOGRAPHY_ADDFONTFEATURE])(*typography,feature)<0) return false;
    }
    return ((SetTypography)layout.table[slots::IDWRITETEXTLAYOUT_SETTYPOGRAPHY])(layout,*typography,range)>=0;
}
