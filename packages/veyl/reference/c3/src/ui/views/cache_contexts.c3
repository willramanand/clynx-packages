// Rebuild current dispatch-context ownership/indexes, following GPUI Window
// reuse_prepaint/key_dispatch::reuse_subtree. Zed Industries, Apache-2.0,
// f0d896f2c18a543335eb155f729d36b624695591. KeyContext is copied UTF8 value data.
module ui::elements;
import input::context @public;
alias kc=module input::context;
fn kc::KeyContext*? capture_cache_context(State* state,NodeData* node) @private @noinline
{
    if(!node.context_index)return null;
    if(node.context_index>state.candidate_named_contexts.len)return kc::INVALID_CONTEXT~;
    kc::KeyContext* source=&state.candidate_named_contexts[node.context_index-1];
    if(!source.valid())return kc::INVALID_CONTEXT~;
    kc::KeyContext* copy=mem::new(kc::KeyContext);*copy=*source;return copy;
}
fn void? replay_cache_context(Frame frame,Node node,kc::KeyContext* context) @private @noinline
{if(context)frame.named_context(node,context)!;}
