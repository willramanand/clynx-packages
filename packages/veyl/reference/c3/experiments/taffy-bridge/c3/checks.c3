module probe_checks;
import probe, std::io, std::math, libc;
import probe_measure_checks;
import probe::raw @public;

fn void check(bool value, String message)
{
    if (!value) { io::eprintfn("TAFFY PROBE CHECK FAILED: %s",message); libc::exit(1); }
}
fn void near(float actual, float expected, String message)
{
    check(math::abs(actual-expected) < 0.001f,message);
}
macro bool @fault_is(#expression, fault expected)
{
    if (catch err = #expression) return err == expected;
    return false;
}

fn void main()
{
    probe::Node[5] nodes;
    probe::Bounds[6] bounds;
    nodes[0] = {.parent=uint::max,.width=probe::px(330),.height=probe::px(60),.padding=10,.gap_x=10};
    nodes[1] = {.parent=0,.width=probe::px(50),.height=probe::px(20),.grow=1};
    nodes[2] = nodes[1];
    bounds[5] = {777,777,777,777};
    probe::layout(nodes[:3],330,60,bounds[..])!!;
    near(bounds[1].x,10,"flex first child position");
    near(bounds[1].width,150,"flex equal growth");
    near(bounds[2].x,170,"flex gap and growth");
    near(bounds[2].width,150,"flex second growth");
    check(bounds[5].x == 777,"unused output capacity untouched");
    nodes[0].direction = probe::Direction.ROW_REVERSE;
    probe::layout(nodes[:3],330,60,bounds[..])!!;
    near(bounds[1].x,170,"reversed flex positions");

    nodes[0] = {.parent=uint::max,.display=probe::Display.GRID,.columns=2,.width=probe::px(220),.height=probe::px(100),.padding=5,.gap_x=10,.gap_y=10};
    for (uint index=1; index < 5; index++) { nodes[index] = {.parent=0,.height=probe::px(20)}; }
    probe::layout(nodes[..],220,100,bounds[..])!!;
    near(bounds[1].width,100,"grid equal fractional columns");
    near(bounds[1].x,5,"grid padding");
    near(bounds[2].x,115,"grid column gap");
    near(bounds[3].y,55,"grid second track placement");

    nodes[0] = {.parent=uint::max,.width=probe::px(200),.height=probe::px(40)};
    nodes[1] = {.parent=0,.height=probe::px(13),.intrinsic_width=37,.intrinsic_height=13};
    nodes[2] = {.parent=0,.height=probe::px(17),.intrinsic_width=55,.intrinsic_height=17};
    probe::layout(nodes[:3],200,40,bounds[..])!!;
    near(bounds[1].width,37,"intrinsic leaf width");
    near(bounds[2].x,37,"intrinsic sibling position");
    near(bounds[2].width,55,"distinct intrinsic context");

    nodes[0] = {.parent=uint::max,.width=probe::px(100),.height=probe::px(80),.padding=2};
    nodes[1] = {.parent=0,.display=probe::Display.BLOCK,.width=probe::px(40),.height=probe::px(40),.padding=3};
    nodes[2] = {.parent=1,.width=probe::px(10),.height=probe::px(11)};
    nodes[3] = {.parent=0,.width=probe::px(20),.height=probe::px(20)};
    probe::layout(nodes[:4],100,80,bounds[..])!!;
    near(bounds[1].x,2,"nested parent position");
    near(bounds[2].x,3,"nested child bounds are parent relative");
    near(bounds[3].x,42,"sibling after noncontiguous subtree");
    nodes[1].display=probe::Display.HIDDEN;
    probe::layout(nodes[:4],100,80,bounds[..])!!;
    near(bounds[1].width,0,"hidden parent has no layout width");
    near(bounds[2].width,0,"hidden descendant has no layout width");
    near(bounds[3].x,2,"hidden subtree does not occupy flex space");

    nodes[0] = {.parent=uint::max,.width=probe::px(101),.height=probe::px(20)};
    nodes[1] = {.parent=0,.width=probe::px(0),.height=probe::px(20),.grow=1};
    nodes[2] = nodes[1];
    for (uint repeat=0; repeat < 8; repeat++)
    {
        probe::layout(nodes[:3],101,20,bounds[..])!!;
        near(bounds[1].width,50.5f,"fractional geometry is unrounded");
        near(bounds[2].x,50.5f,"fractional adjacent edge is shared");
    }

    bounds[0] = {777,777,777,777};
    nodes[2].parent=2;
    check(@fault_is(probe::layout(nodes[:3],200,40,bounds[..]),probe::INVALID_LAYOUT),"self parent rejected");
    check(bounds[0].x == 777,"invalid tree output atomic");
    nodes[2].parent=0;
    nodes[1].grow=-1;
    check(@fault_is(probe::layout(nodes[:3],200,40,bounds[..]),probe::INVALID_LAYOUT),"negative style rejected");
    nodes[1].grow=0;
    check(@fault_is(probe::layout(nodes[:3],200,40,bounds[:2]),probe::INVALID_LAYOUT),"short output rejected");
    float infinity = bitcast((uint)0x7f800000,float);
    check(@fault_is(probe::layout(nodes[:3],infinity,40,bounds[..]),probe::INVALID_LAYOUT),"nonfinite viewport rejected");
    check(bounds[0].x == 777,"rejected calls retain output");
    nodes[0].display=probe::Display.GRID; nodes[0].columns=0;
    check(@fault_is(probe::layout(nodes[:3],200,40,bounds[..]),probe::INVALID_LAYOUT),"grid requires columns");
    probe::Node[258] deep;
    probe::Bounds[258] deep_bounds;
    deep[0].parent=uint::max;
    for (uint index=1; index < 258; index++) { deep[index].parent=index-1; }
    deep_bounds[0].x=777;
    check(@fault_is(probe::layout(deep[..],200,40,deep_bounds[..]),probe::INVALID_LAYOUT),"bounded depth rejected before native recursion");
    check(deep_bounds[0].x == 777,"depth rejection is atomic");

    // Exercise the native validator directly as well as the normal C3 frontend.
    raw::Node[2] packets = {{.parent=uint::max,.width=100,.height=40},{.parent=0,.width=20,.height=20}};
    raw::Bounds[2] raw_bounds = {{999,999,999,999},{999,999,999,999}};
    check(raw::layout(&packets[0],2,100,40,&raw_bounds[0],1) != 0,"native short output rejected");
    packets[1].parent=1;
    check(raw::layout(&packets[0],2,100,40,&raw_bounds[0],2) != 0,"native bad parent rejected");
    packets[1].parent=0; packets[1].width=infinity;
    check(raw::layout(&packets[0],2,100,40,&raw_bounds[0],2) != 0,"native nonfinite dimension rejected");
    packets[1].width=20; packets[1].display=99;
    check(raw::layout(&packets[0],2,100,40,&raw_bounds[0],2) != 0,"native invalid display rejected");
    check(raw::layout(null,2,100,40,&raw_bounds[0],2) != 0,"native null input rejected");
    check(raw::layout(&packets[0],2,100,40,null,2) != 0,"native null output rejected");
    check(raw::layout(&packets[0],0,100,40,&raw_bounds[0],2) != 0,"native empty tree rejected");
    check(raw::layout(&packets[0],4097,100,40,&raw_bounds[0],2) != 0,"native capacity bound precedes packet access");
    check(raw_bounds[0].x == 999 && raw_bounds[1].x == 999,"native rejected calls retain output");
    io::printn("V116: exact Taffy 0.15.0 C3 ABI, flex/grid/intrinsic layout and atomic rejection checks passed.");
    probe_measure_checks::run();
}
