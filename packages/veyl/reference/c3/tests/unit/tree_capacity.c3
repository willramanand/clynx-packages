// Step 1.5H: configurable, heap-backed element tree capacity.
module tree_capacity_checks;
import gpui @public,ui,ui::elements @public,ui::layout::backend @public,std::io,std::time,libc;
alias el=module ui::elements;
fn void check(bool yes,String message){if(!yes){io::eprintfn("TREE CAPACITY FAILED: %s",message);libc::exit(1);}}
macro bool @fault_is(#expression,fault expected){if(catch error=#expression)return error==expected;return false;}

fn void limits_validation() @noinline
{
    gpui::App app;app.init()!!;defer app.shutdown()!!;
    el::TreeLimits[] invalid={{0,4,16},{el::NODE_MAX+1,4,16},{8,0,16},{8,el::DEPTH+1,16},{8,4,0},{8,4,el::TEXT_MAX+1}};
    foreach(limits:invalid)
    {
        el::Tree tree;
        check(@fault_is(tree.init(&app,limits),el::INVALID_ELEMENT),"Out-of-range limits are rejected at init");
    }
    el::Tree tree;tree.init(&app,{el::NODE_MAX,el::DEPTH,el::TEXT_MAX})!!;tree.close()!!;
    check(el::DEFAULT_TREE_LIMITS.nodes>=100_000 && el::DEFAULT_TREE_LIMITS.depth==el::DEFAULT_DEPTH && el::DEPTH>=200,
        "Defaults cover the 100k-node target; depth 200 is within the opt-in maximum");
    $assert (ulong)el::NODE_MAX*3<=ui::layout::NODE_LIMIT;
}

// Adds `count` sibling leaves under the root; the root is node 1.
fn void? add_leaves(el::Frame frame,uint count) @noinline
{
    el::Node root=frame.root()!;
    for(uint i=0;i<count;i++)(void)frame.add(root,el::box((el::Key)(i+2),1))!;
}
// Nests `levels` containers below the root (root depth 1).
fn el::Node? add_chain(el::Frame frame,uint levels) @noinline
{
    el::Node parent=frame.root()!;
    for(uint i=0;i<levels;i++)parent=frame.add(parent,el::box((el::Key)(i+2),0).column(0,0))!;
    return parent;
}

// Faults at limit+1 for nodes, depth and text, both at small custom limits and
// at the defaults (build only: the fault precedes layout).
fn void limit_faults() @noinline
{
    gpui::App app;app.init()!!;defer app.shutdown()!!;
    el::TreeLimits small={8,4,16};
    el::Tree tree;tree.init(&app,small)!!;defer tree.close()!!;
    tree.@frame({0,0,100,100},el::box((el::Key)1,0).column(0,0);el::Frame frame)
    {
        add_leaves(frame,7)!!;
        check(@fault_is(frame.add(frame.root()!!,el::box((el::Key)99,1)),el::CAPACITY),"Node limit+1 faults");
        frame.layout()!!;frame.prepaint()!!;frame.paint()!!;frame.commit()!!;
    }!!;
    tree.@frame({0,0,100,100},el::box((el::Key)1,0).column(0,0);el::Frame frame)
    {
        el::Node deepest=add_chain(frame,3)!!;
        check(@fault_is(frame.add(deepest,el::box((el::Key)99,1)),el::CAPACITY),"Depth limit+1 faults");
        frame.layout()!!;frame.prepaint()!!;frame.paint()!!;frame.commit()!!;
    }!!;
    tree.@frame({0,0,100,100},el::box((el::Key)1,0).column(0,0);el::Frame frame)
    {
        (void)frame.add(frame.root()!!,el::box((el::Key)2,10).label("0123456789",1,ui::rgb(0)))!!;
        (void)frame.add(frame.root()!!,el::box((el::Key)3,10).label("abcdef",1,ui::rgb(0)))!!;
        check(@fault_is(frame.add(frame.root()!!,el::box((el::Key)4,10).label("x",1,ui::rgb(0))),el::CAPACITY),"Text limit+1 faults");
        frame.layout()!!;frame.prepaint()!!;frame.paint()!!;frame.commit()!!;
    }!!;
    // Wide flat fanout at a 20k cap: sibling-key admission stays O(1) per add,
    // duplicates are still refused, and limit+1 faults.
    el::Tree flat;flat.init(&app,{20_000,el::DEPTH,64})!!;defer flat.close()!!;
    flat.@frame({0,0,100,100},el::box((el::Key)1,0).column(0,0);el::Frame frame)
    {
        add_leaves(frame,19_999)!!;
        check(@fault_is(frame.add(frame.root()!!,el::box((el::Key)2,1)),el::DUPLICATE_KEY),"Duplicate sibling key refused in a wide parent");
        check(@fault_is(frame.add(frame.root()!!,el::box((el::Key)0xFFFFFF,1)),el::CAPACITY),"Node limit+1 faults at 20k");
    }!!;
    // Default node cap (NODE_MAX) is not filled here: ~53 KB NodeData x 131072
    // commits ~7 GB (1.5H2). Its fault path is the same check as above.
    el::Tree wide;wide.init(&app)!!;defer wide.close()!!;
    wide.@frame({0,0,100,100},el::box((el::Key)1,0).column(0,0);el::Frame frame)
    {
        el::Node deepest=add_chain(frame,el::DEFAULT_TREE_LIMITS.depth-1)!!;
        check(@fault_is(frame.add(deepest,el::box((el::Key)0xFFFFFF,1)),el::CAPACITY),"Default depth limit+1 faults");
    }!!;
}

fn void? over_limit_frame(el::Tree* tree) @noinline
{
    tree.@frame({0,0,100,100},el::box((el::Key)1,0).column(0,0);el::Frame frame)
    {
        (void)frame.add(frame.root()!,el::box((el::Key)100,20).on_click((ui::Action)9).label("dirty",1,ui::rgb(0)))!;
        add_leaves(frame,7)!;
    }!;
}
// A frame that faults after admitting more nodes than the committed snapshot
// rolls back: hit testing still sees the prior commit, and the next frame works.
fn void rollback() @noinline
{
    gpui::App app;app.init()!!;defer app.shutdown()!!;
    el::Tree tree;tree.init(&app,{8,4,64})!!;defer tree.close()!!;
    tree.@frame({0,0,100,100},el::box((el::Key)1,0).column(0,0);el::Frame frame)
    {
        (void)frame.add(frame.root()!!,el::box((el::Key)2,20).on_click((ui::Action)7).label("kept",1,ui::rgb(0)))!!;
        frame.layout()!!;frame.prepaint()!!;frame.paint()!!;frame.commit()!!;
    }!!;
    check(tree.hit(5,5)!!.action==(ui::Action)7,"Committed snapshot hit");
    el::Key[2] path={(el::Key)1,(el::Key)2};
    el::ElementId kept=tree.find(path[..])!!;
    usz quads=tree.quads()!!.len;
    el::NodeData* node=&tree.state.nodes[1];
    sz offset=node.text_offset;sz length=node.text_length;
    check((String)tree.state.committed_text[offset:offset+length]=="kept","Committed text before the fault");
    check(@fault_is(over_limit_frame(&tree),el::CAPACITY),"Over-limit frame faults");
    check(tree.hit(5,5)!!.action==(ui::Action)7,"Faulted frame rolls back to the previous snapshot");
    check(tree.find(path[..])!!.equals(kept),"Faulted frame keeps committed identity lookup");
    check(tree.quads()!!.len==quads,"Faulted frame keeps the committed scene");
    check((String)tree.state.committed_text[offset:offset+length]=="kept","Faulted frame leaves committed text untouched");
    tree.@frame({0,0,100,100},el::box((el::Key)1,0).column(0,0);el::Frame frame)
    {
        (void)frame.add(frame.root()!!,el::box((el::Key)3,20).on_click((ui::Action)9))!!;
        frame.layout()!!;frame.prepaint()!!;frame.paint()!!;frame.commit()!!;
    }!!;
    check(tree.hit(5,5)!!.action==(ui::Action)9,"Tree recovers after the faulted frame");
}

// `total` nodes: a chain to `depth` with leaves spread over its containers.
// Each container has padding 1, so the deepest leaf sits at x == depth.
fn void? build_wide_deep(el::Frame frame,uint total,uint depth,el::Node* deepest_leaf) @noinline
{
    uint leaves_per=(total-depth)/depth;uint extra=(total-depth)%depth;
    el::Node parent=frame.root()!;
    for(uint level=0;level<depth;level++)
    {
        uint count=leaves_per+(level<extra?1:0);
        if(level+1<depth)
        {
            for(uint i=0;i<count;i++)(void)frame.add(parent,el::box((el::Key)(i+2),1))!;
            parent=frame.add(parent,el::box((el::Key)1,0).column(1,0))!;
        }
        else
        {
            for(uint i=0;i<count;i++)*deepest_leaf=frame.add(parent,el::box((el::Key)(i+2),1))!;
        }
    }
}
fn el::Element root_box() => el::box((el::Key)1,0).column(1,0);
fn void? full_frame(el::Tree* tree,uint total,uint depth,ui::Rect* leaf_bounds) @noinline
{
    tree.@frame({0,0,1000,1000},root_box();el::Frame frame)
    {
        el::Node leaf;build_wide_deep(frame,total,depth,&leaf)!;
        frame.layout()!;*leaf_bounds=frame.bounds(leaf)!;
        frame.prepaint()!;frame.paint()!;frame.commit()!;
    }!;
}

// After commit the build text arena still matches the committed nodes (it is
// copied, not swapped), across frames whose text differs.
fn void committed_text() @noinline
{
    gpui::App app;app.init()!!;defer app.shutdown()!!;
    el::Tree tree;tree.init(&app)!!;defer tree.close()!!;
    String[2] labels={"first frame","second"};
    foreach(text:labels)
    {
        tree.@frame({0,0,100,100},el::box((el::Key)1,0).column(0,0);el::Frame frame)
        {
            (void)frame.add(frame.root()!!,el::box((el::Key)2,20).label(text,1,ui::rgb(0)))!!;
            frame.layout()!!;frame.prepaint()!!;frame.paint()!!;frame.commit()!!;
        }!!;
        el::NodeData* node=&tree.state.nodes[1];
        check((String)tree.state.text[node.text_offset:node.text_length]==text,"Committed node text reads this frame's bytes");
        check((String)tree.state.committed_text[node.text_offset:node.text_length]==text,"Committed text arena holds this frame's bytes");
    }
}

// Default limits with the depth raised to the opt-in maximum.
fn el::TreeLimits deep_limits(){el::TreeLimits limits=el::DEFAULT_TREE_LIMITS;limits.depth=el::DEPTH;return limits;}

// A bare chain to the maximum depth runs every phase: the native solve moves
// to a fiber stack and the C3 walks fit the caller's stack (tree-capacity.md).
fn void max_depth() @noinline
{
    gpui::App app;app.init()!!;defer app.shutdown()!!;
    el::Tree tree;tree.init(&app,deep_limits())!!;defer tree.close()!!;
    tree.@frame({0,0,100,100},el::box((el::Key)1,0).column(0,0);el::Frame frame)
    {
        el::Node deepest=add_chain(frame,el::DEPTH-1)!!;
        check(@fault_is(frame.add(deepest,el::box((el::Key)0xFFFFFF,1)),el::CAPACITY),"Opt-in depth limit+1 faults");
        frame.layout()!!;frame.prepaint()!!;frame.paint()!!;frame.commit()!!;
    }!!;
}

fn void wide_deep() @noinline
{
    gpui::App app;app.init()!!;defer app.shutdown()!!;
    TrackingAllocator tracker;tracker.init(mem);defer tracker.free();
    mem::@scoped(&tracker)
    {
        el::Tree tree;tree.init(&app,deep_limits())!!;
        ui::Rect leaf;
        full_frame(&tree,10_000,200,&leaf)!!;
        check(leaf.x==200 && leaf.width==1000-2*200,"10k nodes at depth 200 build, lay out, paint and commit");
        full_frame(&tree,10_000,200,&leaf)!!;
        sz warm_count=tracker.total_allocation_count();ulong warm_commits=el::stable_commit_count();
        for(uint i=0;i<3;i++)full_frame(&tree,10_000,200,&leaf)!!;
        check(el::stable_commit_count()==warm_commits,"Warm frames commit no new pages");
        check(tracker.total_allocation_count()==warm_count,"Warm frames allocate nothing");
        tree.close()!!;
    };
}

// Content plus children lays out as grid -> (flow, content): two layout levels
// per element. A chain of such elements at the opt-in maximum depth needs
// ui::layout::DEPTH_LIMIT >= 2 * DEPTH + 1 and solves on the fiber stack.
fn void wrapper_depth() @noinline
{
    gpui::App app;app.init()!!;defer app.shutdown()!!;
    el::Tree tree;tree.init(&app,deep_limits())!!;defer tree.close()!!;
    tree.@frame({0,0,100,100},el::box((el::Key)1,0).column(0,0);el::Frame frame)
    {
        el::Node parent=frame.root()!!;
        for(uint i=0;i<el::DEPTH-1;i++)parent=frame.add(parent,el::box((el::Key)(i+2),0).column(0,0).label("x",1,ui::rgb(0)))!!;
        frame.layout()!!;
        check(frame.bounds(parent)!!.width>0,"Content+children chain at the opt-in maximum depth lays out");
        frame.prepaint()!!;frame.paint()!!;frame.commit()!!;
    }!!;
    check(ui::layout::DEPTH_LIMIT>=2*el::DEPTH+1,"Layout depth limit covers wrapper levels");
}

// The DLL's cache ABI must match this build, and a DLL reporting a different
// node (field 4) or depth (field 5) limit is refused.
fn void cache_abi() @noinline
{
    uint[6] fields=backend::native_cache_abi();
    check(fields[4]==ui::layout::NODE_LIMIT && fields[5]==ui::layout::DEPTH_LIMIT && backend::cache_abi_matches(fields,fields[3]),
        "Loaded layout DLL reports this build's node and depth limits");
    uint[6] node=fields;node[4]--;
    check(!backend::cache_abi_matches(node,fields[3]),"Node-limit mismatch (field 4) is refused");
    uint[6] depth=fields;depth[5]=256;
    check(!backend::cache_abi_matches(depth,fields[3]),"Depth-limit mismatch (field 5) is refused");
    uint[6] version=fields;version[0]=4;
    check(!backend::cache_abi_matches(version,fields[3]),"Cache ABI version mismatch is refused");
}

fn void? grow_frame(el::Tree* tree,uint count) @noinline
{
    tree.@frame({0,0,100,100},el::box((el::Key)1,0).column(0,0);el::Frame frame)
    {
        add_leaves(frame,count)!;
        frame.layout()!;frame.prepaint()!;frame.paint()!;frame.commit()!;
    }!;
}
// Every page commit of a growth can fail (injected through the
// stable_commit_failure seam): committed pages persist, so each retry lets the
// commit that failed last time succeed and fails the next one, walking every
// commit of the growth in order. node_capacity is published only after all
// node-indexed stores grew, so a failed growth never leaves a store smaller
// than the capacity the tree reports; the retry then completes.
fn void grow_failure() @noinline
{
    gpui::App app;app.init()!!;defer app.shutdown()!!;
    el::Tree tree;tree.init(&app,{4096,8,4096})!!;defer tree.close()!!;
    grow_frame(&tree,10)!!;
    uint faults=0;
    for(uint attempt=0;attempt<400;attempt++)
    {
        el::stable_commit_failure=el::stable_commit_count()+(attempt ? 2UL : 1UL);
        fault failed=@catch(grow_frame(&tree,300));
        el::stable_commit_failure=0;
        el::State* state=tree.state;
        check(state.sibling_keys.len>=el::sibling_table_size(state.node_capacity) && state.nodes.len>=state.node_capacity &&
            state.namespace_candidates.len>=state.node_capacity,"Failed growth never publishes a capacity its stores lack");
        if(!failed)break;
        check(failed==mem::OUT_OF_MEMORY,"Injected commit failure surfaces as OUT_OF_MEMORY");
        faults++;
    }
    check(faults>0 && faults<400,"Injected commit failures faulted the growing frame, then the retries finished it");
    grow_frame(&tree,300)!!;
    check(tree.state.node_capacity>=301,"Growth completes after the injected failures");
}

fn void run()
{
    limits_validation();limit_faults();rollback();committed_text();max_depth();wide_deep();
    wrapper_depth();cache_abi();grow_failure();
    io::printn("Tree capacity passed: limits validation, node/depth/text limit+1 faults (custom, default and opt-in max), rollback, committed text, max-depth chain, 10k nodes depth 200 with zero warm allocations, wrapper-depth chain, cache ABI refusal, failed-growth capacity");
}

// Perf probe (focused entry only): build+layout+prepaint+paint+commit per
// frame size, with a per-phase split of the last timed frame. Clock.mark()
// restarts the clock, so each phase entry is that phase's own duration.
fn long? timed_frame(el::Tree* tree,uint total,uint depth,long[5]* phases) @noinline
{
    time::Clock started=clock::now();
    tree.@frame({0,0,1000,1000},root_box();el::Frame frame)
    {
        el::Node leaf;build_wide_deep(frame,total,depth,&leaf)!;(*phases)[0]=(long)started.mark();
        frame.layout()!;(*phases)[1]=(long)started.mark();
        frame.prepaint()!;(*phases)[2]=(long)started.mark();
        frame.paint()!;(*phases)[3]=(long)started.mark();
        frame.commit()!;
    }!;
    (*phases)[4]=(long)started.mark();
    long sum=0;foreach(ns:*phases)sum+=ns;
    return sum;
}
fn void perf()
{
    gpui::App app;app.init()!!;defer app.shutdown()!!;
    uint[] sizes={1_000,10_000,100_000};
    foreach(total:sizes)
    {
        el::Tree tree;tree.init(&app,deep_limits())!!;defer tree.close()!!;
        uint depth=total<200?total:200;
        uint runs=total>=100_000?2:5;
        long[5] phases;
        long cold=timed_frame(&tree,total,depth,&phases)!!;
        io::printfn("tree-capacity perf: %d nodes cold frame %.2f ms",total,(double)cold/1e6);(void)io::stdout().flush();
        long best=long::max;long sum=0;
        for(uint i=0;i<runs;i++)
        {
            long ns=timed_frame(&tree,total,depth,&phases)!!;
            sum+=ns;if(ns<best)best=ns;
        }
        io::printfn("tree-capacity perf: %d nodes depth %d: best %.2f ms, mean %.2f ms over %d warm frames; last split build %.2f layout %.2f prepaint %.2f paint %.2f commit %.2f ms",
            total,depth,(double)best/1e6,(double)sum/runs/1e6,runs,(double)phases[0]/1e6,(double)phases[1]/1e6,
            (double)phases[2]/1e6,(double)phases[3]/1e6,(double)phases[4]/1e6);
        (void)io::stdout().flush();
    }
}
