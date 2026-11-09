module gpu::raw @private;

// Opaque pointer marker; never allocate, inspect or pass this struct by value.
struct Native { char opaque; }
struct Quad { float x, y, width, height, r, g, b, a; }
struct Input
{
    uint width, height;
    float mouse_x, mouse_y;
    uint pressed, released, down, dirty;
}

extern fn Native* open(char* title, uint width, uint height) @cname("bootstrap_open");
extern fn void close(Native* native) @cname("bootstrap_close");
extern fn int poll(Native* native, int wait, Input* input) @cname("bootstrap_poll");
extern fn int draw(Native* native, Quad* quads, uint count) @cname("bootstrap_draw");
extern fn uint errors(Native* native) @cname("bootstrap_errors");
extern fn ulong ticks() @cname("bootstrap_ticks");

module gpu;
import gpu::raw @public;
import ownership::lease @public;

excuse { INITIALIZATION_FAILED, RENDER_FAILED, INVALID_SCENE }

alias Quad = raw::Quad;
alias Input = raw::Input;
struct Renderer { raw::Native* native; }
alias RendererRegistry = lease::Registry{Renderer};
alias RendererOwner = lease::Owner{Renderer};

fn void Renderer.dispose(&self)
{
    if (self.native) raw::close(self.native);
    self.native = null;
}

fn RendererOwner? open(RendererRegistry* registry, uint width = 960, uint height = 640) @nodiscard
{
    raw::Native* native = raw::open("GPUI C3 | wgpu-native | ESC to close", width, height);
    if (!native) return INITIALIZATION_FAILED~;
    RendererOwner? owner = registry.new({native});
    if (catch err = owner)
    {
        raw::close(native);
        return err~;
    }
    return owner;
}

fn bool? poll(RendererOwner owner, Input* input, bool wait = true) @nodiscard
{
    Renderer renderer = lease::inspect{Renderer}(owner)!;
    return (bool)raw::poll(renderer.native, (int)wait, input);
}

fn bool? draw(RendererOwner owner, Quad[] quads) @nodiscard
{
    if (quads.len > 8192) return INVALID_SCENE~;
    Renderer renderer = lease::inspect{Renderer}(owner)!;
    int result = raw::draw(renderer.native, quads.ptr, (uint)quads.len);
    if (result < 0) return RENDER_FAILED~;
    return result > 0;
}

fn uint? errors(RendererOwner owner) @nodiscard
{
    Renderer renderer = lease::inspect{Renderer}(owner)!;
    return raw::errors(renderer.native);
}

fn ulong ticks() => raw::ticks();
