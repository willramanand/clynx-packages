module demo;
import gpu, ui, ownership::lease, checks, std::io;

struct Counter { uint clicks; ui::Action armed; }
alias CounterRegistry = lease::Registry{Counter};
alias Entity = lease::Owner{Counter};
const INCREMENT = (ui::Action)1;
const RESET = (ui::Action)2;

fn void? render(ui::Scene* scene, Counter state, gpu::Input input)
{
    scene.reset();
    ui::Color white = ui::rgb(0xe9eef8);
    ui::Color muted = ui::rgb(0x93a4bd);
    float panel_width = (float)input.width - 80;
    if (panel_width < 260) panel_width = 260;
    ui::Column column = { 64, 76, panel_width - 48, 22 };
    scene.quad({40, 40, panel_width, 490}, ui::rgb(0x152037))!;
    scene.text("GPUI C3", 64, 64, 4, white)!;
    scene.text("NATIVE UI EXPERIMENT", 64, 112, 2, muted)!;
    column.y = 164;
    ui::Rect counter = column.next(82);
    scene.add(ui::div(counter).bg(ui::rgb(0x1c2b46)))!;
    scene.text("CLICKS", counter.x + 20, counter.y + 17, 2, muted)!;
    char[32] digits;
    scene.text((String)io::bprintf(&digits, "%d", state.clicks)!, counter.x + 20, counter.y + 43, 3, white)!;
    ui::Rect increment = column.next(62);
    bool hover = increment.contains(input.mouse_x, input.mouse_y);
    ui::Color accent = ui::rgb(hover ? (input.down ? 0x35748c : 0x53b4c5) : 0x419bad);
    scene.add(ui::div(increment).bg(accent).on_click(INCREMENT))!;
    scene.text("+ INCREMENT", increment.x + 20, increment.y + 22, 2, white)!;
    ui::Rect reset = column.next(54);
    scene.add(ui::div(reset).bg(ui::rgb(0x293b58)).on_click(RESET))!;
    scene.text("RESET", reset.x + 20, reset.y + 19, 2, white)!;
    scene.text("C3 STATE - LAYOUT - EVENTS", 64, 436, 2, muted)!;
    scene.text("WGPU NATIVE - GPU QUADS", 64, 462, 2, muted)!;
    scene.text("BITMAP TEXT PROTOTYPE - ESC TO CLOSE", 40, 560, 1, muted)!;
}

fn void? run(bool smoke)
{
    gpu::RendererRegistry renderers;
    gpu::RendererOwner renderer = gpu::open(&renderers)!;
    defer renderer.release()!!;
    CounterRegistry entities;
    Entity counter = entities.new({})!;
    defer counter.release()!!;
    ui::Scene* scene = mem::new(ui::Scene);
    defer mem::free(scene);
    gpu::Input input;
    uint frames = 0;
    ulong start = gpu::ticks();
    while (gpu::poll(renderer, &input, !smoke)!)
    {
        if (smoke && gpu::ticks() - start >= 10000) return TIMEOUT~;
        Counter state = counter.read()!;
        if (input.pressed) state.armed = scene.hit(input.mouse_x, input.mouse_y);
        if (input.released)
        {
            ui::Action action = scene.hit(input.mouse_x, input.mouse_y);
            if (action == state.armed)
            {
                if (action == INCREMENT) state.clicks++;
                if (action == RESET) state.clicks = 0;
                if (action) io::printfn("Click state: %d", state.clicks);
            }
            state.armed = (ui::Action)0;
        }
        counter.write(state)!;
        if (input.dirty || smoke)
        {
            @pool()
            {
                render(scene, state, input)!;
                if (gpu::draw(renderer, scene.paint())!) frames++;
            };
        }
        if (smoke && frames >= 3) break;
    }
    uint errors = gpu::errors(renderer)!;
    io::printfn("Rendered frames: %d; GPU errors: %d", frames, errors);
    if (errors || (smoke && frames < 3)) return gpu::RENDER_FAILED~;
}

fn int main(String[] args)
{
    if (args.len > 1 && args[1] == "--check") { checks::run(); return 0; }
    bool smoke = args.len > 1 && args[1] == "--smoke";
    if (args.len > 1 && !smoke)
    {
        io::printn("Usage: gpui-c3 [--check|--smoke]");
        return 2;
    }
    if (catch err = run(smoke))
    {
        io::eprintfn("Demo failed: %s", err);
        return 1;
    }
    return 0;
}
