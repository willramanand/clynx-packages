module probe_measure_checks;
import probe, ui::layout, std::math, std::io, libc;
import probe::measured @public;
import probe::raw @public;
alias ly=module ui::layout;
struct Context { uint calls; uint min_seen; uint max_seen; uint known_seen; uint last_node; uint failure; uint fail_node; uint failed_at; }
alias measured=module probe::measured;
alias Invocation=measured::Invocation{Context};
excuse { MEASURE_FAILED }
fn void check(bool value, String message)
{
    if (!value) { io::eprintfn("TAFFY MEASUREMENT CHECK FAILED: %s",message); libc::exit(1); }
}
fn void near(float actual, float expected, String message) { check(math::abs(actual-expected) < 0.001f,message); }
macro bool @fault_is(#expression, fault expected)
{
    if (catch err=#expression) return err == expected;
    return false;
}
fn ly::Size? measure(Context* context, ly::Measurement input)
{
    input.validate()!;
    context.calls++;
    context.last_node=input.node;
    if (input.available.width.kind == ly::SpaceKind.MIN_CONTENT) context.min_seen++;
    if (input.available.width.kind == ly::SpaceKind.MAX_CONTENT) context.max_seen++;
    if (input.known.width.known) context.known_seen++;
    if (context.failure == 1) return MEASURE_FAILED~;
    if (context.failure == 2) return {bitcast(0x7fc00000U,float),10};
    if (context.failure == 3 && input.node == context.fail_node) { context.failed_at=context.calls; return MEASURE_FAILED~; }
    float width=200;
    if (input.known.width.known) { width=input.known.width.pixels; }
    else if (input.available.width.kind == ly::SpaceKind.MIN_CONTENT) { width=20; }
    else if (input.available.width.kind == ly::SpaceKind.DEFINITE) { width=math::min(width,input.available.width.pixels); }
    float height=width > 0 ? math::ceil(200.0f/width)*10 : 0;
    if (input.known.height.known) height=input.known.height.pixels;
    return {width,height};
}
fn int raw_invalid(raw::Measurement* input, raw::MeasuredSize* output, void* context)
{
    Context* state=context; state.calls++;
    *output={bitcast(0x7f800000U,float),10};
    return 0; // Native validation must reject an otherwise successful bad result.
}
fn void run()
{
    probe::Node[2] nodes={{.parent=uint::max},{.parent=0}};
    probe::Bounds[3] output;
    Context context;
    measured::layout{Context}(nodes[:1],{ly::max_content(),ly::max_content()},&context,&measure,output[..])!!;
    near(output[0].width,200,"max-content width from C3 callback");
    near(output[0].height,10,"unwrapped callback height");
    check(context.calls > 0 && context.max_seen > 0,"maximum-content constraint delivered");
    measured::layout{Context}(nodes[:1],{ly::min_content(),ly::max_content()},&context,&measure,output[..])!!;
    near(output[0].width,20,"min-content width from C3 callback");
    near(output[0].height,100,"wrapped callback height");
    check(context.min_seen > 0,"minimum-content constraint delivered");
    measured::layout{Context}(nodes[:1],{ly::definite(50),ly::max_content()},&context,&measure,output[..])!!;
    near(output[0].width,50,"definite width constrains C3 wrapping");
    near(output[0].height,40,"definite wrapping height");

    nodes[0].width=probe::px(200);
    nodes[1].width=probe::px(80);
    context={};
    measured::layout{Context}(nodes[..],{ly::definite(200),ly::max_content()},&context,&measure,output[..])!!;
    near(output[1].width,80,"known child width preserved");
    near(output[1].height,30,"known width drives wrapped height");
    near(output[0].height,30,"measured child height propagates to parent");
    check(context.known_seen > 0 && context.last_node == 1,"known dimensions and copied leaf index delivered");
    output[2].x=888;
    context.failure=1; context.calls=0;
    output[0].x=777; output[1].x=777;
    check(@fault_is(measured::layout{Context}(nodes[..],{ly::definite(200),ly::max_content()},&context,&measure,output[..]),MEASURE_FAILED),"original C3 callback fault preserved");
    check(context.calls == 1 && output[0].x == 777 && output[1].x == 777,"first fault stops callbacks and geometry publication");
    context.failure=2; context.calls=0;
    check(@fault_is(measured::layout{Context}(nodes[..],{ly::definite(200),ly::max_content()},&context,&measure,output[..]),ly::INVALID_MEASUREMENT),"nonfinite C3 callback result rejected");
    check(context.calls == 1 && output[0].x == 777,"invalid result suppresses later callbacks and output");
    context={};
    measured::layout{Context}(nodes[..],{ly::definite(200),ly::max_content()},&context,&measure,output[..])!!;
    near(output[0].height,30,"fresh call recovers after callback failure");
    check(output[2].x == 888,"extra measured output capacity untouched");
    uint before=context.calls;
    check(@fault_is(measured::layout{Context}(nodes[..],{ly::definite(bitcast(0x7fc00000U,float)),ly::max_content()},&context,&measure,output[..]),ly::INVALID_CONSTRAINT),"nonfinite available space rejected before callback");
    check(@fault_is(measured::layout{Context}(nodes[..],{ly::definite(200),ly::max_content()},null,&measure,output[..]),probe::INVALID_LAYOUT),"missing typed context rejected");
    check(context.calls == before,"invalid admissions do not invoke user callback");

    raw::Node[1] packets={{.parent=uint::max,.width=-1,.height=-1}};
    raw::Bounds[1] native_output={{999,999,999,999}};
    raw::Space space={2,2,0,0}; context={};
    check(raw::measured(&packets[0],1,&space,&raw_invalid,&context,&native_output[0],1) != 0,"native layer rejects nonfinite successful callback result");
    check(context.calls == 1 && native_output[0].x == 999,"native bad result stops callback and preserves output");
    space.width_kind=99; context={};
    check(raw::measured(&packets[0],1,&space,&raw_invalid,&context,&native_output[0],1) != 0 && context.calls == 0,"native bad constraint rejected before callback");

    // Malformed native requests must fault before checked C3 enum conversion.
    Invocation invocation={&context,&measure,{},1};
    raw::Measurement bad_request={.width_kind=99};
    raw::MeasuredSize measured_size={777,777};
    check(measured::invoke{Context}(&bad_request,&measured_size,&invocation) != 0 && invocation.error == ly::INVALID_CONSTRAINT && context.calls == 0,"trampoline rejects forged native enum without checked cast panic");
    check(measured_size.width == 777,"trampoline rejects before output mutation");

    probe::Node[3] branches={{.parent=uint::max,.width=probe::px(200)},
        {.parent=0,.width=probe::px(80)},{.parent=0,.width=probe::px(40)}};
    probe::Bounds[3] staged={{777,777,777,777},{777,777,777,777},{777,777,777,777}};
    context={.failure=3,.fail_node=2};
    check(@fault_is(measured::layout{Context}(branches[..],{ly::definite(200),ly::max_content()},&context,&measure,staged[..]),MEASURE_FAILED),"later leaf callback fault preserved");
    check(context.calls > 1 && context.failed_at == context.calls,"failure after earlier successful measurements suppresses later callbacks");
    check(staged[0].x == 777 && staged[1].x == 777 && staged[2].x == 777,"late measurement failure preserves complete output tree");
    io::printn("V117: Taffy dynamic C3 measurement, known/min/max constraints, original fault propagation and atomic output checks passed.");
}
