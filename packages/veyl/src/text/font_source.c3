// Private typed owner for either public source kind. No native ABI here.
module text;
import text::backend @public;
struct SourcePin @private { FontFile file; FontSet collection; }
fn void SourcePin.dispose(&self) { self.collection.dispose(); self.file.dispose(); *self={}; }
fn bool set_sourced(Font font) @private
{ return font.source_set.registry || font.source_set.token.registry || font.source_set.token.registry_identity || font.source_set.token.slot || font.source_set.token.generation; }
fn bool sourced(Font font) @private => file_sourced(font) || set_sourced(font);
fn SourcePin? pin_font_source(Font font) @private
{
    if (file_sourced(font) && set_sourced(font)) return INVALID_TEXT~;
    SourcePin result;
    if (file_sourced(font)) { result.file=font.source.upgrade()!; }
    else if (set_sourced(font)) { result.collection=font.source_set.upgrade()!; }
    return result;
}
fn backend::FontData*? source_data(SourcePin pin) @private
{
    if (pin.file.registry) return &font_resource(pin.file)!.data;
    if (pin.collection.registry) return &font_set_resource(pin.collection)!.data;
    return INVALID_FONT_FILE~;
}
