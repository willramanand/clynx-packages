<*
 POSIX half of stdx::thread::sync: RwLock over pthread_rwlock_t.
 Written against std's bindings; compiled only, never run on Windows.
*>
module stdx::thread::sync @feat(POSIX);
import std::os::posix, std::thread, std::thread::os, libc;

<* Opaque native storage behind RwLock. Do not touch directly. *>
struct NativeRwLock
{
	Pthread_rwlock_t rw;
}

<* @return? thread::INIT_FAILED *>
fn void? NativeRwLock.init(&self)
{
	if (posix::pthread_rwlock_init(&self.rw, null)) return thread::INIT_FAILED~;
}

fn void NativeRwLock.destroy(&self)
{
	if (Errno err = posix::pthread_rwlock_destroy(&self.rw)) abort("RwLock destroy failed (held?): %d", err);
}

// pthread_rwlock lock/unlock synchronize memory (POSIX 4.12): acquire/release barriers.
fn void NativeRwLock.lock(&self)
{
	if (Errno err = posix::pthread_rwlock_wrlock(&self.rw)) abort("RwLock write lock failed: %d", err);
}

fn bool NativeRwLock.try_lock(&self)
{
	Errno err = posix::pthread_rwlock_trywrlock(&self.rw);
	if (err == 0) return true;
	if (err == EBUSY) return false;
	abort("RwLock try write lock failed: %d", err);
}

fn void NativeRwLock.unlock(&self)
{
	if (Errno err = posix::pthread_rwlock_unlock(&self.rw)) abort("RwLock unlock failed: %d", err);
}

fn void NativeRwLock.lock_shared(&self)
{
	while (true)
	{
		Errno err = posix::pthread_rwlock_rdlock(&self.rw);
		if (err == 0) return;
		// EAGAIN: reader count limit reached; wait for some readers to leave.
		if (err != EAGAIN) abort("RwLock read lock failed: %d", err);
		thread::yield();
	}
}

fn bool NativeRwLock.try_lock_shared(&self)
{
	Errno err = posix::pthread_rwlock_tryrdlock(&self.rw);
	if (err == 0) return true;
	if (err == EBUSY || err == EAGAIN) return false;
	abort("RwLock try read lock failed: %d", err);
}

fn void NativeRwLock.unlock_shared(&self)
{
	if (Errno err = posix::pthread_rwlock_unlock(&self.rw)) abort("RwLock unlock failed: %d", err);
}
