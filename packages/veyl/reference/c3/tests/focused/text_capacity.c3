import text_capacity_checks, text_system_probe_checks, window_text_probe_checks, stored_line_probe_checks, window_text_transaction_checks;
fn void main()
{
    text_capacity_checks::run();
    text_system_probe_checks::run();
    window_text_probe_checks::run();
    stored_line_probe_checks::run();
    window_text_transaction_checks::run();
}
