// Borrowed typed C3 context is hidden behind a synchronous private ABI trampoline.
module probe::measured <ContextType>;
import probe @public;
import probe::raw @public;
import ui::layout;
alias ly=module ui::layout;
alias MeasureFn = fn ly::Size?(ContextType* context, ly::Measurement request);
struct Invocation @private { ContextType* context; MeasureFn measure; fault error; uint count; }

fn void? deliver(Invocation* invocation, raw::Measurement* packet, raw::MeasuredSize* output) @private
{
    if (packet.node >= invocation.count || packet.known_mask > 3 || packet.width_kind > 2 || packet.height_kind > 2) return ly::INVALID_CONSTRAINT~;
    ly::Measurement request = {.node=packet.node,
        .known={{(packet.known_mask & 1) != 0,packet.known_width},{(packet.known_mask & 2) != 0,packet.known_height}},
        .available={{(ly::SpaceKind)packet.width_kind,packet.available_width},{(ly::SpaceKind)packet.height_kind,packet.available_height}}};
    request.validate()!;
    ly::Size result=invocation.measure(invocation.context,request)!;
    result.validate()!;
    *output={result.width,result.height};
}
fn int invoke(raw::Measurement* input, raw::MeasuredSize* output, void* context) @private
{
    Invocation* invocation=context;
    if (invocation.error) return 1;
    if (catch err=deliver(invocation,input,output)) { invocation.error=err; return 1; }
    return 0;
}
fn void? layout(probe::Node[] nodes, ly::SpaceSize available, ContextType* context, MeasureFn measure, probe::Bounds[] output)
{
    available.validate()!;
    if (!context || !measure) return probe::INVALID_LAYOUT~;
    probe::Scratch* scratch=probe::stage(nodes,output.len)!;
    defer mem::free(scratch);
    raw::Space space={(uint)available.width.kind,(uint)available.height.kind,available.width.pixels,available.height.pixels};
    Invocation invocation={context,measure,{},(uint)nodes.len};
    int code=raw::measured(&scratch.packets[0],(uint)nodes.len,&space,&invoke,&invocation,&scratch.results[0],(uint)nodes.len);
    if (invocation.error) return invocation.error~;
    if (code) return probe::NATIVE_LAYOUT_FAILED~;
    probe::publish(scratch,nodes.len,output);
}
