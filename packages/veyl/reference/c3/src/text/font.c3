// Copied portable font selector; native font objects never escape the backend.
module text;
import text::unicode;
const FAMILY_LIMIT=127;
enum Slant : uint { NORMAL, OBLIQUE, ITALIC }
enum Stretch : uint { DEFAULT, ULTRA_CONDENSED, EXTRA_CONDENSED, CONDENSED, SEMI_CONDENSED, NORMAL, SEMI_EXPANDED, EXPANDED, EXTRA_EXPANDED, ULTRA_EXPANDED }
struct Font { char[128] storage; uint length,weight; Slant slant; Stretch stretch; WeakFontFile source; FontFeatures features; WeakFontFallbacks fallbacks; WeakFontSet source_set; }
fn Font? font(String family="Segoe UI",uint weight=400,Slant slant=Slant.NORMAL,Stretch stretch=Stretch.NORMAL)
{
    if (!family.len || family.len > FAMILY_LIMIT) return INVALID_TEXT~;
    Font result={.length=(uint)family.len,.weight=weight,.slant=slant,.stretch=stretch};
    foreach (i,byte : family) result.storage[i]=byte;
    return canonical_font(result);
}
fn Font? canonical_font(Font value) @private
{
    if (value.length > FAMILY_LIMIT || value.weight > 999 || value.slant < Slant.NORMAL || value.slant > Slant.ITALIC || value.stretch < Stretch.DEFAULT || value.stretch > Stretch.ULTRA_EXPANDED) return INVALID_TEXT~;
    FontFeatures features=value.features.canonical()!;
    validate_source(value)!;
    validate_fallbacks(value)!;
    Font result={.weight=value.weight ? value.weight : 400,.slant=value.slant,.stretch=value.stretch == Stretch.DEFAULT ? Stretch.NORMAL : value.stretch,.source=value.source,.features=features,.fallbacks=value.fallbacks,.source_set=value.source_set};
    String family=value.length ? (String)value.storage[:value.length] : "Segoe UI";
    if (!unicode::single_line(family)) return INVALID_TEXT~;
    foreach (byte : family) if (!byte) return INVALID_TEXT~;
    result.length=(uint)family.len;
    foreach (i,byte : family) result.storage[i]=byte;
    return result;
}
fn bool same_font(Font a,Font b) @private => same_source(a,b) && same_fallbacks(a,b) && a.length == b.length && a.weight == b.weight && a.slant == b.slant && a.stretch == b.stretch && same_features(a.features,b.features) && (String)a.storage[:a.length] == (String)b.storage[:b.length];
fn Font? Font.canonical(self) => canonical_font(self);
fn uint? Font.copy_family(self,char[] destination)
{
    Font value=canonical_font(self)!;
    if (destination.len < value.length) return TEXT_FULL~;
    foreach (i,byte : value.storage[:value.length]) destination[i]=byte;
    return value.length;
}
