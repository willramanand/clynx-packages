// Bounded opt-in cached entity views. Selected GPUI view.rs prepaint/paint
// range/dependency reuse, Zed f0d896f2c18a543335eb155f729d36b624695591,
// Apache-2.0. This is not general Window-arena, deferred-root or virtual-list cache parity.
module ui::views;
import input::context @public,ui::elements @public,ui::dynamic @public,gpui @public,ui,gpu,ownership,ownership::lease @public,ui::style,text,image;
alias el=module ui::elements;
alias dynamic=module ui::dynamic;
excuse { CACHE_BUSY,CACHE_ALREADY_BOUND,INVALID_CACHE_STYLE,CACHE_IDENTITY_EXHAUSTED }
const CACHE_NODE_LIMIT=64;
const CACHE_QUAD_LIMIT=512;
const CACHE_PATCH_LIMIT=512;
const CACHE_PATCH_BYTES=16*1024*1024;
enum CacheSkip : uint { NONE,VOLATILE,UNSUPPORTED,NODE_BUDGET,QUAD_BUDGET,PIXEL_BUDGET,ATLAS_FULL,CHANGED_DURING_CAPTURE }
// Cached callbacks must derive output from recorded entity/global reads and
// copied style. Custom phase callbacks are skipped on reuse: they must be pure
// except for drawing/owned phase state. Notify dependency changes explicitly.
// Direct clocks, external mutable state and arbitrary side effects require this
// opt-out. App.now/deferred/task publication also disable retention automatically.
struct CacheOptions { bool volatile_view; }
struct CacheInfo
{
    gpui::EntityId entity; ulong hits,misses,renders,layouts; uint nodes,quads,patch_bytes;
    bool valid,dirty,busy,bound; CacheSkip skip;
}
struct CacheResource @private { CacheData* data; }
alias CacheLeases=lease::Registry{CacheResource};
alias CacheOwner=lease::Owner{CacheResource};
struct CacheRegistry
{
    CacheRegistry* anchor; gpui::App* app; ulong app_identity;
    CacheLeases leases; dynamic::Registry descriptions;
    CacheBuildScope* building; CacheData*[64] entries; uint sink; bool closed,mutating;
}
// Assignment aliases one checked cache lease. Explicit clone creates a new
// independent cache entry via cache_clone(view), not another mutable binding.
// Registry/App/source resource headers outlive checked owners and staged frames.
// The source AnyView is retained explicitly. Font descriptors keep their existing
// borrowed source lifetime; this facade does not retain an unowned font source.
struct CachedView { CacheRegistry* registry; CacheOwner token; }
struct CacheAncestor @private { ui::Rect bounds; float padding; ui::layout::BoxInsets insets; bool clip,scroll_x,scroll_y; float opacity;ui::GlyphTextRenderingMode text_rendering_mode;bool has_text_rendering_mode; }
struct CacheKey @private
{
    ui::Rect bounds,viewport; float scale; el::Path path;
    ui::GlyphRenderContext glyph_context; text::SubpixelSettings glyph_settings; bool glyph_context_enabled;
    CacheAncestor[el::DEPTH] ancestors; uint count;
}
struct CacheRange @private {uint first,last;}
struct CachePiece @private {uint node,start,count;}
struct CachePatch @private { uint x,y,width,height,offset; bool image; uint page; bool coverage; }
struct CachePackets @private
{
    gpu::Quad[] quads; CachePatch[] patches; char[] bytes;
    uint[] patch_for_quad;
}
struct CacheScrollGuard @private
{
    ulong revision;el::ElementId binding;el::ScrollDelta offset,minimum,maximum;ui::Rect viewport;uint children;bool uniform;
}
struct CacheSavedNode @private { el::NodeData value; dynamic::Description* description; input::context::KeyContext* named_context; CacheScrollGuard* scroll; uint parent; }
struct CacheChild @private { CacheRegistry* registry; CacheOwner pin; ulong epoch; }
struct CacheSnapshot @private
{
    CacheKey key; CacheSavedNode[] nodes; el::Namespace[] namespaces;
    CachePackets packets; CachePiece[] pieces; gpui::Dependencies reads; CacheChild[] children;
    el::TextLayoutUse[] text_ranges;
    text::LineLayoutIndex text_index; bool text_bound;
}
struct CacheData @private
{
    CacheRegistry* registry; AnyView view; gpui::EntityId entity;
    CacheSnapshot* snapshot; CacheOptions options;
    ulong epoch,hits,misses,renders,layouts;
    ulong bound_tree; el::Path bound_path;
    uint slot; bool dirty,busy,saturated; CacheSkip skip;
}
struct CacheBuildScope @private
{ CacheBuildScope* previous; el::State* state; uint root; CacheData* data; }
