<*
 Win32 half of stdx::thread::sync: RwLock over SRWLOCK (kernel32, no extra link).
 SRWLOCK needs no destruction and its zero value is SRWLOCK_INIT.
*>
module stdx::thread::sync @feat(WIN32);
import std::os::win32;

<* Opaque native storage behind RwLock. Do not touch directly. *>
struct NativeRwLock
{
	Win32_SRWLOCK srw;
}

fn void? NativeRwLock.init(&self) @inline
{
	win32::initializeSRWLock(&self.srw);
}

fn void NativeRwLock.destroy(&self) @inline
{
	self.srw = {};
}

// SRWLOCK acquire/release are full acquire/release barriers.
// TryAcquireSRWLock* return BOOLEAN (one byte, AL); std binds them as Win32_BOOL, so only the
// low byte is meaningful: truncate before testing or garbage upper bits read as success.
fn void NativeRwLock.lock(&self) @inline => win32::acquireSRWLockExclusive(&self.srw);
fn bool NativeRwLock.try_lock(&self) @inline => (char)win32::tryAcquireSRWLockExclusive(&self.srw) != 0;
fn void NativeRwLock.unlock(&self) @inline => win32::releaseSRWLockExclusive(&self.srw);
fn void NativeRwLock.lock_shared(&self) @inline => win32::acquireSRWLockShared(&self.srw);
fn bool NativeRwLock.try_lock_shared(&self) @inline => (char)win32::tryAcquireSRWLockShared(&self.srw) != 0;
fn void NativeRwLock.unlock_shared(&self) @inline => win32::releaseSRWLockShared(&self.srw);
