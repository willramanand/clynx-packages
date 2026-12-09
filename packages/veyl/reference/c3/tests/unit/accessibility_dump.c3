// a11y-dump/1 goldens (tests/goldens/a11y-dump/, embedded so they are byte-compared on any checkout; see
// .gitattributes eol=lf) over the accessibility model fixture and the element_semantics element fixtures.
module accessibility_dump_checks;
import accessibility, accessibility_checks, element_semantics_checks, gpui, ui::elements, std::io, libc;
alias ax=module accessibility;alias el=module ui::elements;alias esc=module element_semantics_checks;alias ac=module accessibility_checks;
const char[*] WORKBENCH_TEXT=$embed("../goldens/a11y-dump/workbench.txt");
const char[*] WORKBENCH_JSON=$embed("../goldens/a11y-dump/workbench.json");
const char[*] WORKBENCH_GEOMETRY_TEXT=$embed("../goldens/a11y-dump/workbench.geometry.txt");
const char[*] WORKBENCH_GEOMETRY_JSON=$embed("../goldens/a11y-dump/workbench.geometry.json");
const char[*] BUTTON_TEXT=$embed("../goldens/a11y-dump/element_button.txt");
const char[*] FOCUS_TEXT=$embed("../goldens/a11y-dump/element_focus.txt");
const char[*] FOCUS_JSON=$embed("../goldens/a11y-dump/element_focus.json");
const char[*] FOCUS_GEOMETRY_TEXT=$embed("../goldens/a11y-dump/element_focus.geometry.txt");
const char[*] ESCAPES_TEXT=$embed("../goldens/a11y-dump/escapes.txt");
const char[*] ESCAPES_JSON=$embed("../goldens/a11y-dump/escapes.json");
const char[*] TRAPS_TEXT=$embed("../goldens/a11y-dump/element_traps.txt");
fn void check(bool value,String message){if(!value){io::eprintfn("A11Y DUMP CHECK FAILED: %s",message);libc::exit(1);}}
macro bool @fault_is(#expression,fault expected){if(catch error=#expression)return error==expected;return false;}
fn bool contains(String haystack,String needle)
{
    if(needle.len>haystack.len)return false;
    for(usz i=0;i+needle.len<=haystack.len;i++)if(haystack[i:needle.len]==needle)return true;
    return false;
}
fn ax::Snapshot* workbench()
{
    gpui::App app;app.init()!!;ax::Store store;store.init(&app)!!;(void)store.request_active(true)!!;
    ax::Frame frame=store.begin_frame("Workbench ✓")!!;ac::build(frame)!!;check(frame.commit()!!,"Workbench fixture publishes");
    ax::Snapshot* snapshot=mem::new(ax::Snapshot);store.copy_snapshot(snapshot)!!;store.dispose();app.close()!!;return snapshot;
}
// One label whose value hits every escape branch: quote, backslash, tab, C0 (0x1f), DEL (0x7f), plus valid UTF-8.
fn ax::Snapshot* escapes()
{
    gpui::App app;app.init()!!;ax::Store store;store.init(&app)!!;(void)store.request_active(true)!!;
    ax::Frame frame=store.begin_frame("")!!;(void)frame.leaf((ax::NodeId)1,ax::Role.LABEL)!!;
    frame.text((ax::NodeId)1,ax::StringProperty.VALUE,"a\"b\\c\t\x1f\x7f é")!!;check(frame.commit()!!,"Escape fixture publishes");
    ax::Snapshot* snapshot=mem::new(ax::Snapshot);store.copy_snapshot(snapshot)!!;store.dispose();app.close()!!;return snapshot;
}
// 0 = one button, 1 = focus/active-descendant/clipped fixture at scale 2, 2 = focus-scope fixture.
fn ax::Snapshot* element_snapshot(uint kind)
{
    gpui::App* app=mem::new(gpui::App);app.init()!!;el::Tree tree;tree.init(app)!!;tree.enable_accessibility("Dump")!!;(void)tree.request_accessibility(true)!!;
    switch(kind)
    {
        case 0: esc::draw(&tree,el::box((el::Key)2,30).width(el::px(70)).on_click((ui::Action)7).accessible_button("Run").accessibility_id("run"))!!;
        case 1:
            tree.state.device_scale=2;esc::focus_frame(&tree)!!;
            tree.focus(tree.find({(el::Key)1,(el::Key)5,(el::Key)6})!!)!!;esc::focus_frame(&tree)!!;
        default: esc::trap_frame(&tree);
    }
    ax::Snapshot* snapshot=mem::new(ax::Snapshot);tree.copy_accessibility_snapshot(snapshot)!!;tree.close()!!;app.close()!!;mem::free(app);return snapshot;
}
fn char[] dump_bytes(ax::Snapshot* snapshot,ax::DumpMode mode,bool geometry=false)
{
    usz size=ax::dump_size(snapshot,mode,geometry)!!;char[] buffer=mem::new_array(char,(sz)size);
    String text=ax::dump(snapshot,mode,buffer,geometry)!!;check(text.len==size && text.ptr==buffer.ptr,"dump returns exactly the dump_size prefix of the caller buffer");
    return buffer;
}
uint golden_failures;
// Every golden is compared before the run fails, so one run reports all drifted files.
fn void expect(String name,ax::Snapshot* snapshot,ax::DumpMode mode,bool geometry,char[] golden)
{
    char[] actual=dump_bytes(snapshot,mode,geometry);
    if((String)actual!=(String)golden)
    {
        io::eprintfn("A11Y DUMP GOLDEN %s differs (golden %d bytes, actual %d bytes); actual follows",name,golden.len,actual.len);
        io::eprintfn("---BEGIN %s---",name);io::eprint((String)actual);io::eprintfn("---END %s---",name);golden_failures++;
    }
    mem::free(actual.ptr);
}
fn void goldens()
{
    ax::Snapshot* bench=workbench();
    expect("workbench.txt",bench,ax::DumpMode.TEXT,false,WORKBENCH_TEXT[..]);
    expect("workbench.json",bench,ax::DumpMode.JSON,false,WORKBENCH_JSON[..]);
    expect("workbench.geometry.txt",bench,ax::DumpMode.TEXT,true,WORKBENCH_GEOMETRY_TEXT[..]);
    expect("workbench.geometry.json",bench,ax::DumpMode.JSON,true,WORKBENCH_GEOMETRY_JSON[..]);
    mem::free(bench);
    ax::Snapshot* esc_fixture=escapes();
    expect("escapes.txt",esc_fixture,ax::DumpMode.TEXT,false,ESCAPES_TEXT[..]);
    expect("escapes.json",esc_fixture,ax::DumpMode.JSON,false,ESCAPES_JSON[..]);
    mem::free(esc_fixture);
    ax::Snapshot* button=element_snapshot(0);expect("element_button.txt",button,ax::DumpMode.TEXT,false,BUTTON_TEXT[..]);mem::free(button);
    ax::Snapshot* focus=element_snapshot(1);
    expect("element_focus.txt",focus,ax::DumpMode.TEXT,false,FOCUS_TEXT[..]);
    expect("element_focus.json",focus,ax::DumpMode.JSON,false,FOCUS_JSON[..]);
    expect("element_focus.geometry.txt",focus,ax::DumpMode.TEXT,true,FOCUS_GEOMETRY_TEXT[..]);
    mem::free(focus);
    ax::Snapshot* traps=element_snapshot(2);expect("element_traps.txt",traps,ax::DumpMode.TEXT,false,TRAPS_TEXT[..]);mem::free(traps);
    check(!golden_failures,"Every a11y-dump/1 golden matches byte for byte");
}
fn void determinism_and_options()
{
    ax::Snapshot* first=workbench();ax::Snapshot* second=workbench();
    ax::DumpMode[2] modes={ax::DumpMode.TEXT,ax::DumpMode.JSON};
    bool[2] geometries={false,true};
    foreach(mode:modes)foreach(geometry:geometries)
    {
        char[] a=dump_bytes(first,mode,geometry);char[] b=dump_bytes(first,mode,geometry);char[] c=dump_bytes(second,mode,geometry);
        check((String)a==(String)b,"Two dumps of one snapshot are byte-equal");
        check((String)a==(String)c,"Dumps of two independently built equal snapshots are byte-equal");
        mem::free(a.ptr);mem::free(b.ptr);mem::free(c.ptr);
    }
    char[] plain=dump_bytes(first,ax::DumpMode.TEXT);char[] geometry=dump_bytes(first,ax::DumpMode.TEXT,true);
    check(!contains((String)plain,"bounds=") && !contains((String)plain,"device=") && contains((String)geometry,"bounds=") && contains((String)geometry,"device="),"Geometry appears only when requested");
    char[] json=dump_bytes(first,ax::DumpMode.JSON);char[] json_geometry=dump_bytes(first,ax::DumpMode.JSON,true);
    check(!contains((String)json,"\"bounds\"") && contains((String)json_geometry,"\"bounds\"") && contains((String)json,"\"format\": \"a11y-dump/1\""),"JSON geometry is opt-in and carries the format word");
    check((String)plain[:12]=="a11y-dump/1\n","Text dump starts with the format word");
    mem::free(plain.ptr);mem::free(geometry.ptr);mem::free(json.ptr);mem::free(json_geometry.ptr);
    // Preorder is defined by parent links, not array position: swapping the ITEM and EDITOR slots (both parents still
    // precede their children) leaves the dump byte-identical.
    ax::Snapshot* swapped=mem::new(ax::Snapshot);*swapped=*first;
    uint item=0;uint editor=0;
    foreach(i,node:first.data.nodes[:first.data.count]){if(node.id==ac::ITEM)item=(uint)i;if(node.id==ac::EDITOR)editor=(uint)i;}
    check(item && editor && item+1==editor,"Fixture has the container item directly before the editor in array order");
    ax::Node moved=swapped.data.nodes[editor];swapped.data.nodes[editor]=swapped.data.nodes[item];swapped.data.nodes[item]=moved;
    check(swapped.valid()!! ,"Slot-swapped copy is still structurally valid");
    ax::DumpMode[2] order_modes={ax::DumpMode.TEXT,ax::DumpMode.JSON};
    foreach(mode:order_modes)
    {
        char[] original=dump_bytes(first,mode);char[] reordered=dump_bytes(swapped,mode);
        check((String)original==(String)reordered,"Dump order follows parent links, not array position");
        mem::free(original.ptr);mem::free(reordered.ptr);
    }
    mem::free(swapped);
    mem::free(first);mem::free(second);
}
fn void capacity()
{
    ax::Snapshot* bench=workbench();
    ax::DumpMode[2] modes={ax::DumpMode.TEXT,ax::DumpMode.JSON};
    foreach(mode:modes)
    {
        usz size=ax::dump_size(bench,mode)!!;check(size>0,"Dump is not empty");
        char[] buffer=mem::new_array(char,(sz)(size+1));
        check(@fault_is(ax::dump(bench,mode,buffer[:size-1]),ax::CAPACITY),"Buffer one byte short is CAPACITY");
        check(@fault_is(ax::dump(bench,mode,buffer[:0]),ax::CAPACITY),"Empty buffer is CAPACITY");
        check(ax::dump(bench,mode,buffer[:size])!!.len==size,"Buffer of exactly dump_size fits");
        check(ax::dump(bench,mode,buffer[:size+1])!!.len==size,"Buffer one byte larger fits and returns only the dump");
        mem::free(buffer.ptr);
    }
    mem::free(bench);
}
fn void invalid_snapshots()
{
    ax::DumpMode[2] modes={ax::DumpMode.TEXT,ax::DumpMode.JSON};
    char[4096] scratch;uint bad_role=999;uint bad_mode=7;ax::DumpMode bad_mode_value;*(uint*)&bad_mode_value=bad_mode;
    foreach(mode:modes)
    {
        check(@fault_is(ax::dump(null,mode,scratch[..]),ax::INVALID_SNAPSHOT) && @fault_is(ax::dump_size(null,mode),ax::INVALID_SNAPSHOT),"Null snapshot is INVALID_SNAPSHOT");
        ax::Snapshot* empty=mem::new(ax::Snapshot);
        check(@fault_is(ax::dump(empty,mode,scratch[..]),ax::INVALID_SNAPSHOT),"Zero snapshot is INVALID_SNAPSHOT");mem::free(empty);
        ax::Snapshot* bench=workbench();ax::Snapshot* copy=mem::new(ax::Snapshot);
        uint item=0;uint editor=0;
        foreach(i,node:bench.data.nodes[:bench.data.count]){if(node.id==ac::ITEM)item=(uint)i;if(node.id==ac::EDITOR)editor=(uint)i;}
        check(item && editor,"Fixture nodes found");
        usz size=ax::dump_size(bench,mode)!!;char[] buffer=mem::new_array(char,(sz)size);
        check(ax::dump(bench,mode,buffer)!!.len==size,"Pristine fixture dumps before corruption");
        // Every corruption must fail closed with INVALID_SNAPSHOT instead of dumping what it finds.
        *copy=*bench;copy.revision=0;check(@fault_is(ax::dump(copy,mode,buffer),ax::INVALID_SNAPSHOT),"Zero revision rejected");
        *copy=*bench;copy.tree=0;check(@fault_is(ax::dump(copy,mode,buffer),ax::INVALID_SNAPSHOT),"Zero tree rejected");
        *copy=*bench;copy.data.count=0;check(@fault_is(ax::dump(copy,mode,buffer),ax::INVALID_SNAPSHOT),"Zero node count rejected");
        *copy=*bench;copy.data.nodes[item].incarnation=0;check(@fault_is(ax::dump(copy,mode,buffer),ax::INVALID_SNAPSHOT),"Zero incarnation rejected");
        *copy=*bench;copy.data.nodes[editor].id=copy.data.nodes[item].id;check(@fault_is(ax::dump(copy,mode,buffer),ax::INVALID_SNAPSHOT),"Duplicate node id rejected");
        *copy=*bench;*(uint*)&copy.data.nodes[item].role=bad_role;check(@fault_is(ax::dump(copy,mode,buffer),ax::INVALID_SNAPSHOT),"Role outside the table rejected");
        *copy=*bench;copy.data.nodes[editor].strings[(uint)ax::StringProperty.VALUE].offset=copy.data.text_count+1;
        check(@fault_is(ax::dump(copy,mode,buffer),ax::INVALID_SNAPSHOT),"String reference outside the text pool rejected");
        *copy=*bench;copy.data.nodes[editor].selection.focus.node=(ax::NodeId)999;check(@fault_is(ax::dump(copy,mode,buffer),ax::INVALID_SNAPSHOT),"Selection into a missing node rejected");
        *copy=*bench;copy.data.relations[0].target=(ax::NodeId)999;check(@fault_is(ax::dump(copy,mode,buffer),ax::INVALID_SNAPSHOT),"Relation to a missing node rejected");
        *copy=*bench;copy.data.real_focus=(ax::NodeId)999;check(@fault_is(ax::dump(copy,mode,buffer),ax::INVALID_SNAPSHOT),"Focus on a missing node rejected");
        *copy=*bench;copy.data.characters[0]=1;check(@fault_is(ax::dump(copy,mode,buffer),ax::INVALID_SNAPSHOT),"Character lengths that do not cover the run rejected");
        *copy=*bench;copy.thread=bench.thread+1;check(@fault_is(ax::dump(copy,mode,buffer),gpui::WRONG_THREAD),"Foreign-thread snapshot reports WRONG_THREAD");
        check(@fault_is(ax::dump(bench,bad_mode_value,buffer),ax::INVALID_REQUEST),"Unknown dump mode rejected");
        mem::free(buffer.ptr);mem::free(copy);mem::free(bench);
    }
}
fn void run()
{
    goldens();determinism_and_options();capacity();invalid_snapshots();
    io::printn("Accessibility a11y-dump/1 checks passed: text/JSON goldens over model and element fixtures, byte-equal reruns, geometry opt-in, exact-size capacity, invalid-snapshot guard.");
}
