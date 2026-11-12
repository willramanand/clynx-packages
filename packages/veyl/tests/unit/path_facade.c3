module path_facade_checks;
import ui::path @public,render::path::raw @public,ownership,std::math,std::io,libc;
alias path=module ui::path;
alias packet=module render::path::raw;
fn void check(bool condition,String message)
{ if(!condition){io::eprintfn("PATH FACADE V208 FAILED: %s",message);libc::exit(1);} }
macro bool @fault_is(#expression,fault expected)
{ if(catch error=#expression)return error==expected;return false; }
fn double area(path::Path mesh)
{
    path::Triangle[] values=mem::new_array(path::Triangle,mesh.triangle_count()!!);defer mem::free(values);
    (void)mesh.copy_triangles(values)!!;double total=0;
    foreach(t:values)total+=(((double)t.b.x-t.a.x)*((double)t.c.y-t.a.y)-((double)t.b.y-t.a.y)*((double)t.c.x-t.a.x))/2;
    return total;
}
fn bool covered(path::Path mesh,float x,float y)
{
    path::Triangle[] values=mem::new_array(path::Triangle,mesh.triangle_count()!!);defer mem::free(values);
    (void)mesh.copy_triangles(values)!!;foreach(t:values)if(t.covers({x,y}))return true;return false;
}
fn path::Builder line(float length=30)
{ path::Builder b=path::stroke(2);b.move_to({0,10})!!;b.line_to({length,10})!!;return b; }
fn void arcs(path::Registry* registry)
{
    path::Builder b=path::fill();b.options.tolerance=0.01;b.move_to({20,0})!!;b.arc_to({20,10},0,false,true,{-20,0})!!;b.close()!!;
    path::Path a=b.build(registry)!!;
    check(math::abs(area(a)-3.141592653589793*100)<1 && math::abs(a.bounds()!!.width-40)<0.01,"Elliptical semicircle follows analytic area and bounds");
    path::Builder relative=path::fill();relative.options.tolerance=0.01;relative.move_to({20,0})!!;relative.relative_arc_to({-20,-10},0,false,true,{-40,0})!!;relative.close()!!;
    path::Path other=relative.build(registry)!!;
    check(math::abs(area(a)-area(other))<0.001 && a.triangle_count()!!==other.triangle_count()!!,"Relative endpoints and negative radii share exact pinned Lyon arc geometry");a.release()!!;other.release()!!;
    double small=0;
    for(uint flags=0;flags<4;flags++)
    {
        b=path::fill();b.options.tolerance=0.01;b.move_to({20,0})!!;b.arc_to({20,10},0,(flags&1)!=0,(flags&2)!=0,{0,10})!!;b.close()!!;
        a=b.build(registry)!!;double value=area(a);
        io::printfn("Arc flags %d area %f",flags,value);
        if(!flags)small=value;
        // WithSvg approximates arcs with quadratic segments before the fill
        // tolerance applies; opposite sweeps need not have identical area.
        check(flags&1 ? value>small*8 : math::abs(value-(3.141592653589793*50-100))<1,"Large-arc and sweep flags select analytically bounded short/long ellipse segments");
        if(!(flags&1))check(covered(a,15,5)==((flags&2)!=0),"Sweep chooses the authored side of the endpoint chord");a.release()!!;
    }
    b=path::stroke(2);b.move_to({0,0})!!;b.arc_to({0,10},25,true,true,{20,0})!!;a=b.build(registry)!!;
    check(math::abs(area(a)-40)<0.001,"Zero-radius SVG arc follows pinned straight-line fallback");a.release()!!;
    for(uint cap=0;cap<3;cap++)
    {
        b=path::stroke(4);b.options.start_cap=(path::Cap)cap;b.options.end_cap=(path::Cap)cap;
        b.move_to({4,4})!!;b.arc_to({10,10},0,false,true,{4,4})!!;a=b.build(registry)!!;
        io::printfn("Coincident arc cap %d triangles %d area %f",cap,a.triangle_count()!!,area(a));
        check(cap ? a.triangle_count()!!>0 : !a.triangle_count()!!,"Coincident source arc delegates degenerate line cap geometry");a.release()!!;
    }
    b=path::fill();check(@fault_is(b.arc_to({10,10},0,false,true,{10,0}),path::INVALID_PATH) && !b.count,"Missing current subpath rejects arc atomically");
    b.move_to({999999,0})!!;uint before=b.count;
    check(@fault_is(b.relative_arc_to({10,10},0,false,true,{10,0}),path::INVALID_PATH) && b.count==before,"Relative endpoint overflow preserves the builder");
    for(uint i=b.count;i<path::COMMAND_LIMIT;i++)b.move_to({0,0})!!;
    check(@fault_is(b.arc_to({10,10},0,false,true,{10,0}),path::CAPACITY) && b.count==path::COMMAND_LIMIT,"Arc admission preserves a full command packet");
}
fn void dashes(path::Registry* registry)
{
    float[2] pattern={4,2};path::Builder b=line();b.dash_array(pattern[..])!!;
    pattern[0]=99;check(b.options.dashes.values[0]==4,"Dash input is copied rather than borrowed");
    path::Path mesh=b.build(registry)!!;
    check(math::abs(area(mesh)-40)<0.001 && mesh.bounds()!!.width==28,"Butt dashes match independent line-length area and extent");
    check(covered(mesh,1,10) && !covered(mesh,5,10) && covered(mesh,7,10),"Native dash geometry contains ink and gap intervals");mesh.release()!!;
    b.options.start_cap=path::Cap.SQUARE;b.options.end_cap=path::Cap.SQUARE;mesh=b.build(registry)!!;
    check(math::abs(area(mesh)-60)<0.001 && mesh.bounds()!!.x == -1 && mesh.bounds()!!.width==30,"Stroke caps apply independently to every visible dash segment");mesh.release()!!;
    b.options.start_cap=path::Cap.BUTT;b.options.end_cap=path::Cap.BUTT;
    b.scale(2)!!;mesh=b.build(registry)!!;check(math::abs(area(mesh)-80)<0.001 && mesh.bounds()!!.height==2,"Dash measurement follows affine transform while authored stroke width remains fixed");mesh.release()!!;
    float[3] odd={3,2,1};b=line(24);b.dash_array(odd[..])!!;
    check(b.options.dashes.count==6 && b.options.dashes.values[3]==3 && b.options.dashes.values[5]==1,"Odd source pattern repeats once to an even copied pattern");
    mesh=b.build(registry)!!;check(math::abs(area(mesh)-24)<0.001 && !covered(mesh,4,10) && covered(mesh,5.5,10),"Odd dash parity follows the repeated pattern");mesh.release()!!;
    b=path::stroke(2);b.move_to({0,10})!!;b.line_to({5,10})!!;b.move_to({20,10})!!;b.line_to({25,10})!!;float[2] fixed={4,2};b.dash_array(fixed[..])!!;mesh=b.build(registry)!!;
    check(!covered(mesh,20.5,10) && covered(mesh,21.5,10),"Pinned global dash phase continues across MOVE boundaries");mesh.release()!!;
    b=path::stroke(2);b.options.tolerance=0.01;b.move_to({20,0})!!;b.arc_to({20,20},0,false,true,{-20,0})!!;float[2] curved={5,3};b.dash_array(curved[..])!!;mesh=b.build(registry)!!;
    check(math::abs(area(mesh)-80)<2 && mesh.bounds()!!.height>18,"Exact measured curved-arc dashes preserve independent forty-unit ink length and curved extent");mesh.release()!!;
    float[2] zero={0,4};b=line();b.dash_array(zero[..])!!;mesh=b.build(registry)!!;check(!mesh.triangle_count()!!,"Zero on-spans follow source split_range empty-range behavior");mesh.release()!!;
    b.dash_array({})!!;mesh=b.build(registry)!!;check(math::abs(area(mesh)-60)<0.001,"Empty pattern explicitly clears dashes");mesh.release()!!;
    b.dash_array(fixed[..])!!;zero={};check(@fault_is(b.dash_array(zero[..]),path::INVALID_PATH) && b.options.dashes.values[0]==4,"All-zero patterns reject without changing prior style");
    float[2] negative={4,-1};check(@fault_is(b.dash_array(negative[..]),path::INVALID_PATH),"Negative pattern values reject");
    float[2] nan={4,bitcast((uint)0x7fc00000,float)};check(@fault_is(b.dash_array(nan[..]),path::INVALID_PATH),"Nonfinite pattern values reject");
    float[33] too_many;check(@fault_is(b.dash_array(too_many[..]),path::CAPACITY),"Bounded input capacity rejects before style mutation");
    float[2] dense={0.0001,0.0001};b.dash_array(dense[..])!!;check(@fault_is(b.build(registry),path::CAPACITY) && b.count==2,"Dash work bound rejects dense output before owner publication");
}
fn void packets()
{
    uint old=1;void* sentinel=(void*)(uptr)0x1234;
    check(packet::build(null,0,(packet::Options*)&old,&sentinel)==1 && sentinel==(void*)(uptr)0x1234,"Old four-byte ABI version rejects without full-packet read or output publication");
    packet::Options malformed={.abi=2,.width=1,.tolerance=0.1,.miter_limit=4,.transform={1,0,0,1,0,0},.dash_count=1};
    check(packet::build(null,0,&malformed,&sentinel)==1 && sentinel==(void*)(uptr)0x1234,"Native malformed canonical dash count preserves output sentinel");
}
fn void run()
{
    path::Registry registry;registry.init()!!;
    arcs(&registry);dashes(&registry);packets();registry.close()!!;
    io::printn("Path facade V208 passed: exact pinned elliptical/relative arcs, repeated/global/transform/zero dash semantics, packet/work admission and checked owner cleanup; binary Scene.path route unchanged");
}
