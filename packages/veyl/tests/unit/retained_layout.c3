module retained_layout_checks;
import gpui,ownership,ui::layout::measured,std::io,libc;
import ui::layout @public;
import ui::layout::backend @public;
import ui::elements @public;
alias ly=module ui::layout;
alias el=module ui::elements;
struct Sample { ly::Engine engine;uint calls;float height;bool fail; }
excuse { SAMPLE_FAILED }
fn void check(bool value,String message)
{if(!value){io::eprintfn("RETAINED LAYOUT CHECK FAILED: %s",message);libc::exit(1);}}
macro bool @fault_is(#expression,fault expected)
{if(catch error=#expression)return error==expected;return false;}
fn ulong[7] counters(ly::Engine engine)
{ulong[7] result;ly::access(engine)!!.native_cache.counters(result[..])!!;return result;}
fn ly::Size? measure(Sample* sample,ly::LayoutId id,ly::Measurement input)
{
    sample.calls++;
    check(@fault_is(sample.engine.clear(),ly::LAYOUT_BUSY) && @fault_is(sample.engine.release(),ly::LAYOUT_BUSY),"native callbacks retain checked busy owner");
    if(sample.fail)return SAMPLE_FAILED~;
    return {input.known.width.known?input.known.width.pixels:80,sample.height};
}
fn void run()
{
    gpui::App* app=mem::new(gpui::App);defer mem::free(app);app.init()!!;
    ly::Registry registry;registry.init(app)!!;ly::Engine engine=registry.create()!!;
    ly::Style style={.intrinsic={80,10}};
    ly::LayoutId root=engine.request(style)!!;
    ly::SpaceSize space=ly::min_size();
    engine.compute(root,space)!!;
    ulong[7] first=counters(engine);
    check(first[0]==1 && first[4]>0 && engine.bounds(root)!!.width==80,"first solve builds and measures one native leaf");
    engine.compute(root,space)!!;
    ulong[7] next=counters(engine);
    check(next[0]==1 && next[2]==0 && next[4]==first[4] && next[5]==2,"unchanged solve reuses native node and cached measurement");
    style.intrinsic={100.25f,14.25f};engine.set_style(root,style)!!;engine.compute(root,space)!!;
    next=counters(engine);
    check(next[0]==1 && next[2]==0 && next[4]>first[4] && engine.bounds(root)!!.width==101,"intrinsic metadata dirties native cache independently of packed style");
    // Final snapped edges round half toward zero after the measurement ceil.
    ly::LayoutOptions options=ly::DEFAULT_OPTIONS;options.scale=1.5f;
    engine.compute(root,space,options)!!;
    check(engine.bounds(root)!!.width>100.6f && engine.bounds(root)!!.height>14.6f,"DPI policy invalidates cached logical measurement");
    ulong[7] before_clear=counters(engine);
    ly::LayoutId retired=root;engine.clear()!!;root=engine.request(style)!!;
    check(@fault_is(engine.bounds(retired),ly::STALE_LAYOUT_ID),"public clear retires epoch before native reconciliation");
    engine.compute(root,space,options)!!;next=counters(engine);
    check(next[0]==before_clear[0] && next[4]==before_clear[4],"same frame topology retains native node and measurement across public epochs");
    engine.clear()!!;root=engine.request_measured({})!!;
    Sample sample={.engine=engine,.height=30};
    measured::compute{Sample}(engine,root,space,&sample,&measure)!!;uint calls=sample.calls;
    sample.height=55;measured::compute{Sample}(engine,root,space,&sample,&measure)!!;
    check(sample.calls>calls && engine.bounds(root)!!.height==55,"dynamic callback state is remeasured without requiring a style mutation");
    sample.fail=true;
    check(@fault_is(measured::compute{Sample}(engine,root,space,&sample,&measure),SAMPLE_FAILED) && engine.bounds(root)!!.height==55,"failed native solve leaves prior public geometry intact");
    check(counters(engine)[6]>0,"callback failure discards native cached solve state");
    sample.fail=false;sample.height=45;measured::compute{Sample}(engine,root,space,&sample,&measure)!!;
    check(engine.bounds(root)!!.height==45,"native cache rebuilds coherently after callback failure");
    ly::Engine clone=engine.clone()!!;ly::WeakEngine weak=engine.downgrade()!!;ly::Engine alias_owner=engine;
    engine.release()!!;check(@fault_is(alias_owner.info(),ownership::STALE_HANDLE) && clone.bounds(root)!!.height==45,"explicit clone retains native cache after original owner retires");
    clone.release()!!;check(@fault_is(weak.upgrade(),ownership::STALE_HANDLE),"final checked owner retires native cache");
    registry.close()!!;
    el::Tree tree;tree.init(app)!!;
    ulong[7] previous;
    for(uint frame=0;frame<3;frame++)
    {
        tree.@frame({0,0,200,100},el::box((el::Key)1,0).row(0,0);el::Frame f)
        {
            el::Node child=f.add(f.root()!!,el::box((el::Key)2,20).width(el::px(frame==2?70:40)))!!;
            f.layout()!!;
            check(f.bounds(child)!!.width==(frame==2?70:40),"actual frame layout publishes retained-tree style changes");
            f.prepaint()!!;f.paint()!!;f.commit()!!;
        }!!;
        next=counters(tree.state.layout_engine);
        if(frame>0)check(next[0]==previous[0],"actual frame epochs reuse native nodes");
        if(frame==1)check(next[4]==previous[4] && next[2]==previous[2],"unchanged frame skips native style writes and measurements");
        if(frame==2)check(next[2]>previous[2],"changed Element style updates retained native node");
        previous=next;
    }
    tree.close()!!;app.close()!!;
    io::printn("Retained native layout checks passed: static reuse, intrinsic/DPI invalidation, frame epochs, dynamic measurements, failure recovery and checked owners");
}
