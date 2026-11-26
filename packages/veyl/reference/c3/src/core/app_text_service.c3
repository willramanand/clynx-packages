// Private dependency boundary: the App owns a foreground text-service adapter,
// while native/text payload types stay in the text integration module.
module gpui;
alias ObserverCancelPrepare @private=fn void?(void* capture,App* app);
alias ObserverCancelNotify @private=fn void(void* capture,App* app);
alias TextServicePending @private=fn bool(void* state);
alias TextServiceError @private=fn fault(void* state);
struct AppTextService @private
{
    void* state; DropFn wake,close; TextServicePending pending; TextServiceError error;
}
