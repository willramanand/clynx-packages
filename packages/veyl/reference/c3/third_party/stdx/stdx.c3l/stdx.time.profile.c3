<*
 Scope timing: aggregate elapsed time per named scope.

 ```
 ScopeStat layout_stat = { .name = "layout" };
 profile::@zone(&layout_stat) { relayout(); };   // timed only when built with -D STDX_PROFILE
 profile::@timed(&frame_stat) { frame(); };      // always timed
 NanoDuration d = profile::@measure() { work(); };
 io::printn(layout_stat);                        // layout: 120 calls, total 3.1ms, mean ...
 ```

 `@zone` compiles to the bare body unless the `STDX_PROFILE` feature is set (`-D STDX_PROFILE`); then
 it is `@timed`. With the feature off the stat expression is type-checked (exactly `ScopeStat*`; `void*`
 and `null` are rejected) but never evaluated.

 Timing uses the monotonic `clock::now()`. Timers stop on every scope exit (normal end, `return`,
 rethrown fault) via `defer`.

 Not thread-safe: use one `ScopeStat` per thread, or record under a lock (`sync::@lock`).
*>
module stdx::time::profile;
import std::time, std::time::clock, std::io;

<* Aggregate of one scope: call count, total, fastest and slowest call. *>
struct ScopeStat (Printable)
{
	String name;
	ulong count;
	NanoDuration total, min, max;
}

<*
 Add one measurement.

 @param elapsed : "Duration of one call"
*>
fn void ScopeStat.record(&self, NanoDuration elapsed) @inline
{
	if (!self.count++ || elapsed < self.min) self.min = elapsed;
	if (elapsed > self.max) self.max = elapsed;
	self.total += elapsed;
}

<* @return "Average call duration, 0 if nothing recorded" *>
fn NanoDuration ScopeStat.mean(&self)
{
	return self.count ? (NanoDuration)((long)self.total / (long)self.count) : (NanoDuration)0;
}

<* Zero the measurements; keeps the name. *>
fn void ScopeStat.reset(&self)
{
	*self = { .name = self.name };
}

<* Prints `name: N calls, total T, mean M, min A, max B`. *>
fn sz? ScopeStat.to_format(&self, Formatter* formatter) @dynamic
{
	NanoDuration mean = self.mean();
	return formatter.printf("%s: %d calls, total %s, mean %s, min %s, max %s",
		self.name, self.count, self.total, mean, self.min, self.max)!;
}

<*
 Time the body and record it into `stat` (all builds).

 @param [&inout] stat : "Stat to record into"
*>
macro void @timed(ScopeStat* stat; @body)
{
	Clock start = clock::now();
	defer stat.record(start.to_now());
	@body();
}

<*
 `@timed` when built with `-D STDX_PROFILE`, otherwise exactly the body: the stat expression is
 type-checked but not evaluated, no clock is read.
*>
macro void @zone(#stat; @body)
{
	$assert $Typeof(#stat)::typeid == ScopeStat*::typeid : "@zone expects a ScopeStat*";
	$if $feat(STDX_PROFILE):
		@timed(#stat) { @body(); };
	$else
		@body();
	$endif
}

<* @return "How long the body took (all builds)" *>
macro NanoDuration @measure(; @body)
{
	Clock start = clock::now();
	@body();
	return start.to_now();
}
