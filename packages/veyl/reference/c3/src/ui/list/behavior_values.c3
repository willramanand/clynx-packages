// Selected ListState remeasurement/focus metadata follows pinned elements/list.rs,
// Zed f0d896f2c18a543335eb155f729d36b624695591, Apache-2.0.
module ui::list;
import gpui @public;
enum AnchorMode { ABSOLUTE, PROPORTIONAL }
struct RowBehavior @private
{
    gpui::WeakFocusHandle focus;
    ulong remeasure_revision;
    AnchorMode anchor;
}
