module drag_payload_copy;
import gpui,gpui::entity,ui::drag::payload;
fn void reject(gpui::App* app,entity::Entity{payload::Item{uint}} owner)
{payload::Item{uint} copied=owner.read(app)!!;}
