// Typed public value/service facade. Generic copies do not retain resources.
module gpui::globals <Type>;
import gpui @public;
struct Context { gpui::GlobalToken token; }
fn void drop_payload(void* payload) @private
{
    Type* value = payload;
    $if $defined(Type.dispose): value.dispose(); $endif
    mem::free(payload);
}
fn bool? has(gpui::App* app)
{
    gpui::validate_app(app)!;
    if (try index = gpui::global_index(app, Type)) return true;
    return false;
}
macro void? set(gpui::App* app, Type value)
{
    $assert !$defined(Type.dispose) : "Disposable globals require explicit adopt/take or typed service operations";
    uint index = gpui::prepare_global(app, Type)!;
    Type* payload = mem::new(Type); *payload = value;
    gpui::publish_global(app, index, Type, payload, &drop_payload);
}
fn void? adopt(gpui::App* app, Type* source)
{
    if (!source) return gpui::INVALID_GLOBAL~;
    uint index = gpui::prepare_global(app, Type, source)!;
    Type* payload = mem::new(Type); *payload = *source; *source = {};
    gpui::publish_global(app, index, Type, payload, &drop_payload);
}
macro Type? get(gpui::App* app)
{
    $assert !$defined(Type.dispose) : "Disposable globals require explicit clone_owned or typed service operations";
    gpui::GlobalToken token = gpui::begin_global(app, Type, false)!;
    defer gpui::end_global(token, Type);
    return *((Type*)gpui::global_scope(token, Type)!.payload);
}
macro bool? try_get(gpui::App* app, Type* output)
{
    $assert !$defined(Type.dispose) : "Disposable globals require explicit clone_owned or typed service operations";
    if (!output) return gpui::INVALID_GLOBAL~;
    if (!has(app)!) return false;
    Type value = get(app)!; *output = value; return true;
}
macro bool? ensure(gpui::App* app, Type value = {})
{
    $assert !$defined(Type.dispose) : "Disposable globals require explicit adopt/take or typed service operations";
    if (has(app)!) return false;
    set(app, value)!; return true;
}
fn Type? take(gpui::App* app) @nodiscard
{
    Type* payload = gpui::take_global(app, Type)!;
    Type result = *payload; *payload = {}; mem::free(payload); return result;
}
macro Type? remove(gpui::App* app)
{
    $assert !$defined(Type.dispose) : "Disposable global removal requires explicit take or erase";
    return take(app);
}
fn bool? erase(gpui::App* app) => gpui::erase_global(app, Type);
fn Type*? access(Context context, bool writing = false) @private => gpui::global_scope(context.token, Type, writing)!.payload;
macro Type? Context.read(self)
{
    $assert !$defined(Type.dispose) : "Disposable globals require explicit clone_owned or typed service operations";
    return *access(self)!;
}
fn ulong? Context.revision(self) => gpui::global_scope(self.token, Type)!.revision;
fn gpui::App*? Context.app(self) { (void)gpui::global_scope(self.token, Type)!; return self.token.app; }
fn void? Context.notify(self)
{
    gpui::GlobalSlot* slot = gpui::global_scope(self.token, Type, true)!;
    if (slot.revision == ulong::max) return gpui::GENERATION_EXHAUSTED~;
    gpui::global_queue_room(self.token.app, Type)!;
    gpui::enqueue_global(self.token.app, Type); slot.revision++;
}
macro void? Context.set(self, Type value)
{
    $assert !$defined(Type.dispose) : "Disposable globals require explicit adopt/take or typed service operations";
    Type* payload = access(self, true)!;
    self.notify()!; *payload = value;
}
macro Type? Context.clone_owned(self)
{
    $assert $defined(Type.clone) : "Global service cloning requires an explicit clone method";
    return access(self)!.clone();
}
macro void? @read(gpui::App* app; @body(Context context))
{
    Context context = {gpui::begin_global(app, Type, false)!};
    defer gpui::end_global(context.token, Type);
    @body(context);
}
macro void? @update(gpui::App* app; @body(Context context))
{
    Context context = {gpui::begin_global(app, Type, true)!};
    defer gpui::end_global(context.token, Type);
    @body(context);
}
