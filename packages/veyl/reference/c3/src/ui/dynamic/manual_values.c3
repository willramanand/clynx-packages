// Checked manual-root adaptation of pinned GPUI element.rs:575-740,
// f0d896f2c18a543335eb155f729d36b624695591, Zed Industries, Apache-2.0.
// The owner retains a private Tree, not a Window/arena. No global focus-return
// or cached-view parity is implied. Registry/App headers outlive all handles.
module ui::dynamic;
import ui,ui::elements @public,ui::layout,std::math;
alias el=module ui::elements;
alias ly=module ui::layout;
excuse { INVALID_MANUAL_OPTIONS,STALE_MANUAL_LAYOUT,MANUAL_NOT_COMMITTED }
enum ManualPhase : uint { PREPARED,REQUESTED,LAYOUT,PREPAINTED,PAINTED,COMMITTED,FAILED }
struct ManualPoint { float x,y; }
struct ManualOptions { ui::Rect viewport; float scale; }
struct ManualLayoutId { ulong tree,epoch; uint node; }
struct ManualInfo
{
    ManualPhase phase; ManualLayoutId layout; ly::Size size; ui::Rect bounds;
    uint computations; bool busy,has_layout,committed; fault error;
}
// Assignment aliases one mutable lease; no clone/weak or implicit retain.
struct ManualElement { Registry* registry; Owner token; }
struct ManualState @private
{
    el::Tree tree; AnyElement source; el::Frame frame; el::Node root;
    ManualOptions options; ManualLayoutId layout; ly::SpaceSize available;
    ly::Size size; ui::Rect bounds,committed_bounds; ManualPhase phase;
    uint computations; bool has_layout,committed; fault error;
}
fn ManualOptions? ManualOptions.canonical(self)
{
    if (!self.scale) self.scale=1;
    if (!self.viewport.valid() || !math::is_finite(self.scale) || self.scale<=0 || self.scale>8 ||
        math::abs(self.viewport.x)>1000000 || math::abs(self.viewport.y)>1000000 || self.viewport.width>1000000 || self.viewport.height>1000000 ||
        !math::is_finite(self.viewport.x+self.viewport.width) || !math::is_finite(self.viewport.y+self.viewport.height)) return INVALID_MANUAL_OPTIONS~;
    return self;
}
