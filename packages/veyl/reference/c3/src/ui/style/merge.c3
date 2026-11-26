// Copied refinement semantics adapt GPUI style.rs and window.rs at
// f0d896f2c18a543335eb155f729d36b624695591, Zed Industries, Apache-2.0.
module ui::style;
import ui,ui::elements @public,text;
alias el=module ui::elements;
fn Style overwrite(Style base,Refinement next) @private
{
    if (next.fields&(1UL<<0)) base.width=next.values.width;
    if (next.fields&(1UL<<1)) base.height=next.values.height;
    if (next.fields&(1UL<<2)) base.margin_left=next.values.margin_left;
    if (next.fields&(1UL<<3)) base.inset_left=next.values.inset_left;
    if (next.fields&(1UL<<4)) base.margin_top=next.values.margin_top;
    if (next.fields&(1UL<<5)) base.inset_top=next.values.inset_top;
    if (next.fields&(1UL<<6)) base.margin_right=next.values.margin_right;
    if (next.fields&(1UL<<7)) base.inset_right=next.values.inset_right;
    if (next.fields&(1UL<<8)) base.margin_bottom=next.values.margin_bottom;
    if (next.fields&(1UL<<9)) base.inset_bottom=next.values.inset_bottom;
    if (next.fields&(1UL<<10)) base.container=next.values.container;
    if (next.fields&(1UL<<11)) base.reverse=next.values.reverse;
    if (next.fields&(1UL<<12)) base.wrap=next.values.wrap;
    if (next.fields&(1UL<<13)) base.padding=next.values.padding;
    if (next.fields&(1UL<<14)) base.gap=next.values.gap;
    if (next.fields&(1UL<<15)) base.line_gap=next.values.line_gap;
    if (next.fields&(1UL<<16)) base.grow=next.values.grow;
    if (next.fields&(1UL<<17)) base.shrink=next.values.shrink;
    if (next.fields&(1UL<<18)) base.align=next.values.align;
    if (next.fields&(1UL<<19)) base.align_self=next.values.align_self;
    if (next.fields&(1UL<<20)) base.align_content=next.values.align_content;
    if (next.fields&(1UL<<21)) base.justify=next.values.justify;
    if (next.fields&(1UL<<22)) base.position=next.values.position;
    if (next.fields&(1UL<<23)) base.clip=next.values.clip;
    if (next.fields&(1UL<<24)) base.scroll_x=next.values.scroll_x;
    if (next.fields&(1UL<<25)) base.scroll_y=next.values.scroll_y;
    if (next.fields&(1UL<<26)) base.fill=next.values.fill;
    if (next.fields&(1UL<<27)) base.hover=next.values.hover;
    if (next.fields&(1UL<<28)) base.pressed=next.values.pressed;
    if (next.fields&(1UL<<29)) base.focus=next.values.focus;
    if (next.fields&(1UL<<30)) base.border_left=next.values.border_left;
    if (next.fields&(1UL<<31)) base.border_top=next.values.border_top;
    if (next.fields&(1UL<<32)) base.border_right=next.values.border_right;
    if (next.fields&(1UL<<33)) base.border_bottom=next.values.border_bottom;
    if (next.fields&(1UL<<34)) base.border_color=next.values.border_color;
    if (next.fields&(1UL<<35)) base.border_style=next.values.border_style;
    if (next.fields&(1UL<<36)) base.corner_top_left=next.values.corner_top_left;
    if (next.fields&(1UL<<37)) base.corner_top_right=next.values.corner_top_right;
    if (next.fields&(1UL<<38)) base.corner_bottom_right=next.values.corner_bottom_right;
    if (next.fields&(1UL<<39)) base.corner_bottom_left=next.values.corner_bottom_left;
    if (next.fields&(1UL<<40)) base.text_color=next.values.text_color;
    if (next.fields&(1UL<<41)) base.font=next.values.font;
    if (next.fields&(1UL<<42)) base.font_size=next.values.font_size;
    if (next.fields&(1UL<<43)) base.line_height=next.values.line_height;
    if (next.fields&(1UL<<44)) base.letter_spacing=next.values.letter_spacing;
    if (next.fields&(1UL<<45)) base.text_wrap=next.values.text_wrap;
    if (next.fields&(1UL<<46)) base.text_align=next.values.text_align;
    if (next.fields&(1UL<<47)) base.text_overflow=next.values.text_overflow;
    if (next.fields&(1UL<<48)) base.line_clamp=next.values.line_clamp;
    if (next.fields&(1UL<<49)) base.color_glyphs=next.values.color_glyphs;
    if(next.fields&(1UL<<50))base.grid_options=next.values.grid_options;
    if(next.fields&(1UL<<51))base.grid_column=next.values.grid_column;
    if(next.fields&(1UL<<52))base.grid_row=next.values.grid_row;
    if(next.fields&(1UL<<53))base.grid_align_items=next.values.grid_align_items;
    if(next.fields&(1UL<<54))base.grid_justify_items=next.values.grid_justify_items;
    if(next.fields&(1UL<<55))base.grid_align_self=next.values.grid_align_self;
    if(next.fields&(1UL<<56))base.grid_justify_self=next.values.grid_justify_self;
    if(next.fields&(1UL<<57))base.opacity=next.values.opacity;
    if(next.fields&(1UL<<58))base.mouse_cursor=next.values.mouse_cursor;
    if(next.fields&(1UL<<59))base.text_rendering=next.values.text_rendering;
    if(next.extended_fields&(1UL<<0))base.minimum_size.width=next.values.minimum_size.width;
    if(next.extended_fields&(1UL<<1))base.minimum_size.height=next.values.minimum_size.height;
    if(next.extended_fields&(1UL<<2))base.maximum_size.width=next.values.maximum_size.width;
    if(next.extended_fields&(1UL<<3))base.maximum_size.height=next.values.maximum_size.height;
    if(next.extended_fields&(1UL<<4))base.flex_basis=next.values.flex_basis;
    if(next.extended_fields&(1UL<<5))base.aspect_ratio=next.values.aspect_ratio;
    if(next.extended_fields&(1UL<<6))base.padding_edges=next.values.padding_edges;
    if(next.extended_fields&(1UL<<7))base.layout_border=next.values.layout_border;
    if(next.extended_fields&(1UL<<8))base.scrollbar_width=next.values.scrollbar_width;
    if(next.extended_fields&(1UL<<9))base.gap_lengths=next.values.gap_lengths;
    if(next.extended_fields&(1UL<<10))base.image_grayscale=next.values.image_grayscale;
    if(next.extended_fields&(1UL<<11))base.display_none=next.values.display_none;
    if(next.extended_fields&(1UL<<12))base.visibility=next.values.visibility;
    return base;
}
fn void? Refinement.validate(self) => el::validate_style_refinement(self);
fn Refinement? Refinement.merge(self,Refinement later)
{
    if (!self.valid_fields() || !later.valid_fields()) return INVALID_REFINEMENT~;
    Refinement result={overwrite(self.values,later),self.fields|later.fields,self.extended_fields|later.extended_fields};
    result.validate()!; return result;
}
fn Refinement? Refinement.inherit(self,Refinement parent)
{
    if (!self.valid_fields() || !parent.valid_fields()) return INVALID_REFINEMENT~;
    parent.fields&=TEXT_FIELDS; parent.extended_fields=0; return parent.merge(self);
}
fn Style? Refinement.resolve(self,Style base=style())
{ self.validate()!; Style result=overwrite(base,self); result.validate()!; return result; }
fn Style? Style.refine(self,Refinement next) => next.resolve(self);
fn Refinement Style.refinement(self) => {self,ALL_FIELDS,EXTENDED_FIELDS};
fn void? Style.validate(self) => self.refinement().validate();
