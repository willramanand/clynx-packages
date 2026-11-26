// Copied refinement semantics adapt GPUI style.rs and window.rs at
// f0d896f2c18a543335eb155f729d36b624695591, Zed Industries, Apache-2.0.
module ui::style;
fn Refinement Refinement.with_display_none(self,bool value=true) {self.values.display_none=value;self.extended_fields|=1UL<<11;return self;}
fn Refinement Refinement.with_visibility(self,el::Visibility value) {self.values.visibility=value;self.extended_fields|=1UL<<12;return self;}
import ui,ui::elements @public,text;
alias el=module ui::elements;
fn Refinement Refinement.with_width(self,el::Length value) { self.values.width=value; self.fields|=1UL<<0; return self; }
fn Refinement Refinement.with_height(self,el::Length value) { self.values.height=value; self.fields|=1UL<<1; return self; }
fn Refinement Refinement.with_margin_left(self,el::Margin value) { self.values.margin_left=value; self.fields|=1UL<<2; return self; }
fn Refinement Refinement.with_inset_left(self,el::Inset value) { self.values.inset_left=value; self.fields|=1UL<<3; return self; }
fn Refinement Refinement.with_margin_top(self,el::Margin value) { self.values.margin_top=value; self.fields|=1UL<<4; return self; }
fn Refinement Refinement.with_inset_top(self,el::Inset value) { self.values.inset_top=value; self.fields|=1UL<<5; return self; }
fn Refinement Refinement.with_margin_right(self,el::Margin value) { self.values.margin_right=value; self.fields|=1UL<<6; return self; }
fn Refinement Refinement.with_inset_right(self,el::Inset value) { self.values.inset_right=value; self.fields|=1UL<<7; return self; }
fn Refinement Refinement.with_margin_bottom(self,el::Margin value) { self.values.margin_bottom=value; self.fields|=1UL<<8; return self; }
fn Refinement Refinement.with_inset_bottom(self,el::Inset value) { self.values.inset_bottom=value; self.fields|=1UL<<9; return self; }
fn Refinement Refinement.with_container(self,Container value) { self.values.container=value; self.fields|=1UL<<10; return self; }
fn Refinement Refinement.with_reverse(self,bool value) { self.values.reverse=value; self.fields|=1UL<<11; return self; }
fn Refinement Refinement.with_wrap(self,Wrap value) { self.values.wrap=value; self.fields|=1UL<<12; return self; }
fn Refinement Refinement.with_padding(self,float value) { self.values.padding=value; self.fields|=1UL<<13; return self; }
fn Refinement Refinement.with_gap(self,float value) { self.values.gap=value; self.fields|=1UL<<14; return self; }
fn Refinement Refinement.with_line_gap(self,float value) { self.values.line_gap=value; self.fields|=1UL<<15; return self; }
fn Refinement Refinement.with_grow(self,float value) { self.values.grow=value; self.fields|=1UL<<16; return self; }
fn Refinement Refinement.with_shrink(self,Shrink value) { self.values.shrink=value; self.fields|=1UL<<17; return self; }
fn Refinement Refinement.with_align(self,el::Align value) { self.values.align=value; self.fields|=1UL<<18; return self; }
fn Refinement Refinement.with_align_self(self,SelfAlign value) { self.values.align_self=value; self.fields|=1UL<<19; return self; }
fn Refinement Refinement.with_align_content(self,el::LineAlign value) { self.values.align_content=value; self.fields|=1UL<<20; return self; }
fn Refinement Refinement.with_justify(self,el::Justify value) { self.values.justify=value; self.fields|=1UL<<21; return self; }
fn Refinement Refinement.with_position(self,el::Placement value) { self.values.position=value; self.fields|=1UL<<22; return self; }
fn Refinement Refinement.with_clip(self,bool value) { self.values.clip=value; self.fields|=1UL<<23; return self; }
fn Refinement Refinement.with_scroll_x(self,bool value) { self.values.scroll_x=value; self.fields|=1UL<<24; return self; }
fn Refinement Refinement.with_scroll_y(self,bool value) { self.values.scroll_y=value; self.fields|=1UL<<25; return self; }
fn Refinement Refinement.with_fill(self,Fill value) { self.values.fill=value; self.fields|=1UL<<26; return self; }
fn Refinement Refinement.with_hover(self,OptionalColor value) { self.values.hover=value; self.fields|=1UL<<27; return self; }
fn Refinement Refinement.with_pressed(self,OptionalColor value) { self.values.pressed=value; self.fields|=1UL<<28; return self; }
fn Refinement Refinement.with_focus(self,OptionalColor value) { self.values.focus=value; self.fields|=1UL<<29; return self; }
fn Refinement Refinement.with_border_left(self,float value) { self.values.border_left=value; self.fields|=1UL<<30; return self; }
fn Refinement Refinement.with_border_top(self,float value) { self.values.border_top=value; self.fields|=1UL<<31; return self; }
fn Refinement Refinement.with_border_right(self,float value) { self.values.border_right=value; self.fields|=1UL<<32; return self; }
fn Refinement Refinement.with_border_bottom(self,float value) { self.values.border_bottom=value; self.fields|=1UL<<33; return self; }
fn Refinement Refinement.with_border_color(self,ui::Color value) { self.values.border_color=value; self.fields|=1UL<<34; return self; }
fn Refinement Refinement.with_border_style(self,ui::BorderStyle value) { self.values.border_style=value; self.fields|=1UL<<35; return self; }
fn Refinement Refinement.with_corner_top_left(self,float value) { self.values.corner_top_left=value; self.fields|=1UL<<36; return self; }
fn Refinement Refinement.with_corner_top_right(self,float value) { self.values.corner_top_right=value; self.fields|=1UL<<37; return self; }
fn Refinement Refinement.with_corner_bottom_right(self,float value) { self.values.corner_bottom_right=value; self.fields|=1UL<<38; return self; }
fn Refinement Refinement.with_corner_bottom_left(self,float value) { self.values.corner_bottom_left=value; self.fields|=1UL<<39; return self; }
fn Refinement Refinement.with_text_color(self,ui::Color value) { self.values.text_color=value; self.fields|=1UL<<40; return self; }
fn Refinement Refinement.with_font(self,text::Font value) { self.values.font=value; self.fields|=1UL<<41; return self; }
fn Refinement Refinement.with_font_size(self,float value) { self.values.font_size=value; self.fields|=1UL<<42; return self; }
fn Refinement Refinement.with_line_height(self,float value) { self.values.line_height=value; self.fields|=1UL<<43; return self; }
fn Refinement Refinement.with_letter_spacing(self,float value) { self.values.letter_spacing=value; self.fields|=1UL<<44; return self; }
fn Refinement Refinement.with_text_wrap(self,bool value) { self.values.text_wrap=value; self.fields|=1UL<<45; return self; }
fn Refinement Refinement.with_text_align(self,el::TextAlign value) { self.values.text_align=value; self.fields|=1UL<<46; return self; }
fn Refinement Refinement.with_text_rendering(self,ui::GlyphTextRenderingMode value) {self.values.text_rendering=value;self.fields|=1UL<<59;return self;}
fn Refinement Refinement.with_text_overflow(self,text::TextOverflow value) { self.values.text_overflow=value; self.fields|=1UL<<47; return self; }
fn Refinement Refinement.with_line_clamp(self,uint value) { self.values.line_clamp=value; self.fields|=1UL<<48; return self; }
fn Refinement Refinement.with_color_glyphs(self,ColorGlyphs value) { self.values.color_glyphs=value; self.fields|=1UL<<49; return self; }
fn Refinement Refinement.size(self,el::Length width,el::Length height) => self.with_width(width).with_height(height);
fn Refinement Refinement.column(self,float padding=0,float gap=0) => self.with_container(Container.COLUMN).with_reverse(false).with_padding(padding).with_gap(gap);
fn Refinement Refinement.row(self,float padding=0,float gap=0) => self.with_container(Container.ROW).with_reverse(false).with_padding(padding).with_gap(gap);
fn Refinement Refinement.bg(self,ui::Color color) => self.with_fill({FillKind.SOLID,color,{}});
fn Refinement Refinement.gradient(self,ui::LinearGradient gradient) => self.with_fill({.kind=FillKind.GRADIENT,.gradient=gradient});
fn Refinement Refinement.clear_background(self) => self.with_fill({});
fn Refinement Refinement.margins(self,el::Margins value) => self.with_margin_left(value.left).with_margin_top(value.top).with_margin_right(value.right).with_margin_bottom(value.bottom);
fn Refinement Refinement.margin(self,el::Margin value) => self.margins({value,value,value,value});
fn Refinement Refinement.insets(self,el::Insets value) => self.with_inset_left(value.left).with_inset_top(value.top).with_inset_right(value.right).with_inset_bottom(value.bottom);
fn Refinement Refinement.borders(self,ui::BorderWidths widths,ui::Color color) => self.with_layout_border({}).with_border_left(widths.left).with_border_top(widths.top).with_border_right(widths.right).with_border_bottom(widths.bottom).with_border_color(color);
fn Refinement Refinement.border(self,float width,ui::Color color) => self.borders(ui::border_widths(width,width,width,width),color);
fn Refinement Refinement.corners(self,ui::Corners value) => self.with_corner_top_left(value.top_left).with_corner_top_right(value.top_right).with_corner_bottom_right(value.bottom_right).with_corner_bottom_left(value.bottom_left);
fn Refinement Refinement.rounded(self,float radius) => self.corners(ui::uniform_corners(radius));
fn Refinement Refinement.hover_bg(self,ui::Color color) => self.with_hover({color,true});
fn Refinement Refinement.pressed_bg(self,ui::Color color) => self.with_pressed({color,true});
fn Refinement Refinement.clear_hover(self) => self.with_hover({});
fn Refinement Refinement.clear_pressed(self) => self.with_pressed({});
fn Refinement Refinement.shrink(self,float weight) => self.with_shrink({weight,true});
fn Refinement Refinement.default_shrink(self) => self.with_shrink({});
fn Refinement Refinement.align_self(self,el::Align value) => self.with_align_self({value,true});
fn Refinement Refinement.default_align_self(self) => self.with_align_self({});
fn Refinement Refinement.scroll_x(self,bool enabled=true) => self.with_scroll_x(enabled).with_clip(enabled);
fn Refinement Refinement.scroll_y(self,bool enabled=true) => self.with_scroll_y(enabled).with_clip(enabled);
fn Refinement Refinement.color_glyphs(self,bool enabled=true,uint palette=0) => self.with_color_glyphs({enabled,enabled ? palette : 0});

