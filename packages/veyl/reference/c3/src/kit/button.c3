// Original C3 behavioral adaptation of the pinned GPUI Kit label Button subset.
// Reference: longbridge/gpui-kit 0a2a64339c1821e9914e4c19603c0e543f618f7d,
// crates/component/src/button/button.rs. No Rust implementation text copied.
module kit;
import ui, ui::elements, kit::theme, text;
alias el = module ui::elements;
excuse { INVALID_BUTTON }
enum Size { XSMALL, SMALL, MEDIUM, LARGE }
enum ButtonVariant { DEFAULT, PRIMARY, SECONDARY, DANGER, GHOST }
struct Button
{
    el::Key key;
    String label;
    ui::Action action;
    Size size;
    ButtonVariant variant;
    bool is_disabled, is_selected;
}
// The label borrows the caller's slice until Frame.add copies the description.
// Copying a Button or Theme copies values; neither owns disposable resources.
fn Button button(el::Key key, String label, ui::Action action) =>
    {.key = key, .label = label, .action = action, .size = Size.MEDIUM};
fn Button Button.sized(self, Size size) { self.size = size; return self; }
fn Button Button.styled(self, ButtonVariant variant) { self.variant = variant; return self; }
fn Button Button.disabled(self, bool value = true) { self.is_disabled = value; return self; }
// Controlled presentation only: activation does not mutate this value.
fn Button Button.selected(self, bool value = true) { self.is_selected = value; return self; }
fn el::Element? Button.element(self, theme::Theme theme)
{
    theme.validate()!;
    if (!self.key || !self.action || !self.label.len || self.size < Size.XSMALL || self.size > Size.LARGE ||
        self.variant < ButtonVariant.DEFAULT || self.variant > ButtonVariant.GHOST) return INVALID_BUTTON~;
    text::valid(self.label, theme.font_size)!;
    theme::Palette colors = theme.neutral;
    switch (self.variant)
    {
        case ButtonVariant.PRIMARY: colors = theme.primary;
        case ButtonVariant.SECONDARY: colors = theme.secondary;
        case ButtonVariant.DANGER: colors = theme.danger;
        case ButtonVariant.GHOST: colors = theme.ghost;
        default:
    }
    float height = 36;
    float padding = 10;
    switch (self.size)
    {
        case Size.XSMALL: height = 24; padding = 4;
        case Size.SMALL: height = 28; padding = 8;
        case Size.LARGE: height = 44; padding = 12;
        default:
    }
    if (self.is_disabled) { colors = theme.disabled; }
    else if (self.is_selected) { colors.background = colors.pressed; colors.hover = colors.pressed; }
    el::Element result = el::box(self.key, height).inset(padding).rounded(theme.radius)
        .bg(colors.background).border(self.variant == ButtonVariant.GHOST ? 0 : theme.border_width, colors.border)
        .shaped_label(self.label, theme.font_size, colors.foreground).text_align(el::TextAlign.CENTER)
        .align_self(el::Align.START).on_click(self.action).focus_ring(theme.ring).enabled(!self.is_disabled).clip();
    if (!self.is_disabled && !self.is_selected) result = result.hover_bg(colors.hover).pressed_bg(colors.pressed);
    return result;
}
