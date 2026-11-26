module missing_glyph_capture_plain;
import gpui,gpui::missing_glyphs,gpui::missing_glyph_capture;
struct Owned { uint value; }
fn void Owned.dispose(&self) { self.value=0; }
fn void? reported(missing_glyph_capture::View{Owned} capture,gpui::MissingGlyphReportView reports,gpui::App* app) {}
fn void reject(gpui::App* app,Owned value)
{ (void)missing_glyphs::on_missing_glyphs{Owned}(app,value,&reported)!!; }
