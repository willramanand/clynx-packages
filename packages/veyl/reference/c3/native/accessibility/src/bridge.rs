use crate::{model::{self,Projection},packet as p};
use accesskit::{Action,ActionData,ActionHandler,ActionRequest,ActivationHandler,TreeId,TreeUpdate};
use accesskit_windows::{Adapter,HWND,LPARAM,LRESULT,RejectedRequests,WPARAM};
use std::{cell::RefCell,collections::VecDeque,sync::{Arc,Mutex,MutexGuard}};
use windows::Win32::System::Threading::GetCurrentThreadId;

// The vendored provider bounds SetValue in UTF-16 units before conversion. A
// string within our UTF-8 cap never exceeds it in UTF-16 units, so the provider
// cap must equal ours: no false rejects, no larger conversion.
const _:()=assert!(accesskit_windows::MAX_SET_VALUE_UTF16_UNITS==p::REQUEST_TEXT);
// One text move step per position suffices: a document has at most one position per character plus one per run.
const _:()=assert!(accesskit_windows::MAX_TEXT_MOVE_STEPS as usize>=p::CHARACTERS+p::NODES+1);
fn lock<T>(mutex:&Mutex<T>)->MutexGuard<'_,T>{mutex.lock().unwrap_or_else(|poison|poison.into_inner())}
struct QueueState {
    model:Option<Arc<Projection>>,queue:VecDeque<p::Request>,active:bool,closed:bool,faulted:bool,
    demand:u64,dropped:u64,unsupported:u64,failed_wakes:u64,
}
struct WakeTarget {target:p::Target,closed:bool}
pub struct Shared {state:Mutex<QueueState>,wake:Mutex<WakeTarget>}
impl Shared {
    pub fn new(target:p::Target,projection:impl Into<Option<Projection>>)->Self {Self{
        state:Mutex::new(QueueState{model:projection.into().map(Arc::new),queue:VecDeque::with_capacity(p::QUEUE),active:false,closed:false,faulted:false,demand:target.demand,dropped:0,unsupported:0,failed_wakes:0}),
        wake:Mutex::new(WakeTarget{target,closed:false}),
    }}
    fn wake(&self) {
        // Close/NCDESTROY acquires the SAME target lock before the native owner
        // removes its token property or permits HWND reuse. PostMessage is
        // asynchronous: no C3/App callback runs while this lock is held.
        let result={let wake=lock(&self.wake);if wake.closed{return}let t=wake.target;
            match t.wake {Some(post)=>unsafe{post(t.hwnd,t.generation,t.identity,t.message)},None=>-1}};
        if result!=1 {let mut state=lock(&self.state);state.failed_wakes=state.failed_wakes.saturating_add(1);}
    }
    pub fn activate(&self)->Option<TreeUpdate> {
        let update={let mut state=lock(&self.state);if state.closed||state.faulted{return None}
            // The pinned Adapter calls activation only from Inactive. Returning
            // None creates its own Window placeholder, then update_if_active
            // replaces that placeholder with our first complete copied tree.
            // Duplicate demand must not repeatedly invalidate a C3 frame.
            if state.active{return state.model.as_ref().map(|model|model.update.clone())}
            state.active=true;
            if let Some(next)=state.demand.checked_add(1){state.demand=next;state.model.as_ref().map(|model|model.update.clone())}else{state.faulted=true;None}};
        self.wake();update
    }
    pub fn close(&self)->u64 {
        {let mut wake=lock(&self.wake);wake.closed=true;}
        let mut state=lock(&self.state);
        if !state.closed {state.closed=true;state.active=false;state.demand=state.demand.saturating_add(1);state.queue.clear();state.model=None;}
        state.demand
    }
    pub fn fault(&self) {lock(&self.state).faulted=true;self.wake();}
    pub fn projection(&self)->model::Result<Option<Arc<Projection>>> {
        let state=lock(&self.state);if state.closed{return Err(p::CLOSED)}if state.faulted{return Err(p::FAILED)}Ok(state.model.clone())
    }
    pub fn install_projection(&self,projection:Projection)->model::Result<Arc<Projection>> {
        let mut state=lock(&self.state);if state.closed{return Err(p::CLOSED)}if state.faulted{return Err(p::FAILED)}
        let projection=Arc::new(projection);state.model=Some(Arc::clone(&projection));Ok(projection)
    }
    pub fn status(&self)->p::Status {
        let generation=lock(&self.wake).target.generation;
        let state=lock(&self.state);p::Status{
            flags:u32::from(!state.closed)|(u32::from(state.active)<<1)|(u32::from(state.faulted)<<2),pending:state.queue.len() as u32,
            generation,demand:state.demand,tree:state.model.as_ref().map_or(0,|p|p.tree),revision:state.model.as_ref().map_or(0,|p|p.revision),
            dropped:state.dropped,unsupported:state.unsupported,failed_wakes:state.failed_wakes,
        }
    }
    pub fn enqueue(&self,request:ActionRequest) {
        {let mut state=lock(&self.state);if state.closed||state.faulted||!state.active{return}
            let Some(projection)=state.model.as_ref() else{state.unsupported=state.unsupported.saturating_add(1);return};
            let Some(request)=normalize(request,projection) else{state.unsupported=state.unsupported.saturating_add(1);return};
            if state.queue.len()==p::QUEUE {state.dropped=state.dropped.saturating_add(1);return}
            state.queue.push_back(request);
        }self.wake();
    }
    pub fn drain(&self,output:&mut [p::Request])->model::Result<usize> {
        let mut state=lock(&self.state);if state.closed{return Err(p::CLOSED)}
        if output.is_empty()&&!state.queue.is_empty(){return Err(p::CAPACITY)}
        let count=output.len().min(state.queue.len());for slot in &mut output[..count]{*slot=state.queue.pop_front().unwrap();}Ok(count)
    }
}
pub fn normalize(request:ActionRequest,projection:&Projection)->Option<p::Request> {
    if request.target_tree!=TreeId::ROOT{return None}
    let target=*projection.reverse.get(&request.target_node)?;
    let action=request.action as u32;if projection.actions.get(&target.id)?&(1<<action)==0{return None}
    let mut result=p::Request{target,action,..Default::default()};
    if let Some(data)=request.data {match data {
        ActionData::CustomAction(id)=>{result.kind=1;result.custom_id=id;}
        ActionData::Value(value)=>{if value.len()>p::REQUEST_TEXT{return None}result.kind=2;result.length=value.len() as u32;result.value[..value.len()].copy_from_slice(value.as_bytes());}
        ActionData::NumericValue(value)=>{result.kind=3;result.number=value;}
        ActionData::ScrollUnit(unit)=>{result.kind=4;result.unit=unit as u32;}
        ActionData::ScrollHint(hint)=>{result.kind=5;result.hint=hint as u32;}
        ActionData::ScrollToPoint(point)=>{result.kind=6;result.x=point.x;result.y=point.y;}
        ActionData::SetScrollOffset(point)=>{result.kind=7;result.x=point.x;result.y=point.y;}
        ActionData::SetTextSelection(selection)=>{
            let anchor=projection.reverse.get(&selection.anchor.node)?;let focus=projection.reverse.get(&selection.focus.node)?;
            result.kind=8;result.anchor=anchor.id;result.anchor_character=selection.anchor.character_index.try_into().ok()?;
            result.focus=focus.id;result.focus_character=selection.focus.character_index.try_into().ok()?;
        }
    }}
    if !result.number.is_finite()||!result.x.is_finite()||!result.y.is_finite(){return None}
    let valid=match request.action {
        Action::CustomAction=>result.kind==1,Action::ReplaceSelectedText=>result.kind==2,
        Action::ScrollDown|Action::ScrollLeft|Action::ScrollRight|Action::ScrollUp=>result.kind==0||result.kind==4,
        Action::ScrollIntoView=>result.kind==0||result.kind==5,Action::ScrollToPoint=>result.kind==6,
        Action::SetScrollOffset=>result.kind==7,Action::SetTextSelection=>result.kind==8,Action::SetValue=>result.kind==2||result.kind==3,
        _=>result.kind==0,
    };valid.then_some(result)
}
struct Activation(Arc<Shared>);
impl ActivationHandler for Activation {fn request_initial_tree(&mut self)->Option<TreeUpdate>{self.0.activate()}}
struct Actions(Arc<Shared>);
impl ActionHandler for Actions {fn do_action(&mut self,request:ActionRequest){self.0.enqueue(request)}}
pub struct Provider {pub thread:u32,pub shared:Arc<Shared>,adapter:RefCell<Adapter>,rejected:RejectedRequests}
impl Provider {
    pub fn new(target:p::Target,projection:Option<Projection>)->model::Result<Self> {
        if target.hwnd==0||target.identity==0||target.generation==0||target.wake.is_none()||target.focused>1||target.reserved!=0{return Err(p::INVALID)}
        let thread=unsafe{GetCurrentThreadId()};if target.thread!=thread{return Err(p::WRONG_THREAD)}
        let shared=Arc::new(Shared::new(target,projection));
        // Explicit message integration works with an already shown window.
        // SubclassingAdapter::new would panic after first visibility.
        let adapter=Adapter::new(HWND(target.hwnd as *mut _),target.focused!=0,Actions(Arc::clone(&shared)));
        let rejected=adapter.rejected_requests();
        Ok(Self{thread,shared,adapter:RefCell::new(adapter),rejected})
    }
    /// Requests the vendored provider rejected at the UIA boundary (malformed or
    /// oversized client input) never reach `enqueue`; count them as unsupported.
    pub fn status(&self)->p::Status {
        let mut status=self.shared.status();status.unsupported=status.unsupported.saturating_add(self.rejected.get());status
    }
    pub fn publish(&self,packet:&p::Snapshot)->model::Result<()> {
        let previous=self.shared.projection()?;let projection=model::project(packet,previous.as_deref())?;
        if previous.as_ref().is_some_and(|old|packet.revision==old.revision){return Ok(())}
        let events={let mut adapter=self.adapter.try_borrow_mut().map_err(|_|p::BUSY)?;
            let projection=self.shared.install_projection(projection)?;
            adapter.update_if_active(||projection.update.clone())};
        if let Some(events)=events {events.raise();} // outside adapter borrow/queue locks
        Ok(())
    }
    pub fn message(&self,message:u32,wp:usize,lp:isize)->model::Result<Option<isize>> {
        match message {
            0x003d=>{ // WM_GETOBJECT: converting the result calls UIA and can reenter.
                let mut activation=Activation(Arc::clone(&self.shared));
                let response={let mut adapter=self.adapter.try_borrow_mut().map_err(|_|p::BUSY)?;
                    adapter.handle_wm_getobject(WPARAM(wp),LPARAM(lp),&mut activation)};
                Ok(response.map(|response|{let result:LRESULT=response.into();result.0}))
            }
            0x0007|0x0212|0x0232=>{self.focus(true)?;Ok(None)} // SETFOCUS/EXITMENULOOP/EXITSIZEMOVE
            0x0008|0x0211|0x0231=>{self.focus(false)?;Ok(None)}
            0x0082=>{self.shared.close();Ok(None)} // NCDESTROY: revoke wake BEFORE HWND reuse
            _=>Ok(None),
        }
    }
    fn focus(&self,focused:bool)->model::Result<()> {
        let events={let mut adapter=self.adapter.try_borrow_mut().map_err(|_|p::BUSY)?;adapter.update_window_focus_state(focused)};
        if let Some(events)=events{events.raise();}Ok(())
    }
}
