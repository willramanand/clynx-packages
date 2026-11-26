// TestAppContext / VisualTestContext, pinned GPUI f0d896f2c18a543335eb155f729d36b624695591
// app/test_context.rs (Zed Industries, Apache-2.0). Original bounded C3 harness;
// CPU retained windows only, not VisualTestAppContext's real macOS compositor.
module testing;
import gpui @public,ui,ui::windows @public,ui::views @public,ui::elements @public,gpu,input;
alias windows=module ui::windows;
alias views=module ui::views;
alias el=module ui::elements;
excuse { CONTEXT_CLOSED,CONTEXT_MOVED,CONTEXT_BUSY,WRONG_CONTEXT,CLOCK_CAPACITY,
    INVALID_TIME,TIME_OVERFLOW,CLOCK_REPLACED,STEP_LIMIT,STALE_INSPECTION,ASSERTION_FAILED,INVALID_LIMIT,NO_WINDOWS }
const CLOCK_LIMIT=8;
const MAX_PASSES=1024;
enum AssertionKind { NONE,CONDITION,ACTION,TEXT,FOCUS,BOUNDS,QUAD_COUNT }
struct Failure
{
    AssertionKind kind; ulong expected,actual;
    el::ElementId expected_id,actual_id;
    ui::Rect expected_bounds,actual_bounds;
    char[128] message,expected_text,actual_text;uint message_length,expected_length,actual_length;
}
struct Geometry { el::ElementId id;ui::Rect bounds,layout_bounds,clip; }
struct SceneInfo { ulong epoch;uint quads;usz text_bytes,image_bytes; }
struct Step { ulong now_ms;uint passes,effects,renders,frame_callbacks;uint next_timer_ms; }
struct Status { ulong now_ms,steps,flushes,renders,presentations,events;uint windows;bool busy;fault last_error; }
struct WindowCache @private { windows::WindowId id;ulong epoch;uint count;Geometry[64] nodes; }
struct State @private
{
    gpui::App app;windows::Registry windows;views::Registry views;
    WindowCache[64] cache;
    bool busy;uint clock_slot;ulong identity,steps,flushes,renders,presentations,events;
    fault last_error;Failure failure;
}
struct Context { Context* anchor;State* state;ulong identity;uint thread;bool closed; }
// Checked non-retaining identity. Context storage must outlive this value.
struct Visual { Context* context;ulong identity;windows::AnyWindowHandle window; }
