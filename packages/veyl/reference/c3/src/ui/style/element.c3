// Copied refinement semantics adapt GPUI style.rs and window.rs at
// f0d896f2c18a543335eb155f729d36b624695591, Zed Industries, Apache-2.0.
// Element adaptation preserves all non-style data and existing rich span metadata.
module ui::elements;
import ui,ui::style @public,text;
alias style=module ui::style;
fn Element apply_style_values(Element self,style::Refinement patch) @private
{
    style::Style value=patch.values;
    if (patch.fields&(1UL<<0)) { self.width_size=value.width; }
    if (patch.fields&(1UL<<1)) { self.height_size=value.height; }
    if (patch.fields&(1UL<<2)) { self.margin_edges.left=value.margin_left; }
    if (patch.fields&(1UL<<3)) { self.insets.left=value.inset_left; if (value.inset_left.present && self.placement==Placement.FLOW) self.placement=Placement.RELATIVE; }
    if (patch.fields&(1UL<<4)) { self.margin_edges.top=value.margin_top; }
    if (patch.fields&(1UL<<5)) { self.insets.top=value.inset_top; if (value.inset_top.present && self.placement==Placement.FLOW) self.placement=Placement.RELATIVE; }
    if (patch.fields&(1UL<<6)) { self.margin_edges.right=value.margin_right; }
    if (patch.fields&(1UL<<7)) { self.insets.right=value.inset_right; if (value.inset_right.present && self.placement==Placement.FLOW) self.placement=Placement.RELATIVE; }
    if (patch.fields&(1UL<<8)) { self.margin_edges.bottom=value.margin_bottom; }
    if (patch.fields&(1UL<<9)) { self.insets.bottom=value.inset_bottom; if (value.inset_bottom.present && self.placement==Placement.FLOW) self.placement=Placement.RELATIVE; }
    if (patch.fields&(1UL<<10)) { self.is_container=value.container!=style::Container.NONE; self.is_row=value.container==style::Container.ROW; self.is_grid=value.container==style::Container.GRID;self.is_block=value.container==style::Container.BLOCK;self.grid_options={.enabled=self.is_grid}; }
    if (patch.fields&(1UL<<11)) { self.reverses=value.reverse; }
    if (patch.fields&(1UL<<12)) { self.wraps=value.wrap!=style::Wrap.NONE; self.wrap_reverses=value.wrap==style::Wrap.REVERSE; }
    if (patch.fields&(1UL<<13)) { self.padding=value.padding; }
    if (patch.fields&(1UL<<14)) { self.gap=value.gap; }
    if (patch.fields&(1UL<<15)) { self.line_gap=value.line_gap; }
    if (patch.fields&(1UL<<16)) { self.grow_weight=value.grow; }
    if (patch.fields&(1UL<<17)) { self.shrink_weight=value.shrink.weight; self.has_shrink_weight=value.shrink.enabled; }
    if (patch.fields&(1UL<<18)) { self.alignment=value.align; }
    if (patch.fields&(1UL<<19)) { self.self_alignment=value.align_self.value; self.has_self_alignment=value.align_self.enabled; }
    if (patch.fields&(1UL<<20)) { self.line_alignment=value.align_content; }
    if (patch.fields&(1UL<<21)) { self.justification=value.justify; }
    if (patch.fields&(1UL<<22)) { self.placement=value.position; }
    if (patch.fields&(1UL<<23)) { self.clips=value.clip; }
    if (patch.fields&(1UL<<24)) { self.scrolls_x=value.scroll_x; }
    if (patch.fields&(1UL<<25)) { self.scrolls=value.scroll_y; }
    if (patch.fields&(1UL<<26)) { self.has_background=value.fill.kind!=style::FillKind.NONE; self.has_gradient=value.fill.kind==style::FillKind.GRADIENT; self.background=value.fill.color; self.gradient_fill=value.fill.gradient; }
    if (patch.fields&(1UL<<27)) { self.hover=value.hover.color; self.has_hover=value.hover.enabled; }
    if (patch.fields&(1UL<<28)) { self.pressed=value.pressed.color; self.has_pressed=value.pressed.enabled; }
    if (patch.fields&(1UL<<29)) { self.focus_color=value.focus.color; self.has_focus_color=value.focus.enabled; }
    if (patch.fields&(1UL<<30)) { if (!self.has_border_sides) { self.border_sides=ui::border_widths(self.border_width,self.border_width,self.border_width,self.border_width); self.has_border_sides=true; self.border_width=0; } self.border_sides.left=value.border_left; }
    if (patch.fields&(1UL<<31)) { if (!self.has_border_sides) { self.border_sides=ui::border_widths(self.border_width,self.border_width,self.border_width,self.border_width); self.has_border_sides=true; self.border_width=0; } self.border_sides.top=value.border_top; }
    if (patch.fields&(1UL<<32)) { if (!self.has_border_sides) { self.border_sides=ui::border_widths(self.border_width,self.border_width,self.border_width,self.border_width); self.has_border_sides=true; self.border_width=0; } self.border_sides.right=value.border_right; }
    if (patch.fields&(1UL<<33)) { if (!self.has_border_sides) { self.border_sides=ui::border_widths(self.border_width,self.border_width,self.border_width,self.border_width); self.has_border_sides=true; self.border_width=0; } self.border_sides.bottom=value.border_bottom; }
    if (patch.fields&(1UL<<34)) { self.border_color=value.border_color; }
    if (patch.fields&(1UL<<35)) { self.border_pattern=value.border_style; }
    if (patch.fields&(1UL<<36)) { if (!self.has_corners) { self.corner_radii=ui::uniform_corners(self.corner_radius); self.has_corners=true; self.corner_radius=0; } self.corner_radii.top_left=value.corner_top_left; }
    if (patch.fields&(1UL<<37)) { if (!self.has_corners) { self.corner_radii=ui::uniform_corners(self.corner_radius); self.has_corners=true; self.corner_radius=0; } self.corner_radii.top_right=value.corner_top_right; }
    if (patch.fields&(1UL<<38)) { if (!self.has_corners) { self.corner_radii=ui::uniform_corners(self.corner_radius); self.has_corners=true; self.corner_radius=0; } self.corner_radii.bottom_right=value.corner_bottom_right; }
    if (patch.fields&(1UL<<39)) { if (!self.has_corners) { self.corner_radii=ui::uniform_corners(self.corner_radius); self.has_corners=true; self.corner_radius=0; } self.corner_radii.bottom_left=value.corner_bottom_left; }
    if (patch.fields&(1UL<<40)) { self.foreground=value.text_color; }
    if (patch.fields&(1UL<<41)) { self.font_face=value.font; }
    if (patch.fields&(1UL<<42)) { self.font_size=value.font_size; }
    if (patch.fields&(1UL<<43)) { self.text_options.height=value.line_height; }
    if (patch.fields&(1UL<<44)) { self.text_options.tracking=value.letter_spacing; }
    if (patch.fields&(1UL<<45)) { self.wrap_text=value.text_wrap; }
    if (patch.fields&(1UL<<46)) { self.text_alignment=value.text_align; }
    if (patch.fields&(1UL<<47)) { self.overflow=value.text_overflow; }
    if (patch.fields&(1UL<<48)) { self.max_text_lines=value.line_clamp; }
    if (patch.fields&(1UL<<49)) { self.colored_text=value.color_glyphs.enabled; self.color_palette=value.color_glyphs.palette; }
    if(patch.fields&(1UL<<50))self.grid_options=value.grid_options;
    if(patch.fields&(1UL<<51))self.grid_column=value.grid_column;
    if(patch.fields&(1UL<<52))self.grid_row=value.grid_row;
    if(patch.fields&(1UL<<53))self.grid_align_items=value.grid_align_items;
    if(patch.fields&(1UL<<54))self.grid_justify_items=value.grid_justify_items;
    if(patch.fields&(1UL<<55))self.grid_align_self=value.grid_align_self;
    if(patch.fields&(1UL<<56))self.grid_justify_self=value.grid_justify_self;
    if(patch.fields&(1UL<<57)){self.paint_opacity=value.opacity;self.has_opacity=true;}
    if(patch.fields&(1UL<<58))self.mouse_cursor=value.mouse_cursor;
    if(patch.fields&(1UL<<59)){self.text_rendering_mode=value.text_rendering;self.has_text_rendering_mode=true;}
    if(patch.extended_fields&(1UL<<0))self.minimum_size.width=value.minimum_size.width;
    if(patch.extended_fields&(1UL<<1))self.minimum_size.height=value.minimum_size.height;
    if(patch.extended_fields&(1UL<<2))self.maximum_size.width=value.maximum_size.width;
    if(patch.extended_fields&(1UL<<3))self.maximum_size.height=value.maximum_size.height;
    if(patch.extended_fields&(1UL<<4))self.basis_size=value.flex_basis;
    if(patch.extended_fields&(1UL<<5)){self.preferred_aspect=value.aspect_ratio.ratio;self.has_preferred_aspect=value.aspect_ratio.enabled;}
    if(patch.extended_fields&(1UL<<6)){self.padding_lengths=value.padding_edges.edges;self.has_padding_lengths=value.padding_edges.enabled;}
    if(patch.extended_fields&(1UL<<7)){self.layout_border=value.layout_border.edges;self.uses_layout_border=value.layout_border.enabled;}
    if(patch.extended_fields&(1UL<<8))self.scrollbar_thickness=value.scrollbar_width;
    if(patch.extended_fields&(1UL<<9)){self.gap_lengths=value.gap_lengths.lengths;self.has_gap_lengths=value.gap_lengths.enabled;}
    if(patch.extended_fields&(1UL<<10))self.image_grayscale=value.image_grayscale;
    if(patch.extended_fields&(1UL<<11))self.no_display=value.display_none;
    if(patch.extended_fields&(1UL<<12))self.paint_visibility=value.visibility;
    return self;
}
fn void? validate_style_refinement(style::Refinement patch) @private
{
    if (!patch.valid_fields()) return style::INVALID_REFINEMENT~;
    style::Style value=patch.values;
    if((patch.fields&(1UL<<59)) && (uint)value.text_rendering>2)return style::INVALID_REFINEMENT~;
    if ((patch.fields&(1UL<<(uint)style::Field.CONTAINER)) && (uint)value.container>4) return style::INVALID_REFINEMENT~;
    if ((patch.fields&(1UL<<(uint)style::Field.WRAP)) && (uint)value.wrap>2) return style::INVALID_REFINEMENT~;
    if ((patch.fields&(1UL<<(uint)style::Field.FILL)) && (uint)value.fill.kind>2) return style::INVALID_REFINEMENT~;
    if ((patch.fields&(1UL<<(uint)style::Field.ALIGN_SELF)) && (uint)value.align_self.value>(uint)Align.FLEX_END) return style::INVALID_REFINEMENT~;
    if (patch.fields&(1UL<<(uint)style::Field.FONT)) (void)value.font.canonical()!;
    Element probe=box((Key)1,0).column(0,0).shaped_label(" ",16,{0,0,0,1});
    probe=apply_style_values(probe,patch);
    if (!valid_element(probe)) return style::INVALID_REFINEMENT~;
}
fn Element? Element.refine(self,style::Refinement patch)
{
    patch.validate()!;
    Element candidate=apply_style_values(self,patch);
    if (!valid_element(candidate)) return INVALID_ELEMENT~;
    if (patch.fields&(1UL<<(uint)style::Field.FONT)) candidate.font_face=candidate.font_face.canonical()!;
    return candidate;
}
fn style::Style? Element.style_values(self)
{
    if (!valid_element(self)) return INVALID_ELEMENT~;
    style::Style value;
    value.minimum_size=self.minimum_size;value.maximum_size=self.maximum_size;value.flex_basis=self.basis_size;
    value.padding_edges={self.padding_lengths,self.has_padding_lengths};value.gap_lengths={self.gap_lengths,self.has_gap_lengths};
    value.layout_border={self.layout_border,self.uses_layout_border};value.aspect_ratio={self.preferred_aspect,self.has_preferred_aspect};
    value.scrollbar_width=self.scrollbar_thickness;
    value.image_grayscale=self.image_grayscale;
    value.display_none=self.no_display;
    value.visibility=self.paint_visibility;
    value.width=self.width_size;
    value.height=self.height_size;
    value.margin_left=self.margin_edges.left;
    value.inset_left=self.insets.left;
    value.margin_top=self.margin_edges.top;
    value.inset_top=self.insets.top;
    value.margin_right=self.margin_edges.right;
    value.inset_right=self.insets.right;
    value.margin_bottom=self.margin_edges.bottom;
    value.inset_bottom=self.insets.bottom;
    value.container=self.is_grid ? style::Container.GRID : (self.is_block ? style::Container.BLOCK : (self.is_container ? (self.is_row ? style::Container.ROW : style::Container.COLUMN) : style::Container.NONE));
    value.reverse=self.reverses;
    value.wrap=self.wraps ? (self.wrap_reverses ? style::Wrap.REVERSE : style::Wrap.NORMAL) : style::Wrap.NONE;
    value.padding=self.padding;
    value.gap=self.gap;
    value.line_gap=self.line_gap;
    value.grow=self.grow_weight;
    value.shrink={self.shrink_weight,self.has_shrink_weight};
    value.align=self.alignment;
    value.align_self={self.self_alignment,self.has_self_alignment};
    value.align_content=self.line_alignment;
    value.justify=self.justification;
    value.position=self.placement;
    value.clip=self.clips;
    value.scroll_x=self.scrolls_x;
    value.scroll_y=self.scrolls;
    value.fill={self.has_background ? (self.has_gradient ? style::FillKind.GRADIENT : style::FillKind.SOLID) : style::FillKind.NONE,self.background,self.gradient_fill};
    value.hover={self.hover,self.has_hover};
    value.pressed={self.pressed,self.has_pressed};
    value.focus={self.focus_color,self.has_focus_color};
    value.border_left=self.has_border_sides ? self.border_sides.left : self.border_width;
    value.border_top=self.has_border_sides ? self.border_sides.top : self.border_width;
    value.border_right=self.has_border_sides ? self.border_sides.right : self.border_width;
    value.border_bottom=self.has_border_sides ? self.border_sides.bottom : self.border_width;
    value.border_color=self.border_color;
    value.border_style=self.border_pattern;
    value.corner_top_left=self.has_corners ? self.corner_radii.top_left : self.corner_radius;
    value.corner_top_right=self.has_corners ? self.corner_radii.top_right : self.corner_radius;
    value.corner_bottom_right=self.has_corners ? self.corner_radii.bottom_right : self.corner_radius;
    value.corner_bottom_left=self.has_corners ? self.corner_radii.bottom_left : self.corner_radius;
    value.text_color=self.foreground;
    value.font=self.font_face;
    value.font_size=self.font_size ? self.font_size : 16;
    value.line_height=self.text_options.height;
    value.letter_spacing=self.text_options.tracking;
    value.text_wrap=self.wrap_text;
    value.text_align=self.text_alignment;
    value.text_rendering=self.text_rendering_mode;
    value.text_overflow=self.overflow;
    value.line_clamp=self.max_text_lines;
    value.color_glyphs={self.colored_text,self.color_palette};
    value.grid_options=self.grid_options;value.grid_column=self.grid_column;value.grid_row=self.grid_row;
    value.grid_align_items=self.grid_align_items;value.grid_justify_items=self.grid_justify_items;
    value.grid_align_self=self.grid_align_self;value.grid_justify_self=self.grid_justify_self;
    value.opacity=self.has_opacity ? self.paint_opacity:1;
    value.mouse_cursor=self.mouse_cursor;
    value.font=value.font.canonical()!; return value;
}
