// Original C3 foreground deadline scheduling. Pinned timer behavior: port-map.md.
module gpui;
excuse { INVALID_TIMER_CLOCK, TIMER_OVERFLOW, TIMER_NOT_WAITING }
struct TimerTime { ulong now, deadline; }
struct TimerAdmission { uint index; TimerTime time; }
fn void? validate_timers(App* app) @private
{
    foreach (slot : app.deferred)
    {
        if (slot.waiting != (slot.phase == DeferredPhase.WAITING)) return INVALID_EFFECT~;
        if (!slot.waiting) continue;
        if (slot.queued || slot.running || !slot.generation || !slot.state || !slot.payload || !slot.deliver || !slot.drop ||
            !slot.timer_order || slot.timer_order > app.timer_order) return INVALID_EFFECT~;
    }
}
fn ulong? timer_time(App* app) @private
{
    ulong now = app.now()!;
    if (app.timer_clock_started && now < app.timer_clock) return INVALID_TIMER_CLOCK~;
    return now;
}
fn TimerTime? timer_deadline(App* app, ulong value, bool relative) @private
{
    validate_app(app)!;
    if (app.global_mutating) return GLOBAL_BUSY~;
    validate_timers(app)!;
    if (app.timer_order == ulong::max) return GENERATION_EXHAUSTED~;
    ulong now = timer_time(app)!;
    if (relative && value > ulong::max - now) return TIMER_OVERFLOW~;
    return {now, relative ? now + value : value};
}
fn TimerAdmission? admit_timer(App* app, void* source, ulong value, bool relative) @private
{
    TimerTime time = timer_deadline(app, value, relative)!;
    uint index = deferred_room(app, source, true)!;
    return {index, time};
}
fn void cancel_waiting_timers(App* app) @private
{
    for (uint n = 0; n < LIMIT; n++)
    {
        uint first = LIMIT; ulong order = ulong::max;
        foreach (index, slot : app.deferred)
        {
            if (slot.waiting && (first == LIMIT || slot.timer_order < order)) { first = (uint)index; order = slot.timer_order; }
        }
        if (first == LIMIT) return;
        cancel_deferred(app, first);
    }
}
fn ulong sink_deadline(App* app) @private => app.window_deadline ? app.window_deadline(app) : ulong::max;
fn void? promote_sink_deadlines(App* app) @private
{
    if (sink_deadline(app) == ulong::max) return;
    ulong now = timer_time(app)!;
    app.timer_clock = now; app.timer_clock_started = true;
    app.window_promote(app, now);
}
fn void? promote_timers(App* app) @private
{
    validate_timers(app)!;
    promote_sink_deadlines(app)!;
    bool waiting = false;
    foreach (slot : app.deferred) { if (slot.waiting) waiting = true; }
    if (!waiting) return;
    ulong now = timer_time(app)!;
    uint[LIMIT] due; uint count = 0;
    foreach (index, slot : app.deferred)
    {
        if (!slot.waiting || slot.deadline_ms > now) continue;
        uint position = count;
        while (position)
        {
            DeferredSlot* previous = &app.deferred[due[position - 1]];
            if (previous.deadline_ms < slot.deadline_ms || (previous.deadline_ms == slot.deadline_ms && previous.timer_order < slot.timer_order)) break;
            due[position] = due[position - 1]; position--;
        }
        due[position] = (uint)index; count++;
    }
    if (app.pending_deferred_count > LIMIT || count > LIMIT - app.pending_deferred_count) return CAPACITY~;
    effect_room(app, count)!;
    app.timer_clock = now; app.timer_clock_started = true;
    foreach (index : due[:count])
    {
        DeferredSlot* slot = &app.deferred[index];
        slot.waiting = false; slot.queued = true; slot.phase = DeferredPhase.PENDING;
        app.pending_deferred_count++; append_effect(app, EffectKind.DEFERRED, index);
    }
}
fn uint? App.timer_wait(&self)
{
    validate_app(self)!; validate_timers(self)!;
    ulong earliest = sink_deadline(self);
    bool waiting = earliest != ulong::max;
    foreach (slot : self.deferred)
    {
        if (slot.waiting) { waiting = true; if (slot.deadline_ms < earliest) earliest = slot.deadline_ms; }
    }
    if (!waiting) return uint::max;
    ulong now = timer_time(self)!;
    self.timer_clock = now; self.timer_clock_started = true;
    if (earliest <= now) return 0;
    ulong remaining = earliest - now;
    return remaining >= uint::max ? uint::max - 1 : (uint)remaining;
}
fn uint? App.wait_ms(&self, uint external_wait = uint::max)
{
    validate_app(self)!;
    if (self.dirty || self.effect_count) return 0;
    uint timer = self.timer_wait()!;
    return timer < external_wait ? timer : external_wait;
}
fn void? reset_timer(Deferred token, ulong value, bool relative) @private
{
    DeferredSlot* slot = deferred_slot(token)!;
    if (!slot.waiting || slot.phase != DeferredPhase.WAITING) return TIMER_NOT_WAITING~;
    TimerTime time = timer_deadline(token.app, value, relative)!;
    slot.deadline_ms = time.deadline; slot.timer_order = ++token.app.timer_order;
    token.app.timer_clock = time.now; token.app.timer_clock_started = true;
}
fn void? Deferred.reschedule_at(self, ulong deadline_ms) => reset_timer(self, deadline_ms, false);
fn void? Deferred.reschedule_after(self, ulong delay_ms) => reset_timer(self, delay_ms, true);
