module gpui::released_values <SourceType>;
import gpui @public;
struct View {gpui::ScopeToken token;}
fn gpui::DyingScope*? access(View value) @private
{
    (void)gpui::validate_scope(value.token,true)!;
    gpui::WindowLifecycleState* state=value.token.app.window_lifecycle;
    if(!state || !state.dying || state.dying.scope.slot!=value.token.slot || state.dying.scope.generation!=value.token.generation || state.dying.value_type!=SourceType)return gpui::STALE_CONTEXT~;
    return state.dying;
}
fn gpui::App*? View.app(self){(void)access(self)!;return self.token.app;}
fn gpui::EntityId? View.identity(self)=>access(self)!.entity;
fn bool? View.has_value(self)=>*access(self)!.present;
macro SourceType? View.read(self)
{
    $assert !$defined(SourceType.dispose) : "Disposable released state requires clone_owned or typed operations";
    return *((SourceType*)access(self)!.value);
}
macro SourceType? View.clone_owned(self)
{
    $assert $defined(SourceType.clone) : "Released state cloning requires explicit clone";
    return ((SourceType*)access(self)!.value).clone();
}
fn SourceType? View.take(self)
{
    gpui::DyingScope* scope=access(self)!;if(self.token.app.global_mutating)return gpui::GLOBAL_BUSY~;if(!*scope.present)return gpui::RELEASE_VALUE_EMPTY~;
    SourceType* value=scope.value;SourceType result=*value;*value={};*scope.present=false;return result;
}
fn void? View.adopt(self,SourceType* source)
{
    gpui::DyingScope* scope=access(self)!;
    if(!source || source==scope.value)return gpui::INVALID_ENTITY_STATE~;
    if(self.token.app.global_mutating)return gpui::GLOBAL_BUSY~;
    SourceType* target=scope.value;SourceType old=*target;bool present=*scope.present;
    *target=*source;*source={};*scope.present=true;
    $if $defined(SourceType.dispose):if(present){bool busy=self.token.app.global_mutating;self.token.app.global_mutating=true;defer self.token.app.global_mutating=busy;old.dispose();}$endif
}
macro void? View.set(self,SourceType value)
{
    $assert !$defined(SourceType.dispose) : "Disposable released state requires adopt";
    return self.adopt(&value);
}
