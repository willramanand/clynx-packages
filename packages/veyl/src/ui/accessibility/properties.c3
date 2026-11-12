// Explicit caller-provided rich spec, borrowed until Element admission.
module ui::accessibility;
import accessibility,text::unicode,std::math,ui::elements;
alias a11y=module accessibility;
fn void? Semantics.text(&self,a11y::StringProperty property,String value)
{if((uint)property>19 || value.len>a11y::PROPERTY_TEXT_LIMIT || !unicode::valid_utf8(value))return INVALID_SEMANTICS~;self.strings[(uint)property]=value;self.string_mask|=1U<<(uint)property;}
fn void? Semantics.number(&self,a11y::NumberProperty property,double value)
{if((uint)property>10 || !math::is_finite(value))return INVALID_SEMANTICS~;self.numbers[(uint)property]={true,value};}
fn void? Semantics.index(&self,a11y::IndexProperty property,ulong value)
{if((uint)property>8)return INVALID_SEMANTICS~;self.indices[(uint)property]={true,value};}
fn void? Semantics.flag(&self,a11y::Flag flag,bool enabled=true)
{if((uint)flag>17)return INVALID_SEMANTICS~;if(enabled){self.flags|=1U<<(uint)flag;}else{self.flags &= ~(1U<<(uint)flag);}}
fn void? Semantics.relate(&self,a11y::RelationKind kind,ui::elements::Path target)
{if(self.relation_count==RELATION_LIMIT || (uint)kind>4 || !target.depth || target.depth>ui::elements::DEPTH)return INVALID_SEMANTICS~;self.relations[self.relation_count++]={kind,target};}
