module demo;
import gpu, ui, gpui, gpui::entity, gpui::observation, checks, std::io;

struct Counter { uint clicks; }
struct Metrics { uint notifications, last_clicks; }
alias CounterStore = entity::Store{Counter};
alias CounterEntity = entity::Entity{Counter};
alias CounterContext = entity::Context{Counter};
alias MetricsStore = entity::Store{Metrics};
alias MetricsEntity = entity::Entity{Metrics};
alias MetricsContext = entity::Context{Metrics};
const INCREMENT = (ui::Action)1;
const RESET = (ui::Action)2;

fn void? counter_changed(entity::WeakEntity{Counter} subject, MetricsContext context)
{
    Counter state = subject.read(context.app()!)!;
    Metrics metrics = context.read()!;
    metrics.notifications++;
    metrics.last_clicks = state.clicks;
    context.set(metrics)!;
}

fn void? render(ui::Scene* scene, Counter state, Metrics metrics, gpu::Input input)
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
    char[64] digits;
    scene.text((String)io::bprintf(&digits, "%d", state.clicks)!, counter.x + 20, counter.y + 43, 3, white)!;
    ui::Rect increment = column.next(62);
    bool hover = increment.contains(input.mouse_x, input.mouse_y);
    ui::Color accent = ui::rgb(hover ? (input.down ? 0x35748c : 0x53b4c5) : 0x419bad);
    scene.add(ui::div(increment).bg(accent).on_click(INCREMENT))!;
    scene.text("+ INCREMENT", increment.x + 20, increment.y + 22, 2, white)!;
    ui::Rect reset = column.next(54);
    scene.add(ui::div(reset).bg(ui::rgb(0x293b58)).on_click(RESET))!;
    scene.text("RESET", reset.x + 20, reset.y + 19, 2, white)!;
    scene.text("WEAK OBSERVER NOTIFICATIONS", 64, 436, 2, muted)!;
    scene.text((String)io::bprintf(&digits, "%d - LAST CLICKS %d", metrics.notifications, metrics.last_clicks)!, 64, 462, 2, white)!;
    scene.text("CHECKED CONTEXT - DEFERRED NOTIFY", 64, 500, 1, muted)!;
    scene.text("BITMAP TEXT PROTOTYPE - ESC TO CLOSE", 40, 560, 1, muted)!;
}

fn void? run(bool smoke)
{
    gpu::RendererRegistry renderers;
    gpu::RendererOwner renderer = gpu::open(&renderers)!;
    defer renderer.release()!!;
    gpui::App app;
    app.init()!;
    defer app.close()!!;
    CounterStore entities;
    entities.init(&app)!;
    defer entities.close()!!;
    CounterEntity counter = entities.new({})!;
    defer counter.release()!!;
    MetricsStore metric_store;
    metric_store.init(&app)!;
    defer metric_store.close()!!;
    MetricsEntity metrics = metric_store.new({})!;
    defer metrics.release()!!;
    gpui::Subscription subscription = observation::observe{Counter, Metrics}(&app, counter, metrics, &counter_changed)!;
    defer subscription.cancel()!!;
    ui::Scene* scene = mem::new(ui::Scene);
    defer mem::free(scene);
    gpu::Input input;
    uint frames = 0;
    ui::Action armed = (ui::Action)0;
    ulong start = gpu::ticks();
    while (gpu::poll(renderer, &input, !smoke && !app.needs_work()!)!)
    {
        if (smoke && gpu::ticks() - start >= 10000) return TIMEOUT~;
        if (input.dirty) app.invalidate()!;
        if (input.pressed) armed = scene.hit(input.mouse_x, input.mouse_y);
        if (input.released)
        {
            ui::Action action = scene.hit(input.mouse_x, input.mouse_y);
            if (action && action == armed)
            {
                counter.@update(&app; CounterContext context)
                {
                    Counter state = context.read()!;
                    if (action == INCREMENT) state.clicks++;
                    if (action == RESET) state.clicks = 0;
                    context.set(state)!;
                    io::printfn("Click state: %d", state.clicks);
                }!;
            }
            armed = (ui::Action)0;
        }
        (void)app.flush()!;
        if (app.take_redraw()! || smoke)
        {
            @pool()
            {
                render(scene, counter.read(&app)!, metrics.read(&app)!, input)!;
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
