//! Original same-thread stack headroom for deep layout solves (no upstream
//! counterpart; Taffy itself is unchanged).
//!
//! Taffy recurses once per tree level (about 3.3 KB per level measured in a
//! release build, 1.5H). A 1 MB Windows main-thread stack cannot hold
//! DEPTH_LIMIT levels on top of the caller's own frames, so a solve whose depth
//! does not fit the remaining stack runs on a temporary Win32 fiber sized for
//! that depth. The fiber belongs to the calling thread: measurement callbacks
//! still run on the C3 main thread, and nothing crosses a thread boundary. No
//! crate is added; the six kernel32 entry points below are the whole surface.
//! Other targets call the job directly (their stack handling is deferred with
//! the rest of non-Windows parity).

/// Conservative per-level budget (about 2.4x the measured release cost, which
/// also covers grid/block frames) plus headroom for the root call, measurement
/// callbacks and their text work.
const PER_LEVEL: usize = 8 * 1024;
const HEADROOM: usize = 512 * 1024;
/// Error code when no fiber can be created or entered (distinct from the
/// solve's own codes 1/2/4; the C3 backend reports any nonzero code as
/// BACKEND_FAILED).
pub(crate) const STACK_UNAVAILABLE: i32 = 5;

pub(crate) fn needed(depth: usize) -> usize {
    depth.saturating_mul(PER_LEVEL).saturating_add(HEADROOM)
}

/// Runs `job` directly when the current stack has room for `depth` levels,
/// otherwise on a fiber whose stack reserve is sized for it. Err(STACK_UNAVAILABLE)
/// when no fiber can be created; a panic inside `job` resumes on the caller's stack.
pub(crate) fn run<R>(depth: usize, job: impl FnOnce() -> R) -> Result<R, i32> {
    #[cfg(all(windows, target_arch = "x86_64"))]
    {
        if fiber::remaining() < needed(depth) {
            return fiber::run(needed(depth), job);
        }
    }
    #[cfg(not(all(windows, target_arch = "x86_64")))]
    let _ = depth;
    Ok(job())
}

#[cfg(all(windows, target_arch = "x86_64"))]
pub(crate) mod fiber {
    use std::ffi::c_void;
    use std::panic::{catch_unwind, resume_unwind, AssertUnwindSafe};

    type Start = unsafe extern "system" fn(*mut c_void);
    #[link(name = "kernel32")]
    extern "system" {
        fn GetCurrentThreadStackLimits(low: *mut usize, high: *mut usize);
        fn IsThreadAFiber() -> i32;
        fn ConvertThreadToFiber(parameter: *mut c_void) -> *mut c_void;
        fn ConvertFiberToThread() -> i32;
        fn CreateFiberEx(commit: usize, reserve: usize, flags: u32, start: Start, parameter: *mut c_void) -> *mut c_void;
        fn SwitchToFiber(fiber: *mut c_void);
        fn DeleteFiber(fiber: *mut c_void);
    }
    const FIBER_FLAG_FLOAT_SWITCH: u32 = 1;
    use super::STACK_UNAVAILABLE;

    #[cfg(test)]
    thread_local! {
        /// Test seam: makes the next CreateFiberEx on this thread report failure.
        pub(crate) static FAIL_CREATE: std::cell::Cell<bool> = const { std::cell::Cell::new(false) };
    }
    fn create(reserve: usize, start: Start, parameter: *mut c_void) -> *mut c_void {
        #[cfg(test)]
        if FAIL_CREATE.with(|fail| fail.replace(false)) { return std::ptr::null_mut(); }
        unsafe { CreateFiberEx(COMMIT, reserve, FIBER_FLAG_FLOAT_SWITCH, start, parameter) }
    }
    const COMMIT: usize = 64 * 1024;

    /// Bytes between the current frame and the low end of this stack's
    /// reservation (guard pages included, which HEADROOM absorbs).
    pub(crate) fn remaining() -> usize {
        let (mut low, mut high) = (0usize, 0usize);
        unsafe { GetCurrentThreadStackLimits(&mut low, &mut high) };
        let marker = 0u8;
        (std::ptr::addr_of!(marker) as usize).saturating_sub(low)
    }

    /// GetCurrentFiber is a header inline over the TEB (NT_TIB.FiberData).
    fn current() -> *mut c_void {
        let fiber: *mut c_void;
        unsafe { std::arch::asm!("mov {}, gs:[0x20]", out(reg) fiber, options(nostack, readonly, preserves_flags)) };
        fiber
    }

    struct Task<F, R> { job: Option<F>, result: Option<std::thread::Result<R>>, back: *mut c_void }

    unsafe extern "system" fn start<F: FnOnce() -> R, R>(parameter: *mut c_void) {
        let task = &mut *(parameter as *mut Task<F, R>);
        if let Some(job) = task.job.take() {
            task.result = Some(catch_unwind(AssertUnwindSafe(job)));
        }
        // A fiber start routine must never return (that would exit the thread).
        loop { SwitchToFiber(task.back); }
    }

    pub(crate) fn run<F: FnOnce() -> R, R>(reserve: usize, job: F) -> Result<R, i32> {
        unsafe {
            let converted = IsThreadAFiber() == 0;
            let back = if converted { ConvertThreadToFiber(std::ptr::null_mut()) } else { current() };
            if back.is_null() { return Err(STACK_UNAVAILABLE); }
            let mut task = Task { job: Some(job), result: None, back };
            let fiber = create(reserve, start::<F, R>, &mut task as *mut Task<F, R> as *mut c_void);
            if !fiber.is_null() {
                SwitchToFiber(fiber);
                DeleteFiber(fiber);
            }
            if converted { ConvertFiberToThread(); }
            match task.result {
                Some(Ok(value)) => Ok(value),
                Some(Err(payload)) => resume_unwind(payload),
                None => Err(STACK_UNAVAILABLE),
            }
        }
    }
}

#[cfg(all(test, windows, target_arch = "x86_64"))]
mod tests {
    use super::*;

    #[test]
    fn fiber_returns_value_and_restores_thread() {
        assert_eq!(fiber::run(1 << 20, || 42).unwrap(), 42);
        // Thread conversion is undone, so a second run converts again cleanly.
        assert_eq!(fiber::run(1 << 20, || fiber::remaining() > 512 * 1024).unwrap(), true);
    }

    #[test]
    fn nested_fiber_uses_current_fiber() {
        let value = fiber::run(1 << 20, || fiber::run(1 << 20, || 7).unwrap() + 1).unwrap();
        assert_eq!(value, 8);
    }

    #[test]
    fn panic_resumes_on_caller() {
        let caught = std::panic::catch_unwind(|| fiber::run(1 << 20, || -> u32 { panic!("deep") }));
        assert!(caught.is_err());
        assert_eq!(fiber::run(1 << 20, || 1).unwrap(), 1);
    }

    #[test]
    fn fiber_create_failure_reports_stack_unavailable() {
        fiber::FAIL_CREATE.with(|fail| fail.set(true));
        assert_eq!(fiber::run(1 << 20, || 1), Err(STACK_UNAVAILABLE));
        // The thread conversion was undone: the next fiber runs normally.
        assert_eq!(fiber::run(1 << 20, || 3).unwrap(), 3);
    }

    #[test]
    fn shallow_solve_stays_on_caller_stack() {
        let before = fiber::remaining();
        let inside = run(0, fiber::remaining).unwrap();
        assert!(inside <= before && before - inside < 64 * 1024);
    }
}
