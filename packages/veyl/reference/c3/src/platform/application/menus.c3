module platform::application;
import text::unicode, gpui::action;
fn bool MenuModel.valid(&self)
{
    if (self.count>MENU_LIMIT) return false;
    uint roots=0;
    foreach (index,node : self.nodes[:self.count])
    {
        if ((uint)node.kind>3 || (uint)node.os_action>6 || node.label_length>255 ||
            !unicode::valid_utf8((String)node.label_storage[:node.label_length]) || node.parent>index) return false;
        if (!node.parent) { if (node.kind!=MenuKind.MENU || ++roots>ROOT_MENU_LIMIT) return false; }
        else if (self.nodes[node.parent-1].kind!=MenuKind.MENU) return false;
        uint depth=1; uint parent=node.parent;
        while (parent) { if (++depth>MENU_DEPTH) return false; parent=self.nodes[parent-1].parent; }
        if (node.kind==MenuKind.ACTION) { if (!node.action) return false; }
        else if (node.action || node.os_action!=OsAction.NONE || node.checked) return false;
        if ((node.kind==MenuKind.SEPARATOR || node.kind==MenuKind.SYSTEM_SERVICES) && node.disabled) return false;
        if (node.kind==MenuKind.SEPARATOR && node.label_length) return false;
    }
    return true;
}
fn uint? add_node(MenuModel* model,MenuKind kind,String name,uint parent,gpui::action::Id action=(gpui::action::Id)0,
    OsAction os_action=OsAction.NONE,bool checked=false,bool disabled=false) @private
{
    if (!model || !model.valid() || name.len>255 || !unicode::valid_utf8(name) || (uint)kind>3 || (uint)os_action>6) return INVALID_MENU~;
    if (model.count==MENU_LIMIT) return MENU_FULL~;
    MenuModel staged=*model;
    MenuNode node={.kind=kind,.parent=parent,.action=action,.os_action=os_action,.checked=checked,.disabled=disabled,.label_length=(uint)name.len};
    foreach (i,byte : name) node.label_storage[i]=byte;
    staged.nodes[staged.count++]=node;
    if (!staged.valid()) return INVALID_MENU~;
    *model=staged; return staged.count;
}
fn uint? MenuModel.menu(&self,String name,uint parent=0,bool disabled=false) => add_node(self,MenuKind.MENU,name,parent,(gpui::action::Id)0,OsAction.NONE,false,disabled);
fn uint? MenuModel.command(&self,uint parent,String name,gpui::action::Id action,OsAction os_action=OsAction.NONE,bool checked=false,bool disabled=false)
    => add_node(self,MenuKind.ACTION,name,parent,action,os_action,checked,disabled);
fn uint? MenuModel.separator(&self,uint parent) => add_node(self,MenuKind.SEPARATOR,"",parent);
fn uint? MenuModel.system_services(&self,uint parent,String name) => add_node(self,MenuKind.SYSTEM_SERVICES,name,parent);
fn MenuNode? MenuModel.node(&self,uint index)
{ if (!self.valid() || !index || index>self.count) return INVALID_MENU~; return self.nodes[index-1]; }
fn String? MenuNode.label(&self)
{ if (self.label_length>255 || !unicode::valid_utf8((String)self.label_storage[:self.label_length])) return INVALID_MENU~; return (String)self.label_storage[:self.label_length]; }
fn CommandToken? MenuSnapshot.command(&self,uint node)
{
    if (!self.runtime || !self.revision || !self.model.valid() || !node || node>self.model.count || self.model.nodes[node-1].kind!=MenuKind.ACTION) return INVALID_MENU~;
    return {self.runtime,self.revision,node};
}
fn MenuSnapshot? Runtime.menus(&self)
{
    State* state=runtime_state(self)!; return {state.menus,self.identity,state.menu_revision};
}
fn void? Runtime.set_menus(&self,MenuModel model)
{
    State* state=runtime_state(self)!;
    if (!model.valid()) return INVALID_MENU~;
    if (state.menu_revision==ulong::max) return GENERATION_EXHAUSTED~;
    state.menus=model; state.menu_revision++;
}
fn MenuNode? command_node(Runtime* runtime,CommandToken token) @private
{
    State* state=runtime_state(runtime)!;
    if (state.phase!=Phase.RUNNING) return INVALID_PHASE~;
    if (token.runtime!=runtime.identity || token.revision!=state.menu_revision || !token.node || token.node>state.menus.count ||
        state.menus.nodes[token.node-1].kind!=MenuKind.ACTION) return STALE_COMMAND~;
    return state.menus.nodes[token.node-1];
}
fn bool command_enabled(State* state,uint index) @private
{
    while (index) { MenuNode node=state.menus.nodes[index-1]; if (node.disabled) return false; index=node.parent; }
    return true;
}
fn MenuSnapshot? Runtime.prepare_menu(&self)
{
    State* state=runtime_state(self)!;
    if (state.phase!=Phase.RUNNING) return INVALID_PHASE~;
    (void)invoke(self,{CallbackKind.WILL_OPEN_MENU,(gpui::action::Id)0})!;
    return self.menus();
}
fn bool? Runtime.validate_command(&self,CommandToken token)
{
    MenuNode node=command_node(self,token)!; State* state=self.state;
    if (!command_enabled(state,token.node) || !state.callbacks[(uint)CallbackKind.COMMAND].active) return false;
    bool allowed=state.callbacks[(uint)CallbackKind.VALIDATE_COMMAND].active ? invoke(self,{CallbackKind.VALIDATE_COMMAND,node.action})! : true;
    (void)command_node(self,token)!; return allowed;
}
fn bool? Runtime.dispatch_command(&self,CommandToken token)
{
    MenuNode node=command_node(self,token)!;
    if (!self.validate_command(token)!) return false;
    (void)command_node(self,token)!;
    if (!self.state.callbacks[(uint)CallbackKind.COMMAND].active) return false;
    (void)invoke(self,{CallbackKind.COMMAND,node.action})!; return true;
}
