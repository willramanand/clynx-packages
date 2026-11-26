// Original C3 value-based adaptation of selected GPUI Kit theme/button concepts.
// Reference: longbridge/gpui-kit 0a2a64339c1821e9914e4c19603c0e543f618f7d,
// crates/component/src/theme/mod.rs and button/button.rs. Palettes are original
// project choices; this does not reproduce the upstream theme schema or registry.
module kit::theme;
import ui, std::math;
excuse { INVALID_THEME }
struct Palette
{
    ui::Color background, hover, pressed, foreground, border;
}
struct Theme
{
    Palette neutral, primary, secondary, danger, ghost, disabled;
    ui::Color background, foreground, muted_foreground, ring;
    float radius, border_width;
    uint font_size;
}
fn Palette palette(uint background, uint hover, uint pressed, uint foreground, uint border) @private =>
    {ui::rgb(background), ui::rgb(hover), ui::rgb(pressed), ui::rgb(foreground), ui::rgb(border)};
fn Theme dark() => {
    .neutral = palette(0x293b58, 0x354b6c, 0x405a7d, 0xe9eef8, 0x536b88),
    .primary = palette(0x236f82, 0x2d8194, 0x1b596b, 0xffffff, 0x419bad),
    .secondary = palette(0x364560, 0x435572, 0x27374f, 0xe9eef8, 0x536b88),
    .danger = palette(0x9b3342, 0xb44151, 0x7d2532, 0xffffff, 0xc75b68),
    .ghost = {{}, ui::rgb(0x293b58), ui::rgb(0x364560), ui::rgb(0xe9eef8), {}},
    .disabled = palette(0x202c41, 0x202c41, 0x202c41, 0x8491a7, 0x3a4860),
    .background = ui::rgb(0x152037), .foreground = ui::rgb(0xe9eef8),
    .muted_foreground = ui::rgb(0x93a4bd), .ring = ui::rgb(0xf3ca65),
    .radius = 7, .border_width = 1, .font_size = 16
};
fn Theme light() => {
    .neutral = palette(0xffffff, 0xf0f3f7, 0xe0e7ef, 0x172b46, 0xb2bdcd),
    .primary = palette(0x17697c, 0x0d596d, 0x094557, 0xffffff, 0x17697c),
    .secondary = palette(0xe5ebf2, 0xd7e0eb, 0xc7d3e1, 0x172b46, 0xb2bdcd),
    .danger = palette(0xa62c3d, 0x922333, 0x781b29, 0xffffff, 0xa62c3d),
    .ghost = {{}, ui::rgb(0xe5ebf2), ui::rgb(0xd7e0eb), ui::rgb(0x172b46), {}},
    .disabled = palette(0xedf0f4, 0xedf0f4, 0xedf0f4, 0x818b9a, 0xd1d8e2),
    .background = ui::rgb(0xf5f7fa), .foreground = ui::rgb(0x172b46),
    .muted_foreground = ui::rgb(0x566780), .ring = ui::rgb(0x17697c),
    .radius = 7, .border_width = 1, .font_size = 16
};
fn bool valid_color(ui::Color color) @private =>
    math::is_finite(color.r) && color.r >= 0 && color.r <= 1 &&
    math::is_finite(color.g) && color.g >= 0 && color.g <= 1 &&
    math::is_finite(color.b) && color.b >= 0 && color.b <= 1 &&
    math::is_finite(color.a) && color.a >= 0 && color.a <= 1;
fn bool valid_palette(Palette value) @private =>
    valid_color(value.background) && valid_color(value.hover) && valid_color(value.pressed) &&
    valid_color(value.foreground) && valid_color(value.border);
fn void? Theme.validate(self)
{
    if (!valid_palette(self.neutral) || !valid_palette(self.primary) || !valid_palette(self.secondary) ||
        !valid_palette(self.danger) || !valid_palette(self.ghost) || !valid_palette(self.disabled) ||
        !valid_color(self.background) || !valid_color(self.foreground) || !valid_color(self.muted_foreground) || !valid_color(self.ring) ||
        !math::is_finite(self.radius) || self.radius < 0 || !math::is_finite(self.border_width) || self.border_width < 0 ||
        !self.font_size || self.font_size > 128) return INVALID_THEME~;
}
