// Typed named attachment over the existing ordered named context engine.
// Selected Zed GPUI window.rs/keymap.rs contracts, pinned
// f0d896f2c18a543335eb155f729d36b624695591 (Apache-2.0).
module ui::windows;
import gpui,input::bindings,input::typed_bindings,input::typed_named_bindings,input::typed_named_bindings_transport;
fn void? attach_typed_named(KeyDispatchState* work,input::typed_named_bindings::NamedKeymap* source) @private
{
    input::typed_named_bindings::ResolvedKeymap* resolved=mem::new(input::typed_named_bindings::ResolvedKeymap);defer mem::free(resolved);
    defer resolved.release()!!;
    input::typed_named_bindings_transport::resolve_pin(source,&work.scopes,resolved)!;
    foreach(value:resolved.map.values)if(value.kind==input::typed_bindings::ValueKind.TYPED && value.typed.app!=work.window.handle.registry.app)return gpui::WRONG_APP~;
    work.typed_map=mem::new(input::typed_bindings::Keymap);*work.typed_map=resolved.map.take();
    work.map=work.typed_map.routing;work.named=source.routing;work.typed_contexts=resolved.contexts;
    work.typed_named=source;work.named_identity=resolved.source_identity;work.named_revision=resolved.revision;
}
fn void? validate_typed_named(KeyDispatchState* work) @private
{
    work.typed_named.validate()!;
    if(work.typed_named.identity!=work.named_identity || work.typed_named.routing.revision!=work.named_revision)return input::bindings::INVALID_MAP~;
    input::bindings::ScopePath* current=mem::new(input::bindings::ScopePath);defer mem::free(current);
    work.record.tree.key_scopes(work.captured_origin,current)!;
    if(!work.scopes.same(current))return input::bindings::INVALID_MAP~;
}
