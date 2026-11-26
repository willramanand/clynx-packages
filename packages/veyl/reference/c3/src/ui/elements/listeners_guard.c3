// Private main-thread reentry guard for generic listener dispatch/owner cleanup.
// No native ABI or retained Tree ownership is introduced by this directory.
module ui::elements;
import gpui;
tlocal Tree*[64] listener_busy_trees @private;
fn bool listener_tree_busy(Tree* tree) @private
{
    if(!tree)return false;
    foreach(value:listener_busy_trees)if(value==tree)return true;
    return false;
}
fn uint? enter_listener_tree(Tree* tree) @private
{
    if(listener_tree_busy(tree))return FRAME_BUSY~;
    foreach(index,value:listener_busy_trees)if(!value){listener_busy_trees[index]=tree;return (uint)index;}
    return gpui::CAPACITY~;
}
fn void leave_listener_tree(uint slot) @private {listener_busy_trees[slot]=null;}
