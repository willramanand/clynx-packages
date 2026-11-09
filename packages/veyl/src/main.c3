module demo;
import gpu, ui, ui::elements, gpui, gpui::entity, gpui::observation, checks, std::io;
alias el = module ui::elements;

struct Counter { uint clicks, selected; bool reversed; }
struct Metrics { uint notifications, last_clicks; }
alias CounterStore = entity::Store{Counter};
alias CounterEntity = entity::Entity{Counter};
alias CounterContext = entity::Context{Counter};
alias MetricsStore = entity::Store{Metrics};
alias MetricsEntity = entity::Entity{Metrics};
alias MetricsContext = entity::Context{Metrics};
const INCREMENT = (ui::Action)1;
const RESET = (ui::Action)2;
const SWAP = (ui::Action)3;
const ROOT = (el::Key)1;
const INCREMENT_KEY = (el::Key)20;
const RESET_KEY = (el::Key)21;
const ROW_BASE = (ui::Action)100;

fn void? counter_changed(entity::WeakEntity{Counter} subject, MetricsContext context)
{
    Counter state = subject.read(context.app()!)!;
    Metrics metrics = context.read()!;
    metrics.notifications++;
    metrics.last_clicks = state.clicks;
    context.set(metrics)!;
}

fn ulong local_count(el::Tree* tree, el::Key key)
{
    el::Key[2] path = {ROOT, key};
    if (try id = tree.find(path[..])) return tree.activations(id)!!;
    return 0;
}

fn void? button(el::Frame frame, el::Node parent, el::Key key, ui::Action action, String label, float height, uint color)
{
    (void)frame.add(parent, el::box(key, height).inset(20)
        .bg(ui::rgb(color)).hover_bg(ui::rgb(0x53b4c5)).pressed_bg(ui::rgb(0x35748c))
        .on_click(action).label(label, 2, ui::rgb(0xe9eef8)))!;
}

fn void? render(el::Tree* tree, Counter state, Metrics metrics, gpu::Input input)
{
    ui::Color white = ui::rgb(0xe9eef8);
    ui::Color muted = ui::rgb(0x93a4bd);
    float panel_width = (float)input.width - 80;
    if (panel_width < 260) panel_width = 260;
    char[64] digits;
    ulong increments = local_count(tree, INCREMENT_KEY);
    ulong resets = local_count(tree, RESET_KEY);
    float panel_height = (float)input.height - 80;
    if (panel_height < 160) panel_height = 160;
    tree.@frame({40, 40, panel_width, panel_height}, el::box(ROOT, 0).column(24, 14).scroll_y().bg(ui::rgb(0x152037)); el::Frame frame)
    {
        el::Node root = frame.root()!;
        (void)frame.add(root, el::box((el::Key)2, 28).label("GPUI C3", 4, white))!;
        (void)frame.add(root, el::box((el::Key)3, 14).label("CLIPPED CONTAINERS - NESTED SCROLL", 2, muted))!;
        el::Node counter = frame.add(root, el::box((el::Key)4, 72).column(12, 8).bg(ui::rgb(0x1c2b46)))!;
        (void)frame.add(counter, el::box((el::Key)1, 14).label("CLICKS", 2, muted))!;
        (void)frame.add(counter, el::box((el::Key)2, 21).label((String)io::bprintf(&digits, "%d", state.clicks)!, 3, white))!;
        if (state.reversed) button(frame, root, RESET_KEY, RESET, (String)io::bprintf(&digits, "RESET - %d", resets)!, 42, 0x293b58)!;
        button(frame, root, INCREMENT_KEY, INCREMENT, (String)io::bprintf(&digits, "+ INCREMENT - %d", increments)!, 50, 0x419bad)!;
        if (!state.reversed) button(frame, root, RESET_KEY, RESET, (String)io::bprintf(&digits, "RESET - %d", resets)!, 42, 0x293b58)!;
        button(frame, root, (el::Key)22, SWAP, "SWAP BUTTON ORDER", 38, 0x293b58)!;
        (void)frame.add(root, el::box((el::Key)5, 14).label("WEAK OBSERVER NOTIFICATIONS", 2, muted))!;
        (void)frame.add(root, el::box((el::Key)6, 14).label((String)io::bprintf(&digits, "%d - LAST CLICKS %d", metrics.notifications, metrics.last_clicks)!, 2, white))!;
        (void)frame.add(root, el::box((el::Key)7, 7).label("WHEEL OVER ROWS - THEN OVER PANEL TO SCROLL OUTER", 1, muted))!;
        (void)frame.add(root, el::box((el::Key)9, 14).label((String)io::bprintf(&digits, "SELECTED ROW %d", state.selected)!, 2, white))!;
        el::Node list = frame.add(root, el::box((el::Key)30, 130).column(8, 6).scroll_y().bg(ui::rgb(0x1c2b46)))!;
        for (uint i = 0; i < 12; i++)
        {
            button(frame, list, (el::Key)(i + 1), (ui::Action)((uint)ROW_BASE + i),
                (String)io::bprintf(&digits, "ROW %d - SELECT", i + 1)!, 30, i % 2 ? 0x293b58 : 0x334d6b)!;
        }
        (void)frame.add(root, el::box((el::Key)8, 7).label("BITMAP TEXT PROTOTYPE - ESC TO CLOSE", 1, muted))!;
        frame.finish()!;
    }!;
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
    el::Tree tree;
    tree.init(&app)!;
    defer tree.close()!!;
    gpu::Input input;
    uint frames = 0;
    ulong start = gpu::ticks();
    while (gpu::poll(renderer, &input, !smoke && !app.needs_work()!)!)
    {
        if (smoke && gpu::ticks() - start >= 10000) return TIMEOUT~;
        if (input.dirty) app.invalidate()!;
        if (input.wheel_delta)
        {
            el::ScrollResult scroll = tree.scroll(input.wheel_x, input.wheel_y, -input.wheel_delta * 48)!;
            io::printfn("Scroll pixels: %f; residual: %f", scroll.consumed, scroll.remaining);
        }
        ui::Action action = tree.pointer({input.mouse_x, input.mouse_y,
            input.pressed != 0, input.released != 0, input.down != 0, false})!;
        if (action)
        {
            counter.@update(&app; CounterContext context)
            {
                Counter state = context.read()!;
                if (action == INCREMENT) state.clicks++;
                if (action == RESET) state.clicks = 0;
                if (action == SWAP) state.reversed = !state.reversed;
                if (action >= ROW_BASE && (uint)action < (uint)ROW_BASE + 12) state.selected = (uint)action - (uint)ROW_BASE + 1;
                context.set(state)!;
                io::printfn("Click state: %d; reversed: %s; selected row: %d", state.clicks, state.reversed ? "yes" : "no", state.selected);
            }!;
        }
        (void)app.flush()!;
        if (app.take_redraw()! || smoke)
        {
            @pool()
            {
                render(&tree, counter.read(&app)!, metrics.read(&app)!, input)!;
                if (gpu::draw(renderer, tree.quads()!)!) frames++;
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
