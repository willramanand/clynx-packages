// Selected AsyncWindowContext AppContext construction policy, Zed GPUI,
// Apache-2.0. C3 adapters preserve explicit candidates and scoped authority.
module ui::window_app_context <Type>;
import gpui @public, gpui::app_context @public, gpui::entity @public, ui::windows @public;
alias common=module gpui::app_context;
alias windows=module ui::windows;
alias entity=module gpui::entity;
alias Store=entity::Store{Type};
alias Entity=entity::Entity{Type};
alias Reservation=entity::Reservation{Type};
alias Construction=entity::Construction{Type};

// These are copied associated origins. Each operation attempts a fresh scope;
// an already active matching window never grants this value scope authority.
macro Entity? new(windows::VisualOrigin origin,Store* store,Type value)
{
    windows::ConstructionEntry entry=windows::begin_app_construction(origin)!;
    defer windows::end_app_construction(&entry);
    return common::new{Type}(entry.app,store,value);
}
macro Entity? adopt(windows::VisualOrigin origin,Store* store,Type* source)
{
    windows::ConstructionEntry entry=windows::begin_app_construction(origin)!;
    defer windows::end_app_construction(&entry);
    return common::adopt{Type}(entry.app,store,source);
}
macro Entity? @new(windows::VisualOrigin origin,Store* store,Type* source; @body(Construction construction))
{
    windows::ConstructionEntry entry=windows::begin_app_construction(origin)!;
    defer windows::end_app_construction(&entry);
    return common::@new{Type}(entry.app,store,source; Construction construction)
    { @body(construction); };
}
// Reservation itself does not enter a window or emit a creation effect.
macro Reservation? reserve_entity(windows::VisualOrigin origin,Store* store)
{ return common::reserve_entity{Type}(origin.app()!,store); }
macro Entity? insert_entity(windows::VisualOrigin origin,Store* store,Reservation* reservation,Type value)
{
    windows::ConstructionEntry entry=windows::begin_app_construction(origin)!;
    defer windows::end_app_construction(&entry);
    return common::insert_entity{Type}(entry.app,store,reservation,value);
}
macro Entity? insert_adopt(windows::VisualOrigin origin,Store* store,Reservation* reservation,Type* source)
{
    windows::ConstructionEntry entry=windows::begin_app_construction(origin)!;
    defer windows::end_app_construction(&entry);
    return common::insert_adopt{Type}(entry.app,store,reservation,source);
}
macro Entity? @insert_entity(windows::VisualOrigin origin,Store* store,Reservation* reservation,Type* source; @body(Construction construction))
{
    windows::ConstructionEntry entry=windows::begin_app_construction(origin)!;
    defer windows::end_app_construction(&entry);
    return common::@insert_entity{Type}(entry.app,store,reservation,source; Construction construction)
    { @body(construction); };
}
