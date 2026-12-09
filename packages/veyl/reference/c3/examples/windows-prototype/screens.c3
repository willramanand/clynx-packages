module waypoint;
import ui, ui::elements @public, ui::text_input, text, text::editing, text::composition, platform::services, image, input,input::context, std::io, std::math;
import ui::accessibility,accessibility;
alias el=module ui::elements;
alias edit=module text::editing;
struct Palette { ui::Color canvas,panel,raised,text,muted,accent,line,hover; float radius; String heading; }
fn Palette palette(Skin skin)
{
    if(skin==Skin.COPPER)return {ui::rgb(0x1f1815),ui::rgb(0x2b211c),ui::rgb(0x3a2a22),ui::rgb(0xf5e6d3),ui::rgb(0xbba38e),ui::rgb(0xe6a169),ui::rgb(0x604637),ui::rgb(0x59402e),5,"Georgia"};
    return {ui::rgb(0x0c1523),ui::rgb(0x132235),ui::rgb(0x1c3048),ui::rgb(0xe4f1ff),ui::rgb(0x8ca9c6),ui::rgb(0x67dac6),ui::rgb(0x2e4863),ui::rgb(0x24435b),16,"Segoe UI"};
}
fn void? label(el::Frame frame,el::Node parent,el::Key key,String value,float size,ui::Color color,float height=0)
{
    el::Element element=el::box(key,height).shaped_label(value,size,color);
    if(!height)element=element.height(el::content());
    (void)frame.add(parent,element)!;
}
fn void? button(el::Frame frame,el::Node parent,el::Key key,ui::Action action,String title,Palette p,bool active=false,float width=0,float strength=-1,bool enabled=true,bool navigation=false)
{
    if(strength<0)strength=active?1:0;
    // Accent is visual emphasis; selected belongs only to navigation controls.
    ui::accessibility::Semantics semantics;
    if(navigation)semantics.selected={true,active};
    String name=action==WINDOW_MIN?"Minimize window":action==WINDOW_MAX?(title=="Restore"?"Restore window":"Maximize window"):action==WINDOW_FULL?(title=="Exit full"?"Exit fullscreen":"Enter fullscreen"):action==WINDOW_CLOSE?"Close workspace":title;
    el::Element element=el::box(key,42).inset(12).rounded(p.radius/2).border(1,motion_color(p.line,p.accent,strength))
        .bg(motion_color(p.panel,p.raised,strength)).hover_bg(p.hover).pressed_bg(p.line).focus_ring(p.accent).on_click(action).on_action(action).enabled(enabled).shaped_label(title,14.5f,motion_color(p.text,p.accent,strength)).semantics(&semantics).accessible_button(name);
    if(width)element=element.width(el::px(width));
    (void)frame.add(parent,element)!;
}
fn void? heading(el::Frame frame,el::Node parent,Model value,Palette p)
{
    (void)frame.add(parent,el::box((el::Key)40,46).font(text::font(p.heading,600)!).shaped_label(screen_name(value.screen),32,p.text))!;
    String caption=value.screen==Screen.OVERVIEW?"A place for the things you want to make and explore.":value.screen==Screen.LIBRARY?"Browse local samples. Prepare a pack, then open its preview.":value.screen==Screen.ACTIVITY?"Your sample preparation and preview history.":"Your workspace, with an app-owned look and feel.";
    label(frame,parent,(el::Key)41,caption,14,p.muted,28)!;
}
fn void? overview(el::Frame frame,el::Node parent,Model value,Palette p,image::Owner art,bool narrow,Motion* motion,image::Owner animation,uint animation_frame)
{
    el::Element hero_style=el::box((el::Key)60,narrow?260:176).bg(p.raised).rounded(p.radius).inset(16);
    hero_style=narrow?hero_style.column(16,8):hero_style.row(16,20);
    el::Node hero=frame.add(parent,hero_style)!;
    (void)frame.add(hero,el::box((el::Key)1,narrow?76:140).width(narrow?el::percent(1):el::px(220)).picture(art,el::ImageFit.CONTAIN).clip())!;
    el::Node copy=frame.add(hero,el::box((el::Key)2,0).column(0,10).width(narrow?el::percent(1):el::px(0)).grow())!;
    String title="Built for your next session.";
    text::TextRun[2] rich={{.length=10,.font=text::font(p.heading)!, .color=p.text},
        {.length=(uint)title.len-10,.font=text::font(p.heading,700)!, .color=p.accent}};
    (void)frame.add(copy,el::box((el::Key)1,64).styled_label(title,25,rich[..]).text_wrap().line_height(31))!;
    label(frame,copy,(el::Key)2,"Original sample content. Native rendering. Your own design.",14,p.muted,36)!;
    button(frame,copy,(el::Key)3,NAV_LIBRARY,"Explore the library",p,true,190)!;
    uint ready=0;foreach(available:value.ready)if(available)ready++;
    char[96] summary;
    label(frame,parent,(el::Key)61,(String)io::bprintf(&summary,"%d samples ready  /  %d previews opened",ready,value.opened)!,18,p.accent,34)!;
    notes_field(frame,parent,value,p)!;
    el::Node selected=frame.add(parent,el::box((el::Key)62,0).height(el::content()).column(16,10).bg(p.panel).border(1,p.line).rounded(p.radius))!;
    label(frame,selected,(el::Key)1,value.preview?"NOW OPEN / SAMPLE PREVIEW":"PICK UP WHERE YOU LEFT OFF",11.5f,p.muted,20)!;
    label(frame,selected,(el::Key)2,CATALOG[value.selected].title,23,p.text,34)!;
    (void)frame.add(selected,el::box((el::Key)3,56).shaped_label(CATALOG[value.selected].description,15,p.muted).text_wrap().line_height(23))!;
    button(frame,selected,(el::Key)4,PRIMARY,value.preview?"Close sample preview":value.ready[value.selected]?"Open sample preview":"Prepare sample pack",p,true,220,-1,!value.running || value.ready[value.selected])!;
    if(value.preview)
    {
        label(frame,selected,(el::Key)5,"Embedded sample scene / local preview session",12,p.accent,24)!;
        (void)frame.add(selected,el::box((el::Key)6,16).width(el::px(64)).picture(animation,el::ImageFit.STRETCH,{1,1,1,1},animation_frame).clip())!;
    }
    if(value.running)
    {
        label(frame,parent,(el::Key)63,"A sample pack is being checked on background workers.",14,p.accent,28)!;
        (void)frame.add(parent,el::box((el::Key)64,8).width(el::percent(value.reduced_motion?1:motion.progress.value[0])).bg(value.reduced_motion?p.line:p.accent).rounded(4))!;
    }
}
fn void? search_field(el::Frame frame,el::Node parent,Model value,Palette p,ui::text_input::Controller* controller) @noinline
{
    text::composition::Preview preview;
    String query=value.search.value()!; edit::Selection selection=value.search.selection()!;
    if(controller.composition.active){preview=controller.composition.preview(&value.search)!;query=preview.value()!;selection=preview.selected;}
    el::Element field=el::box((el::Key)50,46).inset(12).bg(p.canvas).border(1,p.line).rounded(p.radius/2).focus_ring(p.accent)
        .text_field(SEARCH,query,16,selection,p.text).accessible_editor("Search sample library").accessibility_id("waypoint-search");
    field=field.a11y_handlers(value.session.semantic_edits[..])!;
    field=field.handle_input(value.session.search_input)!;
    if(controller.composition.active)field=field.marked_text(preview.marked);
    (void)frame.add(parent,field)!;
    String caption=value.session.clipboard_note.len?value.session.clipboard_note:query.len?"Search results / Ctrl+A to replace, Escape to leave":"Search samples above / Ctrl+F to focus";
    label(frame,parent,(el::Key)51,caption,12.5f,p.muted,20)!;
}
fn void? library(el::Frame frame,el::Node parent,Model value,Palette p,image::Owner art,bool narrow,ui::text_input::Controller* controller,Motion* motion)
{
    search_field(frame,parent,value,p,controller)!;
    text::composition::Preview preview;
    String query=value.search.value()!;
    if(controller.composition.active){preview=controller.composition.preview(&value.search)!;query=preview.value()!;}
    el::Node content=frame.add(parent,narrow?el::box((el::Key)70,0).height(el::content()).column(0,14):el::box((el::Key)70,0).height(el::content()).row(0,18))!;
    el::Node list=frame.add(content,el::box((el::Key)1,narrow?250:390).width(narrow?el::percent(1):el::px(0)).grow().column(0,8).scroll_y().role(accessibility::Role.LIST_BOX).aria_label("Sample library"))!;
    uint found=0;
    foreach(i,item:CATALOG)
    {
        if(!matches(item.title,query) && !matches(item.category,query))continue;
        found++;
        float strength=motion.selection.value[i];
        ui::accessibility::Semantics semantics;semantics.selected={true,value.selected==i};
        el::Node row=frame.add(list,el::box((el::Key)(100+i),value.dense?46:70).column(12,2).bg(motion_color(p.panel,p.raised,strength))
            .border(1,motion_color(p.line,p.accent,strength)).rounded(p.radius/2).hover_bg(p.hover).focus_ring(p.accent).on_click((ui::Action)(ITEM_ACTION+i)).on_action((ui::Action)(ITEM_ACTION+i)).semantics(&semantics).role(accessibility::Role.LIST_BOX_OPTION).aria_label(item.title))!;
        label(frame,row,(el::Key)1,item.title,16,p.text,value.dense?22:25)!;
        if(!value.dense)label(frame,row,(el::Key)2,value.ready[i]?"READY / sample pack verified":item.category,11.5f,value.ready[i]?p.accent:p.muted,18)!;
    }
    if(!found)label(frame,list,(el::Key)10,"No samples match. Try another search.",15,p.muted,60)!;
    el::Node detail=frame.add(content,el::box((el::Key)2,narrow?370:390).width(narrow?el::percent(1):el::px(272)).column(16,10).bg(p.raised).rounded(p.radius))!;
    (void)frame.add(detail,el::box((el::Key)1,94).picture(art).clip())!;
    label(frame,detail,(el::Key)2,CATALOG[value.selected].title,21,p.text,32)!;
    (void)frame.add(detail,el::box((el::Key)3,65).shaped_label(CATALOG[value.selected].description,14,p.muted).text_wrap().line_height(21))!;
    if(value.running && value.job_item==value.selected)
    {
        char[64] progress;label(frame,detail,(el::Key)4,(String)io::bprintf(&progress,"Verifying sample pack / %d%%",value.progress)!,13,p.accent,22)!;
        (void)frame.add(detail,el::box((el::Key)5,7).width(el::percent(value.reduced_motion?1:motion.progress.value[0])).bg(value.reduced_motion?p.line:p.accent).rounded(3))!;
        button(frame,detail,(el::Key)6,CANCEL_JOB,"Cancel preparation",p)!;
    }
    else
    {
        button(frame,detail,(el::Key)6,PRIMARY,value.ready[value.selected]?"Open sample preview":"Prepare sample pack",p,true,0,-1,!value.running || value.ready[value.selected])!;
        if(value.ready[value.selected])button(frame,detail,(el::Key)7,REMOVE_SAMPLE,"Remove sample",p)!;
    }
}
fn void? activity_screen(el::Frame frame,el::Node parent,Model value,Palette p)
{
    button(frame,parent,(el::Key)80,CLEAR_ACTIVITY,"Clear activity",p,false,160,-1,value.activity_count>0)!;
    el::Node list=frame.add(parent,el::box((el::Key)81,360).column(0,8).scroll_y())!;
    // Keep the placeholder's keyed description while excluding its layout and
    // paint whenever real history is present.
    (void)frame.add(list,el::box((el::Key)1,70).shaped_label("Nothing here yet. Prepare or open a sample from the library.",16,p.muted).display_none(value.activity_count>0))!;
    for(uint n=value.activity_count;n>0;n--)
    {
        Activity item=value.activity[n-1];
        el::Node row=frame.add(list,el::box((el::Key)(10+n),66).column(12,3).bg(p.panel).rounded(p.radius/2).border(1,p.line))!;
        label(frame,row,(el::Key)1,CATALOG[item.item].title,16,p.text,24)!;
        char[100] line;String text=item.kind==ActivityKind.READY?(String)io::bprintf(&line,"Sample pack verified / checksum %d",item.checksum)!:activity_name(item.kind);
        label(frame,row,(el::Key)2,text,12.5f,item.kind==ActivityKind.READY?p.accent:p.muted,20)!;
    }
}
fn void? settings(el::Frame frame,el::Node parent,Model value,Palette p)
{
    el::Node panel=frame.add(parent,el::box((el::Key)90,0).height(el::content()).column(20,14).bg(p.panel).rounded(p.radius).border(1,p.line))!;
    label(frame,panel,(el::Key)1,"APPEARANCE",11.5f,p.muted,22)!;
    button(frame,panel,(el::Key)2,CHANGE_SKIN,value.skin==Skin.GLACIER?"Glacier / switch to Copper":"Copper / switch to Glacier",p,true)!;
    label(frame,panel,(el::Key)3,"Two app-owned palettes and typography choices over the same engine.",14,p.muted,36)!;
    button(frame,panel,(el::Key)4,CHANGE_DENSITY,value.dense?"Library density: compact":"Library density: comfortable",p)!;
    button(frame,panel,(el::Key)5,CHANGE_MOTION,value.reduced_motion?"Reduced motion: on":"Reduced motion: off",p)!;
    button(frame,panel,(el::Key)7,CHOOSE_FOLDER,"Choose sample folder…",p)!;
    String folder=(String)value.folder_display[:value.folder_display_length];
    label(frame,panel,(el::Key)8,folder.len?(folder.len<=160?folder:"A sample folder is selected"):"No sample folder selected / session preference only",12,p.muted,32)!;
    button(frame,panel,(el::Key)9,SHOW_ABOUT,"About this sample workspace",p)!;
    button(frame,panel,(el::Key)10,CHOOSE_EXPORT,"Choose export destination…",p)!;
    String service_note=(String)value.service_note[:value.service_note_length];
    label(frame,panel,(el::Key)11,service_note.len?service_note:"Desktop dialogs report selection, cancellation and errors here.",12,p.accent,38)!;
    (void)frame.add(panel,el::box((el::Key)6,78).shaped_label("This local workbench prepares embedded sample data. No account, network download, external installation or game process is used.",14,p.muted).text_wrap().line_height(22))!;
    label(frame,parent,(el::Key)91,"KEYBOARD / Tab · Enter · Ctrl+F · Ctrl+1–4 · F6",13,p.accent,32)!;
}
// Bound fluent builder temporaries to each composition section so debug
// callbacks do not retain every sidebar and toolbar value in one stack frame.
fn el::Element workbench_root(float logical_width,float logical_height,bool narrow,Palette p)
{
    el::Element root=el::box((el::Key)1,logical_height).width(el::px(logical_width)).bg(p.canvas).on_typed_action(WorkbenchCommand);
    return narrow?root.column(0,0):root.row(0,0);
}
fn void? workbench_sidebar(el::Frame frame,el::Node base,Model value,Session* session,Palette p,bool narrow,float logical_width)
{
    el::Element nav=narrow?el::box((el::Key)2,58).width(el::percent(1)).row(10,6):el::box((el::Key)2,0).height(el::percent(1)).width(el::px(194)).column(18,10);
    el::Node sidebar=frame.add(base,nav.bg(p.panel).role(accessibility::Role.NAVIGATION).aria_label("Workspace navigation"))!;
    if(!narrow){label(frame,sidebar,(el::Key)1,"WAYPOINT",19,p.accent,48)!;label(frame,sidebar,(el::Key)2,value.skin==Skin.GLACIER?"GLACIER EDITION":"COPPER EDITION",10.5f,p.muted,30)!;}
    for(uint i=0;i<4;i++)button(frame,sidebar,(el::Key)(10+i),(ui::Action)(i+1),screen_name(bitcast(i,Screen)),p,(uint)value.screen==i,narrow?math::max(1.0f,(logical_width-50)/4):0,session.motion.navigation.value[i],true,true)!;
    if(!narrow)label(frame,sidebar,(el::Key)30,"Local samples / native C3",11,p.muted,70)!;
}
fn void? workbench_toolbar(el::Frame frame,el::Node main,Session* session,Palette p)
{
    el::Node toolbar=frame.add(main,el::box((el::Key)30,42).row(0,6).align(el::Align.CENTER).role(accessibility::Role.TOOLBAR).aria_label("Window controls"))!;
    (void)frame.add(toolbar,el::box((el::Key)1,30).width(el::px(0)).grow().shaped_label("Waypoint",14,p.muted))!;
    button(frame,toolbar,(el::Key)2,WINDOW_MIN,"Min",p,false,55)!;
    button(frame,toolbar,(el::Key)3,WINDOW_MAX,session.maximized?"Restore":"Max",p,false,session.maximized?75:55)!;
    button(frame,toolbar,(el::Key)4,WINDOW_FULL,session.fullscreen?"Exit full":"Full",p,false,session.fullscreen?75:55)!;
    button(frame,toolbar,(el::Key)5,WINDOW_CLOSE,"Close",p,false,65)!;
}
fn void? render_root(ModelContext model,el::ComposeContext context)
{
    Model value=model.read()!;Session* session=value.session;Palette p=palette(value.skin);
    ui::Rect viewport=context.frame.tree.state.nodes[0].bounds;
    float logical_width=viewport.width;
    float logical_height=viewport.height;
    bool narrow=logical_width<760;
    el::Element root=workbench_root(logical_width,logical_height,narrow,p);
    el::Frame frame=context.frame;
    el::Node base=context.add(root)!;
    input::context::KeyContext key_context=input::context::parse_context("Waypoint enabled")!;
    frame.named_context(base,&key_context)!;
        workbench_sidebar(frame,base,value,session,p,narrow,logical_width)!;
        el::Element main_style=el::box((el::Key)3,0).column(narrow?16:26,12).scroll_y();
        main_style=narrow?main_style.width(el::percent(1)).height(el::px(0)).grow():main_style.width(el::px(0)).grow().height(el::percent(1));
        el::Node main=frame.add(base,main_style)!;
        workbench_toolbar(frame,main,session,p)!;
        heading(frame,main,value,p)!;
        switch(value.screen)
        {
            case Screen.OVERVIEW:overview(frame,main,value,p,session.art,narrow,&session.motion,session.preview_art,session.preview_step.frame)!;
            case Screen.LIBRARY:library(frame,main,value,p,session.art,narrow,session.controller,&session.motion)!;
            case Screen.ACTIVITY:activity_screen(frame,main,value,p)!;
            case Screen.SETTINGS:settings(frame,main,value,p)!;
        }
}
fn void? render_inspector(ModelContext model,el::ComposeContext context)
{
    Model value=model.read()!;Palette p=palette(value.skin);
    el::Frame frame=context.frame;
    el::Node panel=context.add(el::box((el::Key)1,0).height(el::percent(1)).width(el::percent(1)).column(18,10).bg(p.canvas).on_typed_action(WorkbenchCommand))!;
    input::context::KeyContext keys=input::context::parse_context("Waypoint enabled Inspector")!;frame.named_context(panel,&keys)!;
    label(frame,panel,(el::Key)1,"WORKSPACE INSPECTOR",20,p.accent,36)!;
    label(frame,panel,(el::Key)2,screen_name(value.screen),18,p.text,28)!;
    label(frame,panel,(el::Key)3,CATALOG[value.selected].title,16,p.text,40)!;
    char[160] status;label(frame,panel,(el::Key)4,(String)io::bprintf(&status,"%d%% verified / %d previews / %d desktop requests",value.progress,value.opened,value.service_requests)!,13,p.muted,54)!;
    button(frame,panel,(el::Key)5,CHANGE_SKIN,"Switch shared appearance",p)!;
    button(frame,panel,(el::Key)6,NAV_SETTINGS,"Show workspace settings",p)!;
    label(frame,panel,(el::Key)7,"Both windows observe the same explicitly owned model.",13,p.muted,64)!;
}
