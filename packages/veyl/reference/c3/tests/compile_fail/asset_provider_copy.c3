module asset_provider_copy;
import assets, assets::provider;
struct Value { uint owned; }
fn void Value.dispose(&self) { self.owned=0; }
fn bool? load(Value* value,assets::Name name,assets::LoadContext context) => false;
fn void? list(Value* value,assets::Name name,assets::ListContext context) {}
fn void reject_copy(assets::SourceRegistry* sources)
{
    (void)provider::create{Value}(sources,{1},{&load,&list})!!;
}
