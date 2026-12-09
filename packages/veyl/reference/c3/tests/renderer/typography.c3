module typography_check;
import text_system_checks, native_text_system_checks;
import fallback_checks, native_fallback_checks;
import text_wrap_plan_checks;
import wrapped_text_checks;
import wrapped_label_checks;
import rich_wrap_checks;
import wrapped_truncation_checks;
import native_wrap_truncate_checks;
import color_text_checks;
import native_color_checks;
import text_overflow_checks;
import native_overflow_checks;
import truncation_checks;
import native_truncation_checks;
import paragraph_checks;
import native_paragraph_checks;
import native_rich_wrap_checks;
import native_wrapped_label_checks;
import native_wrapped_text_checks;
import native_wrap_plan_checks;
import native_feature_checks, font_feature_checks, font_run_checks, native_run_checks, styled_text_checks, native_styled_checks, line_option_checks, native_line_checks, underline_checks, std::io;
fn int main()
{
    text_system_checks::values(); native_text_system_checks::run();
    fallback_checks::values(); native_fallback_checks::run();
    font_feature_checks::run(); native_feature_checks::run(); font_run_checks::run(); native_run_checks::run(); styled_text_checks::run(); native_styled_checks::run(); text_wrap_plan_checks::run(); wrapped_text_checks::run(); wrapped_label_checks::run(); rich_wrap_checks::run(); wrapped_truncation_checks::run(); native_wrap_truncate_checks::run(); color_text_checks::run(); native_color_checks::run(); text_overflow_checks::run(); native_overflow_checks::run(); truncation_checks::run(); native_truncation_checks::run(); paragraph_checks::run(); native_paragraph_checks::run(); native_rich_wrap_checks::run(); native_wrapped_label_checks::run(); native_wrapped_text_checks::run(); native_wrap_plan_checks::run(); line_option_checks::run(); native_line_checks::run(); underline_checks::run();
    io::printn("Focused actual DirectWrite typography CPU checks passed; no window, surface or GPU device requested");
    return 0;
}
