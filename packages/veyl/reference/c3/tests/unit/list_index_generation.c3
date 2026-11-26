// Test-only same-module access to otherwise private exhaustion counters.
module ui::list;
import gpui, std::io, libc;
fn void index_generation_check(bool value, String message) @private
{
    if (!value) { io::eprintfn("LIST INDEX GENERATION CHECK FAILED: %s",message); libc::exit(1); }
}
macro bool @index_generation_fault(#expression) @private
{
    if (catch err=#expression) return err == GENERATION_EXHAUSTED;
    return false;
}
fn void run_index_generation_checks()
{
    gpui::App app; app.init()!!; Registry registry; registry.init(&app)!!; State state=registry.create(2)!!;
    Data* data=access(state)!!; data.serial=ulong::max-1;
    ulong revision=state.revision()!!; ItemId old=state.item(0)!!.id;
    index_generation_check(@index_generation_fault(state.splice(0,0,2)) && state.revision()!! == revision && state.item(0)!!.id.equals(old),
        "Serial overflow rejects an insertion before changing IDs or revision");
    state.splice(0,0,1)!!;
    index_generation_check(state.item(0)!!.id.value == ulong::max && @index_generation_fault(state.reset(1)) &&
        @index_generation_fault(state.splice(0,0,1)),"Last model-local identity is usable exactly once and cannot wrap");
    state.splice(0,1,0)!!; state.reset(0)!!;
    index_generation_check(!state.summary()!!.count && @index_generation_fault(state.reset_with_uniform_height(1,1)),
        "Deletion and empty reset remain available after identity exhaustion");
    data=access(state)!!; data.revision=ulong::max;
    index_generation_check(@index_generation_fault(state.reset(0)) && state.revision()!! == ulong::max && !state.summary()!!.count,
        "Revision exhaustion rejects publication without wrapping");
    state.splice(0,0,0)!!; state.remeasure_items(0,0)!!; state.hint_uniform_height(1)!!;
    state.release()!!; registry.close()!!; app.close()!!;
}
