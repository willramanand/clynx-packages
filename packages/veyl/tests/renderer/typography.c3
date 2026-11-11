module typography_check;
import native_feature_checks, font_feature_checks, font_run_checks, native_run_checks, styled_text_checks, native_styled_checks, line_option_checks, native_line_checks, underline_checks, std::io;
fn int main()
{
    font_feature_checks::run(); native_feature_checks::run(); font_run_checks::run(); native_run_checks::run(); styled_text_checks::run(); native_styled_checks::run(); line_option_checks::run(); native_line_checks::run(); underline_checks::run();
    io::printn("Focused actual DirectWrite typography CPU checks passed; no window, surface or GPU device requested");
    return 0;
}
