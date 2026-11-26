module app_action_scope_checks;
import gpui @public,gpui::app_action,gpui::app_action_capture,gpui::app_action_values,gpui::deferred_app,gpui::deferred_values,ui,std::io,libc;
enum Mode {DEFAULT,STOP,RESUME,CANCEL_SELF,CANCEL_OLDER,REPLACE_OLDER,REGISTER,FAIL}
struct Trace {uint calls;uint[64] order;bool registered;}
struct Payload {Trace* trace;uint tag;Mode mode;}
alias Capture=app_action_capture::View{Payload};
Capture escaped;app_action_values::View event_alias;gpui::AppActionControl control_alias;
gpui::Subscription current,older,late;
excuse {EXPECTED_SCOPE_FAULT}
fn void check(bool value,String message){if(!value){io::eprintfn("APP ACTION SCOPE FAILED: %s",message);libc::exit(1);}}
macro bool @fault_is(#expression,fault expected){if(catch error=#expression)return error==expected;return false;}
fn void? callback(Capture capture,app_action_values::View event,gpui::AppActionControl control,gpui::App* app)
{
    Payload value=capture.read()!;Trace* trace=value.trace;trace.order[trace.calls++]=value.tag;
    check(event.action()! == (ui::Action)99 && !event.has_window()!,"App-only callback sees action without a Window");
    check(@fault_is(event.window(),gpui::APP_ACTION_NO_WINDOW),"Absent Window accessor returns a checked fault");
    check(@fault_is(app.close(),gpui::APP_ACTION_BUSY) && @fault_is(app.flush(),app.flushing ? gpui::REENTRANT_FLUSH:gpui::APP_ACTION_BUSY),"App-only frame blocks close and flush");
    check(@fault_is(app.dispatch_global_action((ui::Action)99),gpui::APP_ACTION_BUSY),"Nested App-only dispatch rejects before callbacks");
    if(control_alias.observer.app)
    {check(@fault_is(control_alias.propagate(),gpui::STALE_APP_ACTION) || @fault_is(control_alias.propagate(),gpui::STALE_SUBSCRIPTION),"A prior frame or observer control cannot affect the running callback");}
    escaped=capture;event_alias=event;control_alias=control;capture.set(value)!;
    switch(value.mode)
    {
        case Mode.STOP:control.stop_propagation()!;
        case Mode.RESUME:control.stop_propagation()!;control.propagate()!;
        case Mode.CANCEL_SELF:current.cancel()!;(void)capture.read()!;(void)event.action()!;control.propagate()!;
        case Mode.CANCEL_OLDER:older.cancel()!;
        case Mode.REPLACE_OLDER:older.cancel()!;late=app_action::on_action{Payload}(app,(ui::Action)99,{trace,90,Mode.DEFAULT},&callback)!;
        case Mode.REGISTER:if(!trace.registered){trace.registered=true;late=app_action::on_action{Payload}(app,(ui::Action)99,{trace,91,Mode.STOP},&callback)!;}
        case Mode.FAIL:return EXPECTED_SCOPE_FAULT~;
        default:
    }
}
fn gpui::Subscription watch(gpui::App* app,Trace* trace,uint tag,Mode mode)
{return app_action::on_action{Payload}(app,(ui::Action)99,{trace,tag,mode},&callback)!!;}
fn void? dispatch_from_effect(deferred_values::View{uint} capture,gpui::App* app)
{
    check(capture.read()! == 17 && app.flushing,"Deferred callback runs during ordinary App FIFO flush");
    check(!app.dispatch_global_action((ui::Action)99)!,"An ordinary flush can synchronously dispatch App-only globals");
}
fn void run()
{
    gpui::App* app=mem::new(gpui::App);defer mem::free(app);app.init()!!;Trace trace;
    check(gpui::App::size<=65536 && !app.window_lifecycle && !app.action_state,"Fresh App has bounded size and no action or key report allocation");
    check(!app.has_global_action((ui::Action)99)!! && !app.dispatch_global_action((ui::Action)99)!! && !app.action_state && !app.window_lifecycle,"Unknown App action is a lazy no-op");
    check(@fault_is(app.has_global_action((ui::Action)0),gpui::INVALID_CALLBACK) && @fault_is(app.dispatch_global_action((ui::Action)0),gpui::INVALID_CALLBACK),"Invalid action rejects without allocating callback state");
    older=watch(app,&trace,1,Mode.DEFAULT);current=watch(app,&trace,2,Mode.DEFAULT);
    check(app.has_global_action((ui::Action)99)!! && !app.action_state && !app.window_lifecycle,"Global registration requires no Window or report state");
    check(!app.dispatch_global_action((ui::Action)99)!! && trace.calls==2 && trace.order[0]==2 && trace.order[1]==1,"App-only propagation starts true once and defaults to newest-first continuation");
    check(!app.action_state.frame && !app.window_lifecycle && !app.effect_count,"App-only dispatch creates neither report state nor deferred effects");
    check(@fault_is(escaped.read(),gpui::STALE_APP_ACTION) && @fault_is(event_alias.has_window(),gpui::STALE_APP_ACTION) && @fault_is(control_alias.stop_propagation(),gpui::STALE_APP_ACTION),"Capture event and control expire on return");
    current.cancel()!!;current=watch(app,&trace,3,Mode.RESUME);uint before=trace.calls;
    check(!app.dispatch_global_action((ui::Action)99)!! && trace.calls==before+2,"Explicit propagate can resume a stopped callback before return");
    current.cancel()!!;current=watch(app,&trace,4,Mode.STOP);before=trace.calls;
    check(app.dispatch_global_action((ui::Action)99)!! && trace.calls==before+1,"Explicit stop suppresses older App listeners");
    current.cancel()!!;current=watch(app,&trace,5,Mode.CANCEL_OLDER);before=trace.calls;
    check(!app.dispatch_global_action((ui::Action)99)!! && trace.calls==before+1,"Cancellation skips an older snapshot entry");
    current.cancel()!!;older=watch(app,&trace,6,Mode.DEFAULT);current=watch(app,&trace,7,Mode.REPLACE_OLDER);before=trace.calls;
    check(!app.dispatch_global_action((ui::Action)99)!! && trace.calls==before+1,"Reused canceled observer generation waits for next dispatch");
    late.cancel()!!;current.cancel()!!;current=watch(app,&trace,8,Mode.REGISTER);before=trace.calls;
    check(!app.dispatch_global_action((ui::Action)99)!! && trace.calls==before+1,"New observer waits for next dispatch snapshot");
    check(app.dispatch_global_action((ui::Action)99)!! && trace.calls==before+2 && trace.order[trace.calls-1]==91,"Late observer is newest on the next dispatch");
    late.cancel()!!;current.cancel()!!;current=watch(app,&trace,9,Mode.CANCEL_SELF);
    check(!app.dispatch_global_action((ui::Action)99)!! && !current.app && @fault_is(escaped.read(),gpui::STALE_APP_ACTION),"Self cancellation preserves callback scope through return then invalidates it");
    current=watch(app,&trace,10,Mode.FAIL);
    check(@fault_is(app.dispatch_global_action((ui::Action)99),EXPECTED_SCOPE_FAULT) && !app.action_state.frame && !current.status()!!.running,"Fault unwinds App-only frame and observer running state");
    current.cancel()!!;current=watch(app,&trace,11,Mode.DEFAULT);ulong serial=app.action_state.serial;app.action_state.serial=ulong::max;before=trace.calls;
    check(!app.dispatch_global_action((ui::Action)98)!! && !app.has_global_action((ui::Action)98)!! && !app.action_state.frame,"Unmatched action stays neutral at serial exhaustion");
    check(@fault_is(app.dispatch_global_action((ui::Action)99),gpui::GENERATION_EXHAUSTED) && trace.calls==before && !app.action_state.frame,"Serial exhaustion rejects before callback");
    app.action_state.serial=serial;current.cancel()!!;current=watch(app,&trace,12,Mode.DEFAULT);before=trace.calls;
    (void)deferred_app::schedule{uint}(app,17,&dispatch_from_effect)!!;
    check(app.flush()!!==1 && trace.calls==before+1 && trace.order[trace.calls-1]==12 && !app.action_state.frame && !app.flushing && !app.window_lifecycle,"FIFO effect dispatches globals without a fabricated Window and releases both scopes");
    current.cancel()!!;control_alias={};app.close()!!;
    check(!app.action_state,"App close releases independently owned action state");
    check(@fault_is(event_alias.action(),gpui::APP_CLOSED) && @fault_is(app.dispatch_global_action((ui::Action)99),gpui::APP_CLOSED),"Closed App invalidates escaped event and dispatch before state access");
    io::printn("App-only action scope checks passed.");
}
