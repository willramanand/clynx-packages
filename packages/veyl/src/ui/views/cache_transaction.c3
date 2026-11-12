module ui::elements;
import ui::views @public,ui::dynamic @public,gpui @public;
fn void finish_cache_frames(State* state,bool committed) @private
{
    foreach(&node : state.nodes[:state.node_count])
    {
        CacheRecord* record=&node.cache;
        if(record.data)
        {
            ui::views::CacheData* data=record.data;
            // Custom payload disposal and publication callbacks may invalidate.
            if(committed && record.pending && !record.changed && data.epoch==record.epoch && !data.saturated)
            {
                ui::views::CacheSnapshot* prior=data.snapshot;data.snapshot=record.pending;record.pending=null;
                data.dirty=false;data.skip=ui::views::CacheSkip.NONE;
                bool mutating=data.registry.mutating;data.registry.mutating=true;
                ui::views::drop_cache_snapshot(prior);data.registry.mutating=mutating;
            }
            if(committed){data.bound_tree=state.owner.identity;data.bound_path=node.path;}
            ui::views::drop_cache_snapshot(record.pending);record.pending=null;
            data.busy=false;record.pin.release()!!;record.data=null;
        }
        if(record.description){ui::dynamic::drop_description(record.description);record.description=null;}
        mem::free(record.replay);record.replay={};
    }
}
