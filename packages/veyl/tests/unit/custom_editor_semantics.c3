module custom_editor_semantics_checks;
import gpui @public,gpui::entity @public,ui,ui::elements @public,ui::custom,ui::layout,ui::dynamic @public;
import ui::accessibility @public,ui::accessibility::capture,ui::text_input,text::editing @public,accessibility @public,std::io,libc;
alias el=module ui::elements;alias sem=module ui::accessibility;alias a11y=module accessibility;
alias edit=module text::editing;alias entity=module gpui::entity;alias custom=module ui::custom;alias sc=module ui::accessibility::capture;
excuse { PAINT_FAILED }
const String VALUE="A\u0301\U0001f600\nB";
struct Paint {bool fail;}
struct Unit {bool ready;}
struct Model {edit::Selection observed;uint accepted;bool stale;}
sem::Control saved;
fn void check(bool condition,String message)
{if(!condition){io::eprintfn("CUSTOM EDITOR SEMANTICS FAILED: %s",message);libc::exit(1);}}
macro bool @fault_is(#expression,fault expected){if(catch error=#expression)return error==expected;return false;}
fn a11y::ActionData selection_data(a11y::TextSelection selection)=>{.kind=a11y::DataKind.TEXT_SELECTION,.selection=selection};
fn custom::Layout{Paint,Unit,Unit}? request(Paint* value,el::CustomContext context)=>{{80,30},{true}};
fn Unit? prepaint(Paint* value,Unit* layout,el::CustomContext context)=>{layout.ready};
fn void? paint(Paint* value,Unit* layout,Unit* state,el::CustomContext context)
{context.quad({0,0,80,30},ui::rgb(0x123456))!;if(value.fail)return PAINT_FAILED~;}
fn custom::Callbacks{Paint,Unit,Unit} callbacks()=>{.request=&request,.prepaint=&prepaint,.paint=&paint};
fn void? action(sc::View{Model,uint} capture,entity::Context{Model} context,sem::Control control,sem::Event event)
{
    saved=control;Model value=context.read()!;
    String expected=value.stale ? "outdated":VALUE;
    control.validate_editor(expected)!;
    if(event.request.action==a11y::Action.SET_TEXT_SELECTION){value.observed=control.selection(expected)!;}
    else {check(@fault_is(control.selection(expected),a11y::INVALID_REQUEST),"Selection mapping rejects a value action in a valid editor scope");}
    value.accepted++;context.set(value)!;
}
fn el::Element description(sem::Semantics* properties)
=>el::box((el::Key)2,30).width(el::px(80)).semantics(properties).role(a11y::Role.MULTILINE_TEXT_INPUT).accessibility_id("custom-editor").focusable();
fn void? draw(el::Tree* tree,sem::Semantics* properties,bool fail=false,bool disabled=false,a11y::Role role=a11y::Role.MULTILINE_TEXT_INPUT)
{
    tree.@frame({0,0,100,100},el::box((el::Key)1,100).column(0,0);el::Frame frame){
        (void)custom::add{Paint,Unit,Unit}(frame,frame.root()!,description(properties).role(role).enabled(!disabled),{fail},callbacks())!;frame.finish()!;
    }!;
}
fn a11y::NodeId editor(a11y::Snapshot* snapshot)
{foreach(node:snapshot.data.nodes[:snapshot.data.count])if(node.role==a11y::Role.MULTILINE_TEXT_INPUT)return node.id;return a11y::ROOT;}
fn a11y::NodeId inspect(a11y::Snapshot* snapshot)
{
    a11y::Node field;snapshot.copy_node(editor(snapshot),&field)!!;
    a11y::Node run;snapshot.copy_node(field.selection.anchor.node,&run)!!;
    check(snapshot.valid()!! && snapshot.count()!!==3 && field.has_selection && field.selection.anchor.character==4 && field.selection.focus.character==1,"Custom leaf projects directional selection over one synthetic run after source children");
    check(run.parent==field.id && run.role==a11y::Role.TEXT_RUN && snapshot.string(run.id,a11y::StringProperty.VALUE)!!==VALUE && snapshot.string(field.id,a11y::StringProperty.VALUE)!!==VALUE,"Committed custom text appears in both parent VALUE and synthetic run");
    check(run.characters.present && run.characters.length==4,"Combining cluster, supplementary scalar, LF and final character remain four graphemes");
    char[] lengths=snapshot.character_lengths(run.id)!!;
    check(lengths[0]==3 && lengths[1]==4 && lengths[2]==1 && lengths[3]==1,"Copied grapheme lengths preserve exact combining/supplementary/LF UTF8 widths");
    return run.id;
}
fn void authoring_and_copy(gpui::App* app)
{
    sem::Semantics value;value.editor_text(VALUE,{9,3})!!;
    check(value.valid() && @fault_is(value.editor_text(VALUE,{1,3}),sem::INVALID_SEMANTICS) && value.editor_selection.anchor==9,"Invalid combining-cluster selection rejects without modifying authored metadata");
    check(@fault_is(value.text(a11y::StringProperty.VALUE,""),sem::INVALID_SEMANTICS) && value.valid(),"VALUE setter preserves prior editor metadata when replacement invalidates its selection");
    sem::Semantics missing=value;missing.string_mask &= ~(1U<<(uint)a11y::StringProperty.VALUE);missing.strings[(uint)a11y::StringProperty.VALUE]="";
    check(!missing.valid() && @fault_is(sem::copy_description({.source=&missing},app),sem::INVALID_SEMANTICS),"Direct VALUE removal cannot leave admissible editor selection metadata");
    sem::Owned* a=sem::copy_description({.source=&value},app)!!;defer sem::drop_description(a);
    sem::Owned* b=sem::copy_description({.source=&value},app)!!;defer sem::drop_description(b);
    check(sem::same_cache_semantics(a,b)!!,"Independent copied editor descriptions compare by authored values");
    b.value.editor_selection={3,9};check(!sem::same_cache_semantics(a,b)!!,"Reverse selection alone invalidates authored cache identity");
    b.value.editor_selection={9,3};b.value.has_editor_text=false;check(!sem::same_cache_semantics(a,b)!!,"Editor metadata opt-in participates in exact authored cache identity");
    value.editor_text("",{0,0})!!;check(value.valid(),"Explicit editor_text replacement updates text and selection together even when old offsets no longer fit");
}
fn void copy_fixture_snapshot(a11y::Snapshot* snapshot)
{
    gpui::App* app=mem::new(gpui::App);app.init()!!;el::Tree tree;tree.init(app)!!;
    tree.enable_accessibility("Custom editor")!!;(void)tree.request_accessibility(true)!!;
    sem::Semantics properties;properties.editor_text(VALUE,{9,3})!!;draw(&tree,&properties)!!;tree.copy_accessibility_snapshot(snapshot)!!;
    tree.close()!!;app.close()!!;mem::free(app);
}
// Native bridge rule B: an empty TextRun may only be the last run of every
// text-root ancestor. Projection omits a non-trailing empty editor run.
enum EditorShape {SIBLINGS,NESTED,TRAILING}
fn el::Element editor_box(el::Key key,sem::Semantics* properties)
=>el::box(key,20).width(el::px(80)).column(0,0).semantics(properties).role(a11y::Role.TEXT_INPUT).focusable();
fn void? draw_editors(el::Tree* tree,EditorShape shape,sem::Handler* handler=null)
{
    sem::Semantics empty;empty.editor_text("",{0,0})!;if(handler){empty.handlers[0]=*handler;empty.handler_count=1;}sem::Semantics full;full.editor_text("cd",{2,0})!;
    tree.@frame({0,0,100,100},el::box((el::Key)1,100).column(0,0);el::Frame frame){
        switch(shape)
        {
            case SIBLINGS:
                el::Node document=frame.add(frame.root()!,el::box((el::Key)5,60).column(0,0).role(a11y::Role.DOCUMENT))!;
                (void)frame.add(document,editor_box((el::Key)6,&empty))!;(void)frame.add(document,editor_box((el::Key)7,&full))!;
            case NESTED:
                el::Node outer=frame.add(frame.root()!,editor_box((el::Key)6,&full))!;(void)frame.add(outer,editor_box((el::Key)7,&empty))!;
            case TRAILING:
                el::Node trailing=frame.add(frame.root()!,el::box((el::Key)5,60).column(0,0).role(a11y::Role.DOCUMENT))!;
                (void)frame.add(trailing,editor_box((el::Key)6,&full))!;(void)frame.add(trailing,editor_box((el::Key)7,&empty))!;
        }
        frame.finish()!;
    }!;
}
fn void copy_editor_shape(EditorShape shape,a11y::Snapshot* snapshot)
{
    gpui::App* app=mem::new(gpui::App);app.init()!!;el::Tree tree;tree.init(app)!!;
    tree.enable_accessibility("Editor shapes")!!;(void)tree.request_accessibility(true)!!;
    draw_editors(&tree,shape)!!;tree.copy_accessibility_snapshot(snapshot)!!;
    tree.close()!!;app.close()!!;mem::free(app);
}
// Editors in preorder, with each one's own TextRun (ROOT if none).
fn uint editor_runs(a11y::Snapshot* snapshot,a11y::Node[2]* editors,a11y::NodeId[2]* runs)
{
    uint count;
    foreach(node:snapshot.data.nodes[:snapshot.data.count])if(node.role==a11y::Role.TEXT_INPUT && count<2)(*editors)[count++]=node;
    for(uint i=0;i<count;i++){(*runs)[i]=a11y::ROOT;foreach(node:snapshot.data.nodes[:snapshot.data.count])if(node.role==a11y::Role.TEXT_RUN && node.parent==(*editors)[i].id)(*runs)[i]=node.id;}
    return count;
}
fn void empty_editor_runs()
{
    a11y::Snapshot* snapshot=mem::new(a11y::Snapshot);defer mem::free(snapshot);a11y::Node[2] editors;a11y::NodeId[2] runs;
    // (a) first of two editors in one Document is empty; (c) its selection pointed into that run.
    copy_editor_shape(EditorShape.SIBLINGS,snapshot);
    check(snapshot.valid()!! && editor_runs(snapshot,&editors,&runs)==2,"Document with two editors publishes both editors");
    check(runs[0]==a11y::ROOT && !editors[0].has_selection && snapshot.string(editors[0].id,a11y::StringProperty.VALUE)!!=="","Empty editor before another run keeps its node and VALUE, loses run and the selection into it");
    check(runs[1]!=a11y::ROOT && editors[1].has_selection && editors[1].selection.anchor.node==runs[1] && editors[1].selection.anchor.character==2,"Following editor keeps its run and selection");
    // (b) nested editors, inner one empty: the outer run follows inside the outer root.
    copy_editor_shape(EditorShape.NESTED,snapshot);
    check(snapshot.valid()!! && editor_runs(snapshot,&editors,&runs)==2 && editors[1].parent==editors[0].id,"Nested editors publish both editors");
    check(runs[0]!=a11y::ROOT && editors[0].has_selection && runs[1]==a11y::ROOT && !editors[1].has_selection,"Empty inner editor run is omitted; outer run and selection stay");
    // A trailing empty run is still navigable and stays.
    copy_editor_shape(EditorShape.TRAILING,snapshot);
    check(snapshot.valid()!! && editor_runs(snapshot,&editors,&runs)==2 && runs[0]!=a11y::ROOT && runs[1]!=a11y::ROOT && editors[1].has_selection,"Trailing empty editor run and its selection are kept");
}
fn void? empty_action(sc::View{Model,uint} capture,entity::Context{Model} context,sem::Control control,sem::Event event)
{control.validate_editor("")!;Model value=context.read()!;value.accepted++;context.set(value)!;}
// Editor actions compare against empty published text when the run is omitted.
fn void empty_editor_action(gpui::App* app)
{
    entity::Store{Model} models;models.init(app)!!;entity::Entity{Model} model=models.new({})!!;
    sem::Registry registry;registry.init(app)!!;
    sem::Handler handler=sc::bind{Model,uint}(&registry,a11y::Action.SET_VALUE,model.downgrade()!!,0,&empty_action)!!;
    el::Tree tree;tree.init(app)!!;tree.enable_accessibility("Editor shapes")!!;(void)tree.request_accessibility(true)!!;
    draw_editors(&tree,EditorShape.SIBLINGS,&handler)!!;
    a11y::Snapshot* snapshot=mem::new(a11y::Snapshot);defer mem::free(snapshot);tree.copy_accessibility_snapshot(snapshot)!!;
    a11y::Node[2] editors;a11y::NodeId[2] runs;(void)editor_runs(snapshot,&editors,&runs);
    a11y::ActionRequest request={snapshot.stamp(editors[0].id)!!,a11y::Action.SET_VALUE,a11y::value_data("x")!!};
    check(runs[0]==a11y::ROOT && tree.dispatch_accessibility(request)!!.delivered && model.read(app)!!.accepted==1,"Value action on an editor without its omitted empty run validates against empty text");
    tree.close()!!;handler.dispose();registry.close()!!;model.release()!!;models.close()!!;
}
fn void run() @noinline{
    empty_editor_runs();
    gpui::App* app=mem::new(gpui::App);app.init()!!;authoring_and_copy(app);empty_editor_action(app);
    entity::Store{Model} models;models.init(app)!!;entity::Entity{Model} model=models.new({})!!;
    sem::Registry registry;registry.init(app)!!;sem::Handler[3] handlers;
    a11y::Action[3] actions={a11y::Action.SET_TEXT_SELECTION,a11y::Action.SET_VALUE,a11y::Action.REPLACE_SELECTED_TEXT};
    foreach(i,kind:actions)handlers[i]=sc::bind{Model,uint}(&registry,kind,model.downgrade()!!,0,&action)!!;
    sem::Semantics properties;properties.editor_text(VALUE,{9,3})!!;properties.handler_count=3;properties.handlers[0]=handlers[0];properties.handlers[1]=handlers[1];properties.handlers[2]=handlers[2];
    el::Tree tree;tree.init(app)!!;tree.enable_accessibility("Custom editor")!!;(void)tree.request_accessibility(true)!!;
    draw(&tree,&properties)!!;a11y::Snapshot* snapshot=mem::new(a11y::Snapshot);tree.copy_accessibility_snapshot(snapshot)!!;a11y::NodeId run=inspect(snapshot);
    a11y::ActionRequest select={snapshot.stamp(editor(snapshot))!!,a11y::Action.SET_TEXT_SELECTION,selection_data({{run,4},{run,1}})};
    check(tree.dispatch_accessibility(select)!!.delivered && model.read(app)!!.observed.anchor==9 && model.read(app)!!.observed.caret==3,"Current scoped selection maps reversed grapheme positions to exact UTF8 byte offsets");
    check(@fault_is(saved.selection(VALUE),sem::STALE_SEMANTIC_SCOPE) && @fault_is(saved.validate_editor(VALUE),sem::STALE_SEMANTIC_SCOPE),"Copied editor control expires after callback in all checked APIs");
    a11y::ActionRequest bad=select;bad.data=selection_data({{run,5},{run,0}});
    check(@fault_is(tree.dispatch_accessibility(bad),a11y::INVALID_REQUEST) && model.read(app)!!.accepted==1,"Out-of-range character position rejects before caller mutation");
    bad.data=selection_data({{editor(snapshot),1},{run,0}});
    check(@fault_is(tree.dispatch_accessibility(bad),a11y::INVALID_REQUEST),"Selection position must name this editor's synthetic text run");
    model.@update(app;entity::Context{Model} context){Model current=context.read()!!;current.stale=true;context.set(current)!!;}!!;
    check(@fault_is(tree.dispatch_accessibility(select),ui::text_input::STALE_TEXT),"Current stamp with stale expected committed text rejects");
    model.@update(app;entity::Context{Model} context){Model current=context.read()!!;current.stale=false;context.set(current)!!;}!!;
    bad=select;bad.action=a11y::Action.SET_VALUE;bad.data={.kind=a11y::DataKind.NUMERIC_VALUE,.number=2};
    check(@fault_is(tree.dispatch_accessibility(bad),a11y::INVALID_REQUEST),"Editor mutation admission rejects generic numeric SET_VALUE data");
    bad.data=a11y::value_data("replacement")!!;check(tree.dispatch_accessibility(bad)!!.delivered,"Current scoped text-value action admits caller staging");
    ulong revision=snapshot.revision;ulong epoch=tree.state.committed_epoch;sz quads=tree.quads()!!.len;
    check(@fault_is(draw(&tree,&properties,true),PAINT_FAILED),"Custom paint fault aborts candidate editor semantics");
    tree.copy_accessibility_snapshot(snapshot)!!;check(snapshot.revision==revision && tree.state.committed_epoch==epoch && tree.quads()!!.len==quads && inspect(snapshot)==run,"Custom frame abort preserves committed selection/run identity and visual output");
    check(@fault_is(draw(&tree,&properties,false,false,a11y::Role.BUTTON),sem::INVALID_SEMANTICS),"Custom editor metadata requires an explicit supported editor role");
    char[257] cluster;cluster[0]='a';for(uint i=1;i<257;i+=2){cluster[i]=0xcc;cluster[i+1]=0x81;}
    sem::Semantics too_wide;too_wide.editor_text((String)cluster[..],{257,0})!!;
    check(@fault_is(draw(&tree,&too_wide),a11y::CAPACITY),"Unrepresentable native character byte length aborts late projection");
    tree.copy_accessibility_snapshot(snapshot)!!;check(snapshot.revision==revision && tree.state.committed_epoch==epoch && inspect(snapshot)==run,"Invalid role and text-run capacity preserve the prior complete publication");
    foreach(a11y::Flag flag:{a11y::Flag.READ_ONLY,a11y::Flag.DISABLED})
    {
        properties.flag(flag)!!;draw(&tree,&properties)!!;tree.copy_accessibility_snapshot(snapshot)!!;select.target=snapshot.stamp(editor(snapshot))!!;
        check(@fault_is(tree.dispatch_accessibility(select),a11y::INVALID_REQUEST),"Read-only and disabled custom semantic editors reject mutations before caller changes");properties.flag(flag,false)!!;
    }
    draw(&tree,&properties,false,true)!!;tree.copy_accessibility_snapshot(snapshot)!!;select.target=snapshot.stamp(editor(snapshot))!!;
    check(@fault_is(tree.dispatch_accessibility(select),a11y::INVALID_REQUEST),"Visually disabled custom editor rejects mutation independently of authored semantic flags");
    // Dynamic admission copies borrowed editor text and selection before later
    // custom attachment. Mutating authoring storage cannot affect that copy.
    ui::dynamic::Registry dynamic;dynamic.init(app)!!;char[9] bytes;foreach(i,byte:VALUE)bytes[i]=byte;
    properties.editor_text((String)bytes[..],{9,3})!!;Paint value;
    ui::dynamic::AnyElement prepared=custom::prepare{Paint,Unit,Unit}(&dynamic,description(&properties),&value,callbacks())!!;
    bytes[0]='Z';properties.editor_selection={0,0};
    tree.@frame({0,0,100,100},el::box((el::Key)1,100).column(0,0);el::Frame frame){(void)prepared.attach(frame,frame.root()!!)!!;frame.finish()!!;}!!;
    dynamic.close()!!;tree.copy_accessibility_snapshot(snapshot)!!;inspect(snapshot);
    a11y::ActionRequest stale=select;stale.target.revision=revision;
    check(@fault_is(tree.dispatch_accessibility(stale),a11y::STALE_NODE),"Old request revision cannot map into freshly published custom text metadata");
    tree.close()!!;foreach(&handler:handlers)handler.dispose();registry.close()!!;model.release()!!;models.close()!!;app.close()!!;mem::free(snapshot);mem::free(app);
    io::printn("Custom editor copied semantics/scoped grapheme selection checks passed; no OS accessibility client");
}
