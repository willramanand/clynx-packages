// Compact borrowed Element authoring; no implicit allocation in fluent chains.
module ui::elements;
import accessibility,ui::accessibility @public;
alias a11y=module accessibility;alias sem=module ui::accessibility;
fn Element Element.semantics(self,sem::Semantics* source){self.semantic_description.source=source;return self;}
fn Element Element.role(self,a11y::Role role){self.semantic_description.role=role;self.semantic_description.overrides|=1;return self;}
fn Element Element.aria_label(self,String value){self.semantic_description.label=value;self.semantic_description.overrides|=2;return self;}
fn Element Element.accessibility_id(self,String value){self.semantic_description.author_id=value;self.semantic_description.overrides|=4;return self;}
fn Element? Element.a11y_handlers(self,sem::Handler[] handlers)
{if(handlers.len>sem::HANDLER_LIMIT)return CAPACITY~;self.semantic_description.handlers=handlers;self.semantic_description.overrides|=8;return self;}
fn Element Element.aria_active_descendant(self,bool enabled=true)
{self.semantic_description.overrides|=16;if(enabled){self.semantic_description.overrides|=32;}else{self.semantic_description.overrides &= ~32U;}return self;}
fn Element? Element.aria_builtin(self,a11y::Action action)
{if((uint)action>2)return sem::INVALID_SEMANTICS~;self.semantic_description.overrides|=1U<<(6+(uint)action);return self;}
fn Element Element.accessible_button(self,String label)=>self.role(a11y::Role.BUTTON).aria_label(label);
fn Element Element.accessible_text(self)=>self.role(a11y::Role.LABEL);
fn Element Element.accessible_editor(self,String label="")=>self.role(a11y::Role.TEXT_INPUT).aria_label(label);
