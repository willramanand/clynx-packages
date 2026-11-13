module backend_checks;
import native_keyboard_checks;
import backend_input_checks, text_checks, text_field_checks, native_clipboard_checks, composing_field_checks, gpu;
import native_image_checks, wic_thread_checks, file_read_native_checks;
import native_font_checks, native_font_file_checks, native_font_owner_checks, native_font_metric_checks;
fn void run() { native_keyboard_checks::run(); backend_input_checks::run(); text_checks::run(); native_font_checks::run(); native_font_file_checks::run(); native_font_owner_checks::run(); native_font_metric_checks::run(); text_field_checks::run(); composing_field_checks::run(); native_clipboard_checks::run(); gpu::check_surface_color(); native_image_checks::run(); wic_thread_checks::run(); file_read_native_checks::run(); }
