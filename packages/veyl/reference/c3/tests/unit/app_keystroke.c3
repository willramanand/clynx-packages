module app_keystroke_checks;
import gpui @public,gpui::app_keystroke_observation,gpui::app_keystroke_capture,gpui::keystroke_values;
import ui::windows @public,input,input::bindings,key_consumer_checks @public,window_observation_checks @public,std::io,libc;
alias windows=module ui::windows;alias consumer=module key_consumer_checks;alias fakes=module window_observation_checks;
struct Trace {uint calls,drops,clones,owners;bool cancel,fail;windows::WindowId event;windows::KeystrokeSnapshot snapshot;}
struct Payload {Trace* trace;uint marker;}
struct Owned {Trace* trace;bool live;}
alias Capture=app_keystroke_capture::View{Payload};
Capture escaped;keystroke_values::AppView escaped_report;gpui::Subscription current;excuse {EXPECTED_APP_KEY_FAULT}
fn void check(bool value,String message){if(!value){io::eprintfn("APP KEYSTROKE FAILED: %s",message);libc::exit(1);}}
macro bool @fault_is(#expression,fault expected){if(catch error=#expression)return error==expected;return false;}
fn void Owned.dispose(&self){if(self.live){self.trace.drops++;self.trace.owners--;*self={};}}
fn Owned? Owned.clone(self){self.trace.clones++;self.trace.owners++;return self;}
fn void? reported(Capture capture,keystroke_values::AppView report,gpui::App* app,windows::Context window)
{
    Payload payload=capture.read()!;payload.trace.calls++;payload.trace.event=window.info()!.id;report.snapshot(&payload.trace.snapshot)!;
    payload.marker++;capture.set(payload)!;check(capture.read()!.marker==payload.marker && capture.app()! ==app,"App capture mutation uses checked current invocation without model scope");
    escaped=capture;escaped_report=report;
    check(@fault_is(app.flush(),gpui::REENTRANT_FLUSH),"App-only callback cannot recursively flush");
    if(payload.trace.cancel){current.cancel()!;(void)capture.read()!;(void)report.info()!;}
    if(payload.trace.fail)return EXPECTED_APP_KEY_FAULT~;
}
fn void? owned_reported(app_keystroke_capture::View{Owned} capture,keystroke_values::AppView report,gpui::App* app,windows::Context window)
{Owned value=capture.clone_owned()!;value.trace.calls++;value.dispose();(void)report.info()!;}
fn void no_entity_owner()
{
    gpui::App* app=mem::new(gpui::App);app.init()!!;Trace* trace=mem::new(Trace);Owned payload={trace,true};trace.owners=1;
    gpui::Subscription token=app_keystroke_observation::adopt{Owned}(app,&payload,&owned_reported)!!;
    check(!payload.live && !app.live_entities && !app.live_stores && !app.observers[token.slot-1].target.store,"App observer requires no entity, store or registration Window");
    app.close()!!;check(trace.drops==1 && !trace.owners,"App close disposes standalone adopted capture exactly once");mem::free(trace);mem::free(app);
}
fn void delivery_and_scope()
{
    fakes::Fixture* f=consumer::fixture();Trace* trace=mem::new(Trace);defer mem::free(trace);input::bindings::Keymap map;consumer::Trace body;
    current=app_keystroke_observation::observe{Payload}(&f.app,{trace,5},&reported)!!;
    (void)consumer::dispatch(f,&map,consumer::down(input::Key.F8),0,&body)!!;
    check(!trace.calls && f.app.flush()!!==1 && trace.calls==1 && trace.event.equals(f.a.id) && trace.snapshot.info.keystroke.key.value()!!=="f8","Standalone App callback receives actual copied event Window report");
    check(@fault_is(escaped.read(),gpui::STALE_CONTEXT) && @fault_is(escaped_report.info(),gpui::STALE_CONTEXT),"Standalone capture/report aliases expire after callback");
    trace.fail=true;(void)consumer::dispatch(f,&map,consumer::down(input::Key.F9),1,&body)!!;
    check(@fault_is(f.app.flush(),EXPECTED_APP_KEY_FAULT) && !f.app.window_lifecycle.keys.live,"Fault releases standalone report packet");trace.fail=false;
    trace.cancel=true;(void)consumer::dispatch(f,&map,consumer::down(input::Key.F10),2,&body)!!;
    check(f.app.flush()!!==1 && !current.app && @fault_is(escaped_report.info(),gpui::STALE_CONTEXT),"Self cancellation retains running views then expires them");
    Owned payload={trace,true};trace.owners=1;current=app_keystroke_observation::adopt{Owned}(&f.app,&payload,&owned_reported)!!;
    (void)consumer::dispatch(f,&map,consumer::down(input::Key.F11),3,&body)!!;(void)f.app.flush()!!;current.cancel()!!;
    check(trace.clones==1 && trace.drops==2 && !trace.owners,"Explicit owned capture clone and cancellation balance");
    f.close();mem::free(f);
}
fn void run(){no_entity_owner();delivery_and_scope();io::printn("Standalone App keystroke observer checks passed");}
