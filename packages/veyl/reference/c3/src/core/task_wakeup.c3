module gpui;
import gpui::deferred_app, gpui::deferred_values;
fn void? timer_task_wake(deferred_values::View{Waker} capture, App* app) @private
{
    (void)app; Waker waker = capture.read()!; (void)waker.wake()!;
}
fn void? task_sleep(PollToken token, ulong value, bool relative) @private
{
    TaskSlot* slot = waker_slot(token.task)!;
    if (!slot.polling || slot.poll_generation != token.generation) return STALE_POLL~;
    Deferred timer;
    if (relative) { timer = deferred_app::after{Waker}(token.task.app, value, token.task, &timer_task_wake)!; }
    else { timer = deferred_app::at{Waker}(token.task.app, value, token.task, &timer_task_wake)!; }
    slot.timer.cancel()!!; slot.timer = timer;
}