// Typed layout fields occupy the extension word; never shift a low word by >=64.
fn Refinement Refinement.with_min_width(self,ui::layout::Dimension value) {self.values.minimum_size.width=value;self.extended_fields|=1UL<<0;return self;}
fn Refinement Refinement.with_min_height(self,ui::layout::Dimension value) {self.values.minimum_size.height=value;self.extended_fields|=1UL<<1;return self;}
fn Refinement Refinement.with_max_width(self,ui::layout::Dimension value) {self.values.maximum_size.width=value;self.extended_fields|=1UL<<2;return self;}
fn Refinement Refinement.with_max_height(self,ui::layout::Dimension value) {self.values.maximum_size.height=value;self.extended_fields|=1UL<<3;return self;}
fn Refinement Refinement.with_flex_basis(self,ui::layout::Dimension value) {self.values.flex_basis=value;self.extended_fields|=1UL<<4;return self;}
fn Refinement Refinement.with_aspect_ratio(self,AspectRatio value) {self.values.aspect_ratio=value;self.extended_fields|=1UL<<5;return self;}
fn Refinement Refinement.with_padding_edges(self,PaddingEdges value) {self.values.padding_edges=value;self.extended_fields|=1UL<<6;return self;}
fn Refinement Refinement.with_layout_border(self,LayoutBorder value) {self.values.layout_border=value;self.extended_fields|=1UL<<7;return self;}
fn Refinement Refinement.with_scrollbar_width(self,ui::layout::Metric value) {self.values.scrollbar_width=value;self.extended_fields|=1UL<<8;return self;}
fn Refinement Refinement.with_gap_lengths(self,GapLengths value) {self.values.gap_lengths=value;self.extended_fields|=1UL<<9;return self;}
fn Refinement Refinement.with_image_grayscale(self,bool value=true) {self.values.image_grayscale=value;self.extended_fields|=1UL<<10;return self;}
fn Refinement Refinement.layout_borders(self,ui::layout::MetricEdges widths,ui::Color color) => self.with_layout_border({widths,true}).with_border_color(color);
