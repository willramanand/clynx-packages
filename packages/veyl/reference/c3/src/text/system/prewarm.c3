// Selected prewarm operation adapts pinned GPUI text_system.rs:365-374.
// Zed Industries, Apache-2.0. Explicit checked main-thread ownership is C3 policy.
module text;
import text::backend @public;
// Resolve sequentially through the ordinary provider/primary-fallback policy.
// A failed later descriptor leaves earlier resolution cache entries available;
// no backend call occurs until every descriptor resolves successfully.
// This service stays on its owning thread; this call schedules no executor work.
fn void? TextSystem.prewarm_fonts(&self,Font[] fonts)
{
    text_system_ok(self)!;
    FontId[FONT_SERVICE_LIMIT] resolved; uint count;
    foreach (font : fonts)
    {
        FontId id=self.resolve_font(font)!; bool duplicate=false;
        foreach (previous : resolved[:count])
            if (previous.equals(id)) { duplicate=true; break; }
        if (duplicate) continue;
        if (count==FONT_SERVICE_LIMIT) return TEXT_FULL~;
        resolved[count++]=id;
    }
    // Borrow actual checked faces for the duration of this synchronous hook;
    // parent-local FontIds alone cannot identify a face in a native backend.
    backend::FaceData*[FONT_SERVICE_LIMIT] faces;
    foreach (i,id : resolved[:count]) faces[i]=&font_entry(self,id)!.face;
    backend::prewarm_fonts(faces[:count]);
}
