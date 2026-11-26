module missing_glyph_capture_read;
import gpui::missing_glyph_capture;
struct Owned { uint value; }
fn void Owned.dispose(&self) { self.value=0; }
fn void reject(missing_glyph_capture::View{Owned} capture)
{ Owned value=capture.read()!!; }
