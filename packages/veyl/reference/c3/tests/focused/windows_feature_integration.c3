module windows_feature_integration;
import container_query_checks,window_frames_checks,view_cache_deferred_checks;
fn void main()
{
    container_query_checks::run();
    window_frames_checks::run();
    view_cache_deferred_checks::run();
}
