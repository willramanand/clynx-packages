//! Private synchronous ABI. The window owns one Rc; every call takes a temporary
//! main-thread reference so UIA event/GETOBJECT reentrancy can retire its owner.
use crate::{bridge::Provider,model,packet as p};
use std::{ffi::c_void,panic::{catch_unwind,AssertUnwindSafe},rc::Rc};
use windows::Win32::System::Threading::GetCurrentThreadId;
fn boundary(body:impl FnOnce()->model::Result<()>)->i32 {
    catch_unwind(AssertUnwindSafe(body)).map_or(p::FAILED,|result|result.err().unwrap_or(p::OK))
}
unsafe fn hold(raw:*const c_void)->model::Result<Rc<Provider>> {
    if raw.is_null()||!(raw as usize).is_multiple_of(std::mem::align_of::<Provider>()){return Err(p::INVALID)}
    let raw=raw.cast::<Provider>();
    if unsafe{(*raw).thread}!=unsafe{GetCurrentThreadId()}{return Err(p::WRONG_THREAD)}
    unsafe{Rc::increment_strong_count(raw);Ok(Rc::from_raw(raw))}
}
fn checked<'a,T>(pointer:*const T)->model::Result<&'a T> {
    if pointer.is_null()||!(pointer as usize).is_multiple_of(std::mem::align_of::<T>()){return Err(p::INVALID)}
    Ok(unsafe{&*pointer})
}
fn aligned<T>(pointer:*const T)->bool {!pointer.is_null()&&(pointer as usize).is_multiple_of(std::mem::align_of::<T>())}
#[unsafe(no_mangle)] pub extern "C" fn ptah_accessibility_fact(index:u32)->u32 {p::fact(index)}
#[unsafe(no_mangle)] pub unsafe extern "C" fn ptah_accessibility_create(target:*const p::Target,packet:*const p::Snapshot,out:*mut *const c_void)->i32 {
    boundary(||{if !aligned(out){return Err(p::INVALID)}unsafe{*out=std::ptr::null()};
        // ABI2 permits null only for initial installation. Publishing remains
        // non-null/full-tree, and binds the first portable tree identity.
        let target=*checked(target)?;let projection=if packet.is_null(){None}else{Some(model::project(checked(packet)?,None)?)};
        let provider=Rc::new(Provider::new(target,projection)?);
        unsafe{*out=Rc::into_raw(provider).cast()};Ok(())})
}
#[unsafe(no_mangle)] pub unsafe extern "C" fn ptah_accessibility_publish(raw:*const c_void,packet:*const p::Snapshot)->i32 {
    boundary(||{let provider=unsafe{hold(raw)}?;
        let result=catch_unwind(AssertUnwindSafe(||provider.publish(checked(packet)?)));
        match result {Ok(result)=>result,Err(_)=>{provider.shared.fault();Err(p::FAILED)}}})
}
#[unsafe(no_mangle)] pub unsafe extern "C" fn ptah_accessibility_status(raw:*const c_void,out:*mut p::Status)->i32 {
    boundary(||{let provider=unsafe{hold(raw)}?;if !aligned(out){return Err(p::INVALID)}unsafe{*out=provider.status()};Ok(())})
}
#[unsafe(no_mangle)] pub unsafe extern "C" fn ptah_accessibility_drain(raw:*const c_void,out:*mut p::Request,capacity:u32,count:*mut u32)->i32 {
    boundary(||{let provider=unsafe{hold(raw)}?;if !aligned(count)||capacity as usize>p::QUEUE||(capacity>0&&!aligned(out)){return Err(p::INVALID)}
        let output=if capacity==0{&mut []}else{unsafe{std::slice::from_raw_parts_mut(out,capacity as usize)}};
        let amount=provider.shared.drain(output)?;unsafe{*count=amount as u32};Ok(())})
}
#[unsafe(no_mangle)] pub unsafe extern "C" fn ptah_accessibility_message(raw:*const c_void,message:u32,wp:usize,lp:isize,result:*mut isize)->i32 {
    // 1 handled,0 unhandled,-error. Native always forwards ordinary window work.
    let outcome=catch_unwind(AssertUnwindSafe(||{let provider=unsafe{hold(raw)}?;
        let response=catch_unwind(AssertUnwindSafe(||provider.message(message,wp,lp)));
        match response {Ok(response)=>response,Err(_)=>{provider.shared.fault();Err(p::FAILED)}}}));
    match outcome {Ok(Ok(Some(value)))=>{if !aligned(result){return -p::INVALID}unsafe{*result=value};1},Ok(Ok(None))=>0,Ok(Err(error))=>-error,Err(_)=>-p::FAILED}
}
#[unsafe(no_mangle)] pub unsafe extern "C" fn ptah_accessibility_release(raw:*const c_void)->u64 {
    catch_unwind(AssertUnwindSafe(||{let provider=unsafe{hold(raw)}.ok()?;
        let serial=provider.shared.close();unsafe{drop(Rc::from_raw(raw.cast::<Provider>()))};Some(serial)})).ok().flatten().unwrap_or(0)
}
