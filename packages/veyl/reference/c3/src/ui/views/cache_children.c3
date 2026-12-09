// Nested cached view pins accompany flattened physical/layout snapshots.
// GPUI view.rs prepaint_view/paint_view refresh nested views on parent misses;
// source f0d896f2c18a543335eb155f729d36b624695591, Zed, Apache-2.0.
module ui::views;
import gpui @public,ownership,ownership::lease @public;
fn CacheData*? cache_child_data(CacheChild* child) @private
{return cache_access((CachedView){child.registry,child.pin});}
fn bool? cache_children_valid(CacheSnapshot* snapshot) @private
{
    foreach(&child:snapshot.children)
    {
        CacheData* data=cache_child_data(child)!;(void)data.view.validate()!;
        if(data.epoch!=child.epoch || data.dirty || data.saturated || data.busy || data.options.volatile_view)return false;
    }
    return true;
}
// Checked pins keep every visited header/data alive. Bound historical graphs
// conservatively bypass retention instead of creating a retained owner cycle.
fn bool? cache_reaches(CacheData* from,CacheData* target) @private
{
    CacheData*[CACHE_NODE_LIMIT] work,seen;uint pending=1;uint count;work[0]=from;
    while(pending)
    {
        CacheData* current=work[--pending];if(current==target)return true;
        bool duplicate=false;foreach(value:seen[:count])if(value==current)duplicate=true;
        if(duplicate)continue;if(count==CACHE_NODE_LIMIT)return true;seen[count++]=current;
        if(!current.snapshot)continue;
        foreach(&child:current.snapshot.children)
        {
            CacheData* next=cache_child_data(child)!;
            bool known=false;foreach(value:seen[:count])if(value==next)known=true;foreach(value:work[:pending])if(value==next)known=true;
            if(known)continue;if(pending==CACHE_NODE_LIMIT)return true;work[pending++]=next;
        }
    }
    return false;
}

// Called only with independent pins already admitted into this private snapshot.
// No callbacks, allocation or admission remain at the frame publication boundary.
fn bool cache_child_epochs_current(CacheSnapshot* snapshot) @private
{
    if(!snapshot)return true;
    foreach(&child:snapshot.children)
    {
        CacheResource* resource=lease::access{CacheResource}(child.pin)!!;
        if(resource.data.epoch!=child.epoch || resource.data.saturated)return false;
    }
    return true;
}
