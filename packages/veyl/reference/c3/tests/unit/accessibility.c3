module accessibility_checks;
import accessibility @public, accessibility_source_facts, gpui @public, ownership, input, std::io, libc;
alias ax=module accessibility;
const ax::NodeId CONTAINER=(ax::NodeId)10;
const ax::NodeId ITEM=(ax::NodeId)11;
const ax::NodeId EDITOR=(ax::NodeId)20;
const ax::NodeId RUN=(ax::NodeId)21;
const ax::NodeId BUTTON=(ax::NodeId)30;
const ax::NodeId LABEL=(ax::NodeId)40;
excuse { BODY_FAILURE }
fn void check(bool value,String message) { if (!value) { io::eprintfn("ACCESSIBILITY CHECK FAILED: %s",message); libc::exit(1); } }
macro bool @fault_is(#expression,fault expected) { if (catch error=#expression) return error==expected; return false; }
fn void? build(ax::Frame frame,bool reordered=false)
{
    if (reordered) { (void)frame.leaf(LABEL,ax::Role.LABEL)!; frame.text(LABEL,ax::StringProperty.VALUE,"Editor name")!; }
    (void)frame.push(CONTAINER,ax::Role.LIST_BOX)!;
    frame.support(CONTAINER,ax::Action.FOCUS)!; frame.focus(CONTAINER)!;
    frame.expanded(CONTAINER,false)!; frame.orientation(CONTAINER,ax::Orientation.VERTICAL)!;
    (void)frame.leaf(ITEM,ax::Role.LIST_BOX_OPTION)!;
    frame.selected(ITEM,false)!; frame.toggled(ITEM,ax::Toggled.MIXED)!;
    check(frame.active_descendant(ITEM)!,"Focused ancestor permits semantic active descendant");
    frame.pop()!;
    (void)frame.push(EDITOR,ax::Role.TEXT_INPUT)!;
    frame.text(EDITOR,ax::StringProperty.VALUE,"é😀\r\n")!;
    frame.text(EDITOR,ax::StringProperty.DESCRIPTION,"Line1\nLine2\0End")!;
    frame.text(EDITOR,ax::StringProperty.PLACEHOLDER,"")!;
    frame.support(EDITOR,ax::Action.SET_VALUE)!; frame.support(EDITOR,ax::Action.SET_TEXT_SELECTION)!;
    frame.number(EDITOR,ax::NumberProperty.VALUE,0)!; frame.number(EDITOR,ax::NumberProperty.MIN,5)!;
    frame.number(EDITOR,ax::NumberProperty.MAX,-2)!; frame.number(EDITOR,ax::NumberProperty.STEP,-0.5)!;
    frame.index(EDITOR,ax::IndexProperty.ROW_INDEX,0)!; frame.index(EDITOR,ax::IndexProperty.ROW_COUNT,ulong::max)!;
    frame.live(EDITOR,ax::Live.POLITE)!;
    (void)frame.leaf(RUN,ax::Role.TEXT_RUN,true)!;
    frame.text(RUN,ax::StringProperty.VALUE,"é😀\r\n")!; frame.direction(RUN,ax::TextDirection.RIGHT_TO_LEFT)!;
    char[3] lengths={3,4,2}; frame.character_lengths(RUN,lengths[..])!;
    frame.selection(EDITOR,{{RUN,0},{RUN,2}})!;
    frame.pop()!;
    check(!frame.active_descendant(EDITOR)!,"Unrelated subtree cannot claim active-descendant focus");
    check(!frame.push((ax::NodeId)99,ax::Role.GENERIC_CONTAINER)!,"GenericContainer is omitted from public semantic nodes");
    (void)frame.leaf(BUTTON,ax::Role.BUTTON)!; frame.text(BUTTON,ax::StringProperty.LABEL,"Execute ⌘")!;
    frame.bounds(BUTTON,{10.5,20.25,40,18},1.5)!; frame.support(BUTTON,ax::Action.CLICK)!; frame.support(BUTTON,ax::Action.FOCUS)!;
    frame.flag(BUTTON,ax::Flag.REQUIRED)!;
    frame.pop()!;
    frame.relate(EDITOR,ax::RelationKind.LABELLED_BY,LABEL)!;
    if (!reordered) { (void)frame.leaf(LABEL,ax::Role.LABEL)!; frame.text(LABEL,ax::StringProperty.VALUE,"Editor name")!; }
    frame.support(ax::ROOT,ax::Action.BLUR)!;
}
fn void snapshots_and_identity() @noinline
{
    gpui::App app; app.init()!!; ax::Store store; store.init(&app)!!;
    ax::Snapshot* first=mem::new(ax::Snapshot); defer mem::free(first);
    ax::Snapshot* second=mem::new(ax::Snapshot); defer mem::free(second);
    check(@fault_is(store.copy_snapshot(first),ax::NO_SNAPSHOT),"No placeholder snapshot is published before a complete active frame");
    app.dirty=false; (void)store.request_active(true)!!;
    check(app.dirty && store.status()!!.needs_initial,"Activation requests a fresh frame even when the application was idle");
    app.dirty=false; (void)store.request_active(true)!!;
    check(app.dirty,"Consecutive activation requests still demand a full fresh frame");
    ax::Frame frame=store.begin_frame("Workbench ✓")!!; ax::Frame expired=frame;
    build(frame)!!; check(frame.commit()!!,"First active complete frame publishes"); store.copy_snapshot(first)!!;
    check(first.valid()!! && first.count()!!==7 && first.focus()!!==ITEM && first.real_focus()!!==CONTAINER,"Root/flattened topology and reported-vs-real focus match source semantics");
    check(first.string(ax::ROOT,ax::StringProperty.LABEL)!!=="Workbench ✓" && first.string(EDITOR,ax::StringProperty.DESCRIPTION)!!=="Line1\nLine2\0End" &&
        first.has_string(EDITOR,ax::StringProperty.PLACEHOLDER)!! && first.string(EDITOR,ax::StringProperty.PLACEHOLDER)!!=="" &&
        !first.has_string(EDITOR,ax::StringProperty.KEYBOARD_SHORTCUT)!!,"Counted UTF8 copies preserve line breaks/NUL/empty-vs-absent properties");
    ax::Node node; first.copy_node(ITEM,&node)!!;
    check(node.selected.present && !node.selected.value && !node.expanded.present && node.toggled.present && node.toggled.value==ax::Toggled.MIXED,"False/absent and mixed toggle states remain distinct");
    first.copy_node(EDITOR,&node)!!;
    check(node.numbers[(uint)ax::NumberProperty.VALUE].present && node.numbers[(uint)ax::NumberProperty.VALUE].value==0 &&
        node.numbers[(uint)ax::NumberProperty.MIN].value==5 && node.numbers[(uint)ax::NumberProperty.MAX].value==-2 && node.numbers[(uint)ax::NumberProperty.STEP].value==-0.5 &&
        node.indices[(uint)ax::IndexProperty.ROW_INDEX].present && !node.indices[(uint)ax::IndexProperty.ROW_INDEX].value && node.indices[(uint)ax::IndexProperty.ROW_COUNT].value==ulong::max,
        "Source property numbers/indices preserve zero, negative and authored values without silent clamping");
    first.copy_node(BUTTON,&node)!!;
    check(node.parent==ax::ROOT && node.geometry.device.x==15.75 && node.geometry.device.y==30.375 && node.geometry.device.width==60 && node.geometry.device.height==27,
        "Logical bounds and unsnapped derived device bounds are explicit");
    char[] units=first.character_lengths(RUN)!!;
    check(units.len==3 && units[0]==3 && units[1]==4 && units[2]==2 && first.string(RUN,ax::StringProperty.VALUE)!!.len==9,
        "Authored selectable character units count UTF8 bytes, including combined accents, emoji and one CRLF unit");
    ax::NodeId[4] children; children[0]=(ax::NodeId)999;
    check(@fault_is(first.children(ax::ROOT,children[:3]),ax::CAPACITY) && children[0]==(ax::NodeId)999,"Reader output capacity is checked before copying any child");
    check(first.children(ax::ROOT,children[..])!!==4 && children[0]==CONTAINER && children[1]==EDITOR && children[2]==BUTTON && children[3]==LABEL,
        "Published children retain semantic insertion order and skip transparent groups");
    check(first.relations(EDITOR,ax::RelationKind.LABELLED_BY,children[..])!!==1 && children[0]==LABEL,"Forward semantic references resolve on complete publication");
    check(@fault_is(expired.active(),ax::STALE_FRAME),"Committed frame aliases cannot address retired staging");
    ax::NodeStamp original=first.stamp(BUTTON)!!;
    frame=store.begin_frame("Reordered")!!; build(frame,true)!!; check(frame.commit()!!,"Reordered publication succeeds"); store.copy_snapshot(second)!!;
    check(original.same_node(second.stamp(BUTTON)!!) && original.revision!=second.revision && first.string(ax::ROOT,ax::StringProperty.LABEL)!!=="Workbench ✓",
        "Stable identity survives order/property changes while prior copied readers remain independent");
    check(@fault_is(store.dispatch({original,ax::Action.CLICK,{}}),ax::STALE_NODE),"Old revision requests reject even when logical node identity survives");
    frame=store.begin_frame("Removed")!!; check(frame.commit()!!,"Root-only publication removes prior nodes");
    frame=store.begin_frame("Reintroduced")!!; (void)frame.leaf(BUTTON,ax::Role.BUTTON)!!; frame.bounds(BUTTON,{1,2,30,40})!!; frame.support(BUTTON,ax::Action.CLICK)!!; frame.support(BUTTON,ax::Action.FOCUS)!!;
    check(frame.commit()!!,"Same stable ID can be reintroduced as a new incarnation"); store.copy_snapshot(second)!!;
    ax::NodeStamp current=second.stamp(BUTTON)!!;
    check(current.id==original.id && !current.same_node(original),"Omission/reintroduction cannot resurrect a stale node incarnation");
    original.revision=current.revision;
    check(@fault_is(store.dispatch({original,ax::Action.CLICK,{}}),ax::STALE_NODE),"Forged fresh revision cannot revive removed incarnation");
    ax::Dispatch click=store.dispatch({current,ax::Action.CLICK,{}})!!; input::Event[2] events;
    check(!click.delivered && click.fallback==ax::Builtin.CLICK && click.copy_pointer_events(events[..])!!==2 &&
        events[0].kind==input::Kind.PRESS && events[1].kind==input::Kind.RELEASE && events[0].button==input::MouseButton.LEFT && events[0].click_count==1 && events[0].x==16 && events[0].y==22,
        "Source Click fallback copies primary single-click events at logical center without OS input injection");
    check(store.dispatch({current,ax::Action.FOCUS,{}})!!.fallback==ax::Builtin.FOCUS,"Source Focus fallback is a typed caller instruction, not a fabricated native focus change");
    ax::Store copied=store; check(@fault_is(copied.status(),ax::MOVED),"Copied Store cannot address its address-anchored owner");
    second.revision=777; uint thread=app.thread; app.thread++;
    check(@fault_is(store.copy_snapshot(second),gpui::WRONG_THREAD) && second.revision==777,"Wrong-thread snapshot publication preserves caller output"); app.thread=thread;
    uint snapshot_thread=first.thread; first.thread++;
    check(@fault_is(first.string(BUTTON,ax::StringProperty.LABEL),gpui::WRONG_THREAD),"Reader snapshots retain explicit owning-thread checks"); first.thread=snapshot_thread;
    check(@fault_is(app.close(),ownership::OWNERS_REMAIN),"Live Store prevents parent App close before cleanup");
    store.close()!!; store.dispose(); app.close()!!;
    check(first.string(EDITOR,ax::StringProperty.DESCRIPTION)!!=="Line1\nLine2\0End" && first.valid()!!,"Copied readers keep values after Store/App close without retaining them");
    check(@fault_is(store.dispatch({current,ax::Action.CLICK,{}}),ax::CLOSED),"Closed live-tree action authority rejects before any delivery");
}
fn void failures_and_activation() @noinline
{
    gpui::App app; app.init()!!; ax::Store store; store.init(&app)!!;
    ax::Snapshot* snapshot=mem::new(ax::Snapshot); defer mem::free(snapshot);
    ax::Frame frame=store.begin_frame("Inactive")!!;
    check(!frame.active()!! && !frame.leaf(BUTTON,ax::Role.BUTTON)!!,"Inactive frame construction omits semantic nodes");
    (void)store.request_active(true)!!;
    check(!frame.commit()!! && @fault_is(store.copy_snapshot(snapshot),ax::NO_SNAPSHOT),"Mid-frame activation waits for a complete newly active frame");
    frame=store.begin_frame("Committed")!!; (void)frame.leaf(BUTTON,ax::Role.BUTTON)!!; check(frame.commit()!!,"Next active frame publishes root plus button");
    store.copy_snapshot(snapshot)!!; ulong revision=snapshot.revision;
    frame=store.begin_frame("Discarded")!!; (void)frame.leaf(BUTTON,ax::Role.BUTTON)!!;
    app.dirty=false; (void)store.request_active(false)!!;
    check(app.dirty && frame.active()!! && !frame.commit()!!,"Deactivation requests refresh while frame activation stays fixed and publication is suppressed");
    store.copy_snapshot(snapshot)!!; check(snapshot.revision==revision,"Suppressed publication preserves prior copied semantic state");
    (void)store.request_active(true)!!;
    frame=store.begin_frame("Late bad reference")!!; (void)frame.leaf(BUTTON,ax::Role.BUTTON)!!; frame.relate(BUTTON,ax::RelationKind.DESCRIBED_BY,(ax::NodeId)999)!!;
    check(@fault_is(frame.commit(),ax::INVALID_SNAPSHOT),"Dangling forward references fail at full-tree commit");
    store.copy_snapshot(snapshot)!!; check(snapshot.revision==revision && @fault_is(store.close(),ax::BUSY),"Failed publication keeps prior tree and requires staging cleanup"); frame.abort()!!;
    frame=store.begin_frame("Duplicate")!!; (void)frame.leaf(BUTTON,ax::Role.BUTTON)!!;
    check(@fault_is(frame.leaf(BUTTON,ax::Role.BUTTON),ax::DUPLICATE_NODE) && @fault_is(frame.commit(),ax::DUPLICATE_NODE),"Duplicate IDs poison staging in optimized builds instead of silent dropping"); frame.abort()!!;
    frame=store.begin_frame("Invalid numeric")!!; double nan=bitcast((ulong)0x7ff8000000000000,double);
    check(@fault_is(frame.number(ax::ROOT,ax::NumberProperty.VALUE,nan),ax::INVALID_PROPERTY),"Nonfinite property rejects before publication"); frame.abort()!!;
    frame=store.begin_frame("Bad character split")!!; (void)frame.leaf(RUN,ax::Role.TEXT_RUN,true)!!; frame.text(RUN,ax::StringProperty.VALUE,"\r\n")!!;
    char[2] split={1,1}; check(@fault_is(frame.character_lengths(RUN,split[..]),ax::INVALID_PROPERTY),"A CRLF hard break cannot be split into two authored characters"); frame.abort()!!;
    frame=store.begin_frame("Valueless run")!!; (void)frame.leaf(RUN,ax::Role.TEXT_RUN,true)!!;
    check(@fault_is(frame.commit(),ax::INVALID_SNAPSHOT),"A TextRun without characters cannot publish"); frame.abort()!!;
    frame=store.begin_frame("Run child")!!; (void)frame.push(RUN,ax::Role.TEXT_RUN,true)!!; frame.text(RUN,ax::StringProperty.VALUE,"a")!!;
    char[1] one={1}; frame.character_lengths(RUN,one[..])!!; (void)frame.leaf(BUTTON,ax::Role.BUTTON)!!; frame.pop()!!;
    check(@fault_is(frame.commit(),ax::INVALID_SNAPSHOT),"A TextRun is a leaf"); frame.abort()!!;
    frame=store.begin_frame("Unbalanced")!!; (void)frame.push(BUTTON,ax::Role.BUTTON)!!;
    check(@fault_is(frame.commit(),ax::UNBALANCED_FRAME),"Unbalanced scoped builder cannot publish partial hierarchy"); frame.abort()!!;
    frame=store.begin_frame("Full")!!;
    for (uint i=1;i<ax::NODE_LIMIT;i++) (void)frame.leaf((ax::NodeId)i,ax::Role.LABEL)!!;
    check(@fault_is(frame.leaf((ax::NodeId)ax::NODE_LIMIT,ax::Role.LABEL),ax::CAPACITY),"Node capacity rejects before any partial new snapshot"); frame.abort()!!;
    frame=store.begin_frame("Old alias")!!; ax::Frame old=frame; frame.abort()!!;
    frame=store.begin_frame("Fresh")!!;
    check(@fault_is(old.leaf((ax::NodeId)5,ax::Role.BUTTON),ax::STALE_FRAME),"Old staging token cannot poison a fresh builder"); check(frame.commit()!!,"Fresh builder remains usable after rejected stale alias");
    check(@fault_is(store.copy_snapshot(store.state.current),ax::INVALID_OUTPUT),"Snapshot copy rejects aliases to its private current model");
    ulong serial=store.state.frame_serial; store.state.frame_serial=ulong::max;
    check(@fault_is(store.begin_frame("Exhausted"),ax::GENERATION_EXHAUSTED) && !store.status()!!.building,"Frame generation exhaustion has no partial allocation"); store.state.frame_serial=serial;
    store.dispose(); store.dispose(); app.close()!!;
    gpui::App forced_app; forced_app.init()!!; ax::Store forced; forced.init(&forced_app,true)!!;
    forced_app.dirty=false;
    check(!forced.request_active(true)!! && !forced.status()!!.enabled && !forced_app.dirty,"Force-disabled accessibility cannot be activated or demand frames by requests");
    frame=forced.begin_frame("Disabled")!!; check(!frame.commit()!! && @fault_is(forced.copy_snapshot(snapshot),ax::NO_SNAPSHOT),"Force-disabled service never publishes a placeholder tree"); forced.dispose(); forced_app.close()!!;
}
fn void run()
{
    $assert $defined(ax::Store.dispose) && $defined(ax::Frame.dispose) : "Accessibility retained owners/scopes must keep disposable markers";
    accessibility_source_facts::run(); snapshots_and_identity(); failures_and_activation();
    io::printn("Accessibility V210 portable model checks passed: stable IDs, optional UTF8/numeric state, text units, copied readers, focus/activation, transactional failures/capacity and optimized ownership; no provider");
}
