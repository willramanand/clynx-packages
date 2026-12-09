// Selected GPUI TextStyle/Styled behavior, Zed Industries, Apache-2.0.
// Source pin and bounded C3 ownership adaptations: values.c3 and README.md.
module ui::typography;
import ui,text,ui::elements @public;
fn TextRefinement TextRefinement.text_color(self,ui::Color color){self.values.color=color;self.fields|=1U<<0;return self;}
fn TextRefinement TextRefinement.font(self,text::Font font){self.values.font_face=font;self.fields|=1U<<1;return self;}
fn TextRefinement? TextRefinement.font_family(self,String family)
{ text::Font value=text::font(family)!;self.values.font_face.storage=value.storage;self.values.font_face.length=value.length;self.fields|=1U<<2;return self;}
fn TextRefinement TextRefinement.font_weight(self,uint weight){self.values.font_face.weight=weight;self.fields|=1U<<3;return self;}
fn TextRefinement TextRefinement.font_style(self,text::Slant slant){self.values.font_face.slant=slant;self.fields|=1U<<4;return self;}
fn TextRefinement TextRefinement.font_features(self,text::FontFeatures features){self.values.font_face.features=features;self.fields|=1U<<5;return self;}
fn TextRefinement TextRefinement.font_fallbacks(self,text::WeakFontFallbacks fallbacks){self.values.font_face.fallbacks=fallbacks;self.fields|=1U<<6;return self;}
fn TextRefinement TextRefinement.text_size(self,TextSize size){self.values.size=size;self.fields|=1U<<7;return self;}
fn TextRefinement TextRefinement.line_height(self,LineHeight height){self.values.line_height=height;self.fields|=1U<<8;return self;}
fn TextRefinement TextRefinement.text_bg(self,ui::Color color){self.values.paint.background=color;self.values.paint.has_background=true;self.fields|=1U<<9;return self;}
fn TextRefinement TextRefinement.clear_text_bg(self){self.values.paint.background={};self.values.paint.has_background=false;self.fields|=1U<<9;return self;}
fn TextRefinement TextRefinement.with_underline(self,text::Decoration underline){self.values.paint.underline=underline;self.fields|=1U<<10;return self;}
fn TextRefinement TextRefinement.with_strikethrough(self,text::Decoration strike){self.values.paint.strikethrough=strike;self.fields|=1U<<11;return self;}
fn TextRefinement TextRefinement.whitespace_normal(self){self.values.white_space=WhiteSpace.NORMAL;self.fields|=1U<<12;return self;}
fn TextRefinement TextRefinement.whitespace_nowrap(self){self.values.white_space=WhiteSpace.NOWRAP;self.fields|=1U<<12;return self;}
fn TextRefinement TextRefinement.text_overflow(self,text::TextOverflow overflow){self.values.overflow=overflow;self.fields|=1U<<13;return self;}
fn TextRefinement TextRefinement.text_align(self,ui::elements::TextAlign align){self.values.alignment=align;self.fields|=1U<<14;return self;}
fn TextRefinement TextRefinement.text_rendering(self,ui::GlyphTextRenderingMode mode){self.values.rendering=mode;self.fields|=1U<<17;return self;}
fn TextRefinement TextRefinement.with_line_clamp(self,LineClamp clamp){self.values.clamp=clamp;self.fields|=1U<<15;return self;}
fn TextRefinement TextRefinement.with_clip(self,bool clip){self.values.clip=clip;self.fields|=1U<<16;return self;}
fn TextRefinement TextRefinement.italic(self)=>self.font_style(text::Slant.ITALIC);
fn TextRefinement TextRefinement.not_italic(self)=>self.font_style(text::Slant.NORMAL);
fn TextRefinement TextRefinement.text_xs(self)=>self.text_size(rems(0.75f));
fn TextRefinement TextRefinement.text_sm(self)=>self.text_size(rems(0.875f));
fn TextRefinement TextRefinement.text_base(self)=>self.text_size(rems(1));
fn TextRefinement TextRefinement.text_lg(self)=>self.text_size(rems(1.125f));
fn TextRefinement TextRefinement.text_xl(self)=>self.text_size(rems(1.25f));
fn TextRefinement TextRefinement.text_2xl(self)=>self.text_size(rems(1.5f));
fn TextRefinement TextRefinement.text_3xl(self)=>self.text_size(rems(1.875f));
fn TextRefinement TextRefinement.underline(self)=>self.with_underline({.thickness=1,.enabled=true});
fn TextRefinement TextRefinement.line_through(self)=>self.with_strikethrough({.thickness=1,.enabled=true});
// Pinned helper affects underline only; strike has a separately named clear.
fn TextRefinement TextRefinement.text_decoration_none(self)=>self.with_underline({});
fn TextRefinement TextRefinement.clear_strikethrough(self)=>self.with_strikethrough({});
fn TextRefinement TextRefinement.text_decoration_color(self,ui::Color color)
{self.values.paint.underline.enabled=true;self.values.paint.underline.colored=true;self.values.paint.underline.color=color;self.fields|=1U<<10;return self;}
fn TextRefinement TextRefinement.text_decoration_solid(self)
{self.values.paint.underline.enabled=true;self.values.paint.underline.wavy=false;self.fields|=1U<<10;return self;}
fn TextRefinement TextRefinement.text_decoration_wavy(self)
{self.values.paint.underline.enabled=true;self.values.paint.underline.wavy=true;self.fields|=1U<<10;return self;}
fn TextRefinement TextRefinement.text_decoration_thickness(self,float thickness)
{self.values.paint.underline.enabled=true;self.values.paint.underline.thickness=thickness;self.fields|=1U<<10;return self;}
fn TextRefinement TextRefinement.text_decoration_0(self)=>self.text_decoration_thickness(0);
fn TextRefinement TextRefinement.text_decoration_1(self)=>self.text_decoration_thickness(1);
fn TextRefinement TextRefinement.text_decoration_2(self)=>self.text_decoration_thickness(2);
fn TextRefinement TextRefinement.text_decoration_4(self)=>self.text_decoration_thickness(4);
fn TextRefinement TextRefinement.text_decoration_8(self)=>self.text_decoration_thickness(8);
fn TextRefinement TextRefinement.text_ellipsis(self)=>self.text_overflow(text::text_overflow()!!);
fn TextRefinement TextRefinement.text_ellipsis_start(self)=>self.text_overflow(text::text_overflow(text::TruncateFrom.START)!!);
fn TextRefinement TextRefinement.text_ellipsis_middle(self)=>self.text_overflow(text::text_overflow(text::TruncateFrom.MIDDLE)!!);
fn TextRefinement TextRefinement.text_left(self)=>self.text_align(ui::elements::TextAlign.START);
fn TextRefinement TextRefinement.text_center(self)=>self.text_align(ui::elements::TextAlign.CENTER);
fn TextRefinement TextRefinement.text_right(self)=>self.text_align(ui::elements::TextAlign.END);
fn TextRefinement TextRefinement.truncate(self)=>self.with_clip(true).whitespace_nowrap().text_ellipsis();
fn TextRefinement TextRefinement.line_clamp(self,uint lines)=>self.with_line_clamp({lines,true}).with_clip(true);
fn TextRefinement TextRefinement.clear_line_clamp(self)=>self.with_line_clamp({});

fn TextRefinement TextRefinement.clear_text_overflow(self)=>self.text_overflow({});
fn TextRefinement TextRefinement.clear_font_fallbacks(self)=>self.font_fallbacks({});
