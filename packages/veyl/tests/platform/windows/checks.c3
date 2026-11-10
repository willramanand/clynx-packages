module backend_checks;
import backend_input_checks, text_checks, text_field_checks, native_clipboard_checks, composing_field_checks;
fn void run() { backend_input_checks::run(); text_checks::run(); text_field_checks::run(); composing_field_checks::run(); native_clipboard_checks::run(); }
