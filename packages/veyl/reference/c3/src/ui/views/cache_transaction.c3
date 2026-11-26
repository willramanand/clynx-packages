module ui::elements;
import ui::views @public,ui::dynamic @public,gpui @public;
fn void finish_cache_frames(State* state,bool committed) @private
{
    bool requested=false;
    foreach(&node : state.nodes[:state.node_count])
    {
        CacheRecord* record=&node.cache;
        if(record.data)
        {
            ui::views::CacheData* data=record.data;
            // A flattened hit does not mount child records. A child clear after
            // staging is allowed, but invalidates reuse for the following frame.
            // A late mismatch on a new candidate discards that candidate only;
            // the visual/semantic frame has already committed at this boundary.
            bool child_changed=committed && ((record.pending && !ui::views::cache_child_epochs_current(record.pending)) || (record.hit && !ui::views::cache_child_epochs_current(data.snapshot)));
            bool scroll_changed=committed && ((record.pending && !cache_scrolls_current(state,record.pending)!!) || (record.hit && !cache_scrolls_current(state,data.snapshot)!!));
            if(child_changed || scroll_changed)
            {
                record.changed=true;data.skip=ui::views::CacheSkip.CHANGED_DURING_CAPTURE;
                if(!requested){state.owner.app.invalidate()!!;requested=true;}
            }
            // Custom payload disposal and publication callbacks may invalidate.
            if(committed && record.pending && !record.changed && data.epoch==record.epoch && !data.saturated)
            {
                ui::views::CacheSnapshot* prior=data.snapshot;data.snapshot=record.pending;record.pending=null;
                data.dirty=false;data.skip=ui::views::CacheSkip.NONE;
                bool mutating=data.registry.mutating;data.registry.mutating=true;
                ui::views::drop_cache_snapshot(prior);data.registry.mutating=mutating;
            }
            if(committed){data.bound_tree=state.owner.identity;data.bound_path=node.path;}
            if(committed && record.hit)
            {
                mem::free(data.snapshot.text_ranges);data.snapshot.text_ranges=record.text_ranges;record.text_ranges={};
                data.snapshot.text_index=record.text_index;
            }
            ui::views::drop_cache_snapshot(record.pending);record.pending=null;
            data.busy=false;record.pin.release()!!;record.data=null;
        }
        if(record.description){ui::dynamic::drop_description(record.description);record.description=null;}
        if(!record.replay_borrowed)mem::free(record.replay);
        record.replay={};record.replay_borrowed=false;record.replay_only=false;record.replay_count=0;
        mem::free(record.text_ranges);record.text_ranges={};
    }
}
