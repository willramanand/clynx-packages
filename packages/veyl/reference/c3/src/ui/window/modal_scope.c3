// Narrow private authority while an outer desktop poll owns its native target.
// Public busy guards remain active; only checked internal paint paths use it.
module ui::windows;
import gpui @public;
struct ModalAccess @private {AnyWindowHandle handle;ulong serial;}
fn bool modal_updates_allowed(Record* record) @private=>record.modal_active&&record.modal_updates;
fn Record*? modal_record(ModalAccess permit) @private
{
    Record* record=access(permit.handle)!;
    if(!permit.serial||!record.modal_active||record.modal_serial!=permit.serial||!record.desktop_busy||permit.handle.registry.mutating)return WINDOW_BUSY~;
    return record;
}
fn ModalAccess? begin_modal_access(AnyWindowHandle handle) @private
{
    Record* record=access(handle)!;gpui::App* app=handle.registry.app;
    if(record.access!=Access.NONE||!record.desktop_busy||record.modal_active||handle.registry.mutating||app.active_scopes||app.reserved_creations||app.flushing||app.global_mutating||app.capture.active||(app.frames&&app.frames.delivering))return WINDOW_BUSY~;
    if(record.modal_serial==ulong::max)return gpui::GENERATION_EXHAUSTED~;
    record.modal_serial++;record.modal_active=true;record.modal_updates=false;return{handle,record.modal_serial};
}
fn void? modal_updates(ModalAccess permit,bool allowed) @private
{Record* record=modal_record(permit)!;if(record.access!=Access.NONE)return WINDOW_BUSY~;record.modal_updates=allowed;}
fn void end_modal_access(ModalAccess permit) @private
{Record* record=modal_record(permit)!!;record.modal_updates=false;record.modal_active=false;}
fn bool valid_modal_access(ModalAccess* permit,AnyWindowHandle handle) @private
{
    if(!permit||permit.handle.registry!=handle.registry||!permit.handle.id.equals(handle.id))return false;
    if(catch modal_record(*permit))return false;return true;
}
fn bool? render_modal(ModalAccess permit) @private
{(void)modal_record(permit)!;return render_window(permit.handle,&permit);}
