module text;
import text::backend @public;
fn void? TextSystem.enable_missing_glyph_reporting(&self)
{
    text_system_ok(self)!;
    MissingGlyphReporting* state=missing_reporting_state(self);
    backend::set_missing_glyph_sink(self,{self,self.identity}); state.enabled=true;
}
fn void? TextSystem.disable_missing_glyph_reporting(&self)
{
    text_system_ok(self)!; missing_reporting_reset_preflight(self)!;
    // Allocate lazily only for this first explicit reporting operation. Reset
    // on an otherwise untouched service therefore advances abstract1 to2.
    MissingGlyphReporting* state=missing_reporting_state(self);
    backend::set_missing_glyph_sink(self,{}); state.enabled=false;
    missing_reporting_reset(self);
}
