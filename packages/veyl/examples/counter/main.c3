module demo;
import gpui::desktop, gpu, ui, ui::elements, ui::text_input, text::editing, text::composition, platform::clipboard, gpui, gpui::entity, gpui::observation, std::io, input, input::bindings;
import image, platform, input::context, input::keyboard, gpui::globals, gpui::emission, gpui::event_values, gpui::event_subscription, gpui::future, gpui::tasks, gpui::background;
import ui::view, ui::views, ui::window, ui::windows;
alias el = module ui::elements;
alias edit = module text::editing;

struct Counter { uint clicks, selected; bool reversed; gpui::EntityId identity; }
struct CounterPalette { uint surface,primary,hover,pressed,border; }
struct Metrics { uint notifications, last_clicks, events; }
struct CounterChange { uint clicks; ui::Action action; }
struct DemoAssets { image::Owner logo; }
fn void DemoAssets.dispose(&self) { if (self.logo.registry) self.logo.release()!!; }
fn DemoAssets? DemoAssets.clone(&self) { return {self.logo.clone()!}; }
alias AssetStore = entity::Store{DemoAssets};
alias AssetEntity = entity::Entity{DemoAssets};
alias AssetContext = entity::Context{DemoAssets};
struct EditorState { edit::Buffer buffer; }
alias CounterStore = entity::Store{Counter};
alias CounterEntity = entity::Entity{Counter};
alias WeakCounter = entity::WeakEntity{Counter};
alias CounterContext = entity::Context{Counter};
alias MetricsStore = entity::Store{Metrics};
alias MetricsEntity = entity::Entity{Metrics};
alias MetricsContext = entity::Context{Metrics};
struct MetricsInit { entity::WeakEntity{Metrics} target; tasks::Task{uint} work; }
struct MetricsWork { uint clicks; bool waiting; }
fn void MetricsInit.dispose(&self) { if (self.work.token.app) self.work.release()!!; *self = {}; }
fn MetricsInit? MetricsInit.clone(&self) => {.target = self.target, .work = self.work.clone()!};
alias EditorStore = entity::Store{EditorState};
alias EditorEntity = entity::Entity{EditorState};
alias EditorContext = entity::Context{EditorState};
const INCREMENT = (ui::Action)1;
const RESET = (ui::Action)2;
const SWAP = (ui::Action)3;
const ROOT = (el::Key)1;
const INCREMENT_KEY = (el::Key)20;
const RESET_KEY = (el::Key)21;
const ROW_BASE = (ui::Action)100;
const EDIT_ACTION = (ui::Action)50;
const EDIT_KEY = (el::Key)50;
const APP_CONTEXT = (bindings::Context)1;
const EDIT_CONTEXT = (bindings::Context)2;

// Borrowed aliases into run()'s explicit ownership scopes. This helper never
// clones/releases the entity, image or renderer leases it uses.
struct EventContext
{
    el::Tree* tree;
    gpui::App* app;
    CounterEntity counter;
    MetricsEntity metrics;
    EditorEntity editor;
    text_input::Controller* controller;
    input::Size* size;
    image::Owner logo;
    gpu::RendererOwner renderer;
    bindings::NamedKeymap* keymap;
    el::ChordResult* chords;
}

fn void? counter_changed(entity::WeakEntity{Counter} subject, MetricsContext context)
{
    Counter state = subject.read(context.app()!)!;
    Metrics metrics = context.read()!;
    metrics.notifications++;
    metrics.last_clicks = state.clicks;
    context.set(metrics)!;
}
fn void? counter_event(entity::WeakEntity{Counter} subject, event_values::View{CounterChange} event, MetricsContext context)
{
    (void)subject;
    CounterChange change = event.read()!; Metrics metrics = context.read()!;
    metrics.events++; metrics.last_clicks = change.clicks; context.set(metrics)!;
}
fn gpui::TaskPoll? initialize_metrics(future::Context{MetricsInit, uint} task)
{
    MetricsInit init = task.clone_owned()!; defer init.dispose();
    if (!init.work.is_finished()!)
    {
        (void)init.work.register_waker(task.waker()!)!;
        return gpui::TaskPoll.PENDING;
    }
    uint initial_clicks = init.work.take_result()!;
    MetricsEntity target = init.target.upgrade()!; defer target.release()!!;
    target.@update(task.app()!; MetricsContext context)
    {
        Metrics metrics = context.read()!; metrics.last_clicks = initial_clicks; context.set(metrics)!;
    }!;
    task.complete(initial_clicks)!; return gpui::TaskPoll.READY;
}
fn gpui::TaskPoll? prepare_metrics(background::Context{MetricsWork,uint} job)
{
    MetricsWork work = job.read()!;
    if (!work.waiting)
    {
        work.waiting = true; job.set(work)!;
        job.sleep_for(1)!;
        return gpui::TaskPoll.PENDING;
    }
    job.complete(work.clicks)!; return gpui::TaskPoll.READY;
}

fn ulong local_count(el::Tree* tree, el::Key key)
{
    el::Key[3] path = {ROOT, (el::Key)40, key};
    if (try id = tree.find(path[..])) return tree.activations(id)!!;
    return 0;
}

fn void? row_button(el::Frame frame, el::Node parent, el::Key key, ui::Action action, String label, float height, uint color)
{
    el::Element description = el::box(key, height).inset(12).rounded(9).border(1, ui::rgb(0x536b88))
        .bg(ui::rgb(color)).hover_bg(ui::rgb(0x53b4c5)).pressed_bg(ui::rgb(0x35748c))
        .on_click(action).on_action(action).clip().shaped_label(label, 18, ui::rgb(0xe9eef8));
    (void)frame.add(parent, description)!;
}
fn void? button(el::Frame frame, el::Node parent, el::Key key, ui::Action action, String label,
    float height, bool primary, bool flexible = false)
{
    CounterPalette palette=globals::get{CounterPalette}(frame.tree.app)!;
    el::Element description=el::box(key,height).inset(12).rounded(8)
        .border(1,ui::rgb(palette.border)).bg(ui::rgb(primary?palette.primary:palette.surface))
        .hover_bg(ui::rgb(palette.hover)).pressed_bg(ui::rgb(palette.pressed))
        .on_click(action).on_action(action).clip().shaped_label(label,18,ui::rgb(0xe9eef8));
    if (flexible) description = description.width(el::px(240).between(96, 10000)).grow().shrink().align_self(el::Align.CENTER);
    (void)frame.add(parent, description)!;
}

fn void? render(el::Tree* tree, Counter state, Metrics metrics, EditorState editor, text_input::Controller* controller, input::Size size, image::Owner logo)
{
    ui::Color white = ui::rgb(0xe9eef8);
    ui::Color muted = ui::rgb(0x93a4bd);
    float panel_width = (float)size.width - 80;
    if (panel_width < 0) panel_width = 0;
    char[64] digits;
    ulong increments = local_count(tree, INCREMENT_KEY);
    ulong resets = local_count(tree, RESET_KEY);
    composition::Preview provisional;
    String displayed = editor.buffer.value()!;
    edit::Selection selection = editor.buffer.selection()!;
    if (controller.composition.active)
    {
        provisional = controller.composition.preview(&editor.buffer)!;
        displayed = provisional.value()!; selection = provisional.selected;
    }
    float panel_height = (float)size.height - 80;
    if (panel_height < 160) panel_height = 160;
    tree.@frame({40, 40, panel_width, panel_height}, el::box(ROOT, 0).column(24, 14).scroll_y().bg(ui::rgb(0x152037))
        .key_context(APP_CONTEXT).on_action(INCREMENT).on_action(RESET).on_action(SWAP); el::Frame frame)
    {
        el::Node root = frame.root()!;
        input::context::KeyContext demo_context = input::context::parse_context("Demo")!;
        frame.named_context(root, &demo_context)!;
        (void)frame.add(root, el::box((el::Key)2, 0).height(el::content()).shaped_label("GPUI C3", 32, white))!;
        String key_hint = platform::capabilities().key_text_preview ? "Ctrl+I adds · Ctrl+K Ctrl+R resets · g h swaps; unmatched g types after 1s" :
            "Ctrl+I adds · Ctrl+K Ctrl+R resets · Ctrl+K alone swaps after 1s";
        (void)frame.add(root, el::box((el::Key)3, 0).height(el::content()).shaped_label(key_hint, 16, muted))!;
        el::Node counter = frame.add(root, el::box((el::Key)4, 72).column(12, 8).bg(ui::rgb(0x1c2b46)))!;
        (void)frame.add(counter, el::box((el::Key)1, 14).shaped_label("Clicks", 14, muted))!;
        (void)frame.add(counter, el::box((el::Key)2, 21).shaped_label((String)io::bprintf(&digits, "%d", state.clicks)!, 24, white))!;
        (void)frame.add(counter, el::box((el::Key)3, 22).width(el::px(64)).absolute().right(el::px(0)).top(el::px(0))
            .inset(4).rounded(6).border(1, ui::rgb(0x536b88)).bg(ui::rgb(0x293b58)).clip().shaped_label("LIVE", 12, muted))!;
        (void)frame.add(counter, el::box((el::Key)4, 36).width(el::px(36)).absolute().right(el::px(76)).top(el::px(0)).picture(logo).clip())!;
        el::Element field = el::box(EDIT_KEY, 50).inset(10).rounded(7).border(1, ui::rgb(0x536b88)).bg(ui::rgb(0x0e1729))
            .text_field(EDIT_ACTION, displayed, 18, selection, white).key_context(EDIT_CONTEXT);
        if (controller.composition.active) field = field.marked_text(provisional.marked);
        el::Node editor_node = frame.add(root, field)!;
        input::context::KeyContext editor_context = input::context::parse_context("Editor mode=single-line")!;
        frame.named_context(editor_node, &editor_context)!;
        (void)frame.add(root, el::box((el::Key)51, 0).height(el::content())
            .shaped_label("F5 swaps buttons while editing · Ctrl+A/C/X/V/Z/Y", 14, muted))!;
        el::Node controls = frame.add(root, el::box((el::Key)40, 0).height(el::content()).row(0, 12).wrap(10).align(el::Align.CENTER))!;
        if (state.reversed) button(frame, controls, RESET_KEY, RESET, (String)io::bprintf(&digits, "RESET %d", resets)!, 40, false, true)!;
        button(frame, controls, INCREMENT_KEY, INCREMENT, (String)io::bprintf(&digits, "+ ADD %d", increments)!, 48, true, true)!;
        if (!state.reversed) button(frame, controls, RESET_KEY, RESET, (String)io::bprintf(&digits, "RESET %d", resets)!, 40, false, true)!;
        button(frame, root, (el::Key)22, SWAP, "SWAP BUTTON ORDER", 40, false)!;
        (void)frame.add(root, el::box((el::Key)5, 0).height(el::content()).shaped_label("Weak observer notifications", 14, muted))!;
        (void)frame.add(root, el::box((el::Key)6, 0).height(el::content()).shaped_label((String)io::bprintf(&digits, "%d changes · %d events · Last clicks %d", metrics.notifications, metrics.events, metrics.last_clicks)!, 16, white))!;
        (void)frame.add(root, el::box((el::Key)7, 0).height(el::content()).shaped_label("Wheel over the list or the surrounding panel", 14, muted))!;
        (void)frame.add(root, el::box((el::Key)9, 0).height(el::content()).shaped_label((String)io::bprintf(&digits, "Selected row %d", state.selected)!, 16, white))!;
        el::Node list = frame.add(root, el::box((el::Key)30, 130).column(8, 6).scroll_y().bg(ui::rgb(0x1c2b46)))!;
        for (uint i = 0; i < 12; i++)
        {
            row_button(frame, list, (el::Key)(i + 1), (ui::Action)((uint)ROW_BASE + i),
                (String)io::bprintf(&digits, "ROW %d - SELECT", i + 1)!, 30, i % 2 ? 0x293b58 : 0x334d6b)!;
        }
        (void)frame.add(root, el::box((el::Key)8, 0).height(el::content()).shaped_label("café · Ελληνικά · مرحبا · שלום · 世界 · 😀", 20, white))!;
        (void)frame.add(root, el::box((el::Key)10, 0).height(el::content()).shaped_label("System-shaped text · Escape to close", 14, muted))!;
        frame.finish()!;
    }!;
}

fn void? apply_action(CounterEntity counter, gpui::App* app, ui::Action action)
{
    if (!action || action == EDIT_ACTION) return;
    counter.@update(app; CounterContext context)
    {
        Counter state = context.read()!;
        if (action == INCREMENT) state.clicks++;
        if (action == RESET) state.clicks = 0;
        if (action == SWAP) state.reversed = !state.reversed;
        if (action >= ROW_BASE && (uint)action < (uint)ROW_BASE + 12) state.selected = (uint)action - (uint)ROW_BASE + 1;
        context.set(state)!;
        emission::emit{Counter, CounterChange}(context, {state.clicks, action})!;
        io::printfn("Click state: %d; reversed: %s; selected row: %d", state.clicks, state.reversed ? "yes" : "no", state.selected);
    }!;
}
fn void? apply_edit(el::Tree* tree, gpui::App* app, EditorEntity editor, text_input::Controller* controller, input::Event event)
{
    el::Key[2] path = {ROOT, EDIT_KEY};
    el::ElementId id = tree.find(path[..])!;
    editor.@update(app; EditorContext context)
    {
        EditorState state = context.read()!;
        // Stage the pure value session too: failed notification admission must
        // not advance undo history beyond the entity's still-committed buffer.
        text_input::Controller candidate = *controller;
        if (candidate.dispatch(tree, id, &state.buffer, event, clipboard::system())!.changed()) context.set(state)!;
        *controller = candidate;
    }!;
}
fn void? dispatch_route(el::Tree* tree, CounterEntity counter, gpui::App* app, el::ActionRoute route)
{
    while (true)
    {
        el::ActionStep step = tree.next_action(&route)!;
        if (!step.present) return;
        if (step.entry.phase == el::ActionPhase.BUBBLE) { apply_action(counter, app, step.entry.action)!; return; }
    }
}
fn void? dispatch_action(el::Tree* tree, CounterEntity counter, gpui::App* app, ui::Action action)
{
    if (!action || action == EDIT_ACTION) return;
    dispatch_route(tree, counter, app, tree.action_route(action)!)!;
}
fn bool? rebuild(el::Tree* tree, gpui::App* app, CounterEntity counter, MetricsEntity metrics, EditorEntity editor, text_input::Controller* controller, input::Size size, image::Owner logo)
{
    (void)app.flush()!;
    if (!app.take_redraw()!) return false;
    @pool() { render(tree, counter.read(app)!, metrics.read(app)!, editor.read(app)!, controller, size, logo)!; };
    return true;
}
fn void? EventContext.refresh(&self, bool* changed, bool sync_input = true)
{
    if (rebuild(self.tree, self.app, self.counter, self.metrics, self.editor, self.controller, *self.size, self.logo)!) *changed = true;
    if (sync_input) (void)gpu::text_input(self.renderer, self.tree.text_input(self.controller.composing)!)!;
}
fn bool? EventContext.ordinary(&self, input::Event event)
{
    ui::Action action = self.tree.dispatch(event)!;
    if (event.kind == input::Kind.KEY_DOWN && event.key == input::Key.ESCAPE && !event.modifiers && !self.controller.composing &&
        event.key_text.mode != input::KeyTextMode.PREFER_CHARACTER) return true;
    dispatch_action(self.tree, self.counter, self.app, action)!;
    if (catch err = apply_edit(self.tree, self.app, self.editor, self.controller, event))
    {
        if (err != edit::CAPACITY && err != edit::INVALID_TEXT && err != composition::INVALID_PREEDIT && err != clipboard::UNAVAILABLE &&
            err != clipboard::CAPACITY && err != clipboard::INVALID_TEXT && err != clipboard::PLATFORM_FAILED) return err~;
    }
    return false;
}
fn bool? EventContext.deliver(&self, el::ChordResult* result, bool* changed, bool sync_input = true)
{
    foreach (item : result.storage[:result.count])
    {
        if (item.kind == el::ChordKind.COMMAND)
        {
            self.controller.cancel_pointer();
            el::KeyMatch command = item.command;
            bool handled = false;
            while (true)
            {
                el::ActionRoute route = self.tree.binding_route_when(self.keymap, command, self.controller.composing)!;
                if (route.count) { dispatch_route(self.tree, self.counter, self.app, route)!; handled = true; break; }
                if (!self.tree.next_binding_when(self.keymap, &command, self.controller.composing)!) break;
            }
            if (!handled)
            {
                foreach (key : result.unhandled_input[:result.unhandled_count])
                {
                    if (self.ordinary(key.event())!) return true;
                    self.refresh(changed, sync_input)!;
                }
            }
        }
        else if (self.ordinary(item.key.event())!) { return true; }
        // Each replayed event/action publishes before the next packet, just as
        // ordinary ordered native input does. Replayed packets never rematch.
        self.refresh(changed, sync_input)!;
    }
    return false;
}
fn bool? EventContext.handle(&self, input::Event event, bool* changed)
{
    if (event.kind == input::Kind.KEYBOARD_LAYOUT || event.kind == input::Kind.FOCUS_IN)
    {
        input::keyboard::Snapshot* layout = mem::new(input::keyboard::Snapshot); defer mem::free(layout);
        if (catch err = input::keyboard::capture(layout))
        {
            (void)self.keymap.suspend_keyboard()!;
            io::eprintfn("Keyboard layout capture unavailable: %s", err);
        }
        else { (void)self.keymap.set_keyboard(layout)!; }
    }
    bool decided = !event.key_ticket.present();
    defer
    {
        // Error/quit cleanup drops an untranslated key instead of inserting text
        // after a failed handler. Normal completion makes the explicit decision.
        if (!decided)
        {
            if (catch err = gpu::key_decision(self.renderer, event.key_ticket, true)) io::eprintfn("Key decision cleanup failed: %s", err);
        }
    }
    bool retry;
    bool consumed;
    do
    {
        self.tree.key_chords_when(self.keymap, event, gpu::ticks(), self.chords, self.controller.composing)!;
        el::ChordResult* result = self.chords;
        // Native composition has started, but the controller first needs the
        // replayed text committed. Do not publish composing=false in that gap.
        bool sync_input = !(event.kind == input::Kind.COMPOSITION_START && result.retry);
        if (result.consumed) self.controller.cancel_pointer();
        if (self.deliver(result, changed, sync_input)!) return true;
        if (!result.consumed && self.ordinary(event)!) return true;
        self.refresh(changed, sync_input)!;
        retry = result.retry;
        consumed = result.consumed;
        if (retry && result.has_retry_input) event = result.retry_input;
    } while (retry);
    if (!decided) { gpu::key_decision(self.renderer, event.key_ticket, consumed)!; decided = true; }
    return false;
}

fn image::Owner? make_logo(image::Registry* registry)
{
    const char[*] ENCODED = $embed("assets/checker.png");
    return image::decode(registry, ENCODED[..]);
}
fn void? run(bool smoke)
{
    gpu::RendererRegistry renderers;
    gpu::RendererOwner renderer = gpu::open(&renderers)!;
    defer renderer.release()!!;
    image::Registry images; images.init()!;
    defer images.close()!!;
    DemoAssets initial_assets = {make_logo(&images)!};
    defer initial_assets.dispose();
    gpui::App app;
    app.init()!;
    defer app.close()!!;
    globals::set{CounterPalette}(&app,{.surface=0x22364f,.primary=0x276984,.hover=0x357f99,.pressed=0x24576d,.border=0x536b88})!;
    AssetStore asset_store; asset_store.init(&app)!; defer asset_store.close()!!;
    AssetEntity assets = asset_store.adopt(&initial_assets)!; defer assets.release()!!;
    DemoAssets render_assets;
    assets.@read(&app; AssetContext context) { render_assets = context.clone_owned()!; }!;
    defer render_assets.dispose();
    image::Owner logo = render_assets.logo; // Borrowed alias; render_assets disposes this lease.
    CounterStore entities;
    entities.init(&app)!;
    defer entities.close()!!;
    entity::Reservation{Counter} counter_slot = entities.reserve()!;
    defer counter_slot.cancel()!!;
    Counter initial_counter;
    CounterEntity counter = counter_slot.@construct(&initial_counter; entity::Construction{Counter} construction)
    {
        initial_counter.identity = construction.id()!;
    }!;
    defer counter.release()!!;
    MetricsStore metric_store;
    metric_store.init(&app)!;
    defer metric_store.close()!!;
    MetricsEntity metrics = metric_store.new({})!;
    defer metrics.release()!!;
    MetricsInit metrics_init = {.target = metrics.downgrade()!,
        .work = background::spawn_future{MetricsWork,uint}(&app, {.clicks=counter.read(&app)!.clicks}, &prepare_metrics, gpui::BackgroundPriority.LOW)!};
    defer metrics_init.dispose();
    tasks::Task{uint} initial_metrics = future::adopt{MetricsInit, uint}(&app, &metrics_init, &initialize_metrics)!;
    defer initial_metrics.release()!!;
    EditorStore* editor_store = mem::new(EditorStore);
    defer mem::free(editor_store);
    editor_store.init(&app)!;
    defer editor_store.close()!!;
    EditorEntity editor = editor_store.new({edit::buffer("Edit this text · café 😀")!})!;
    defer editor.release()!!;
    gpui::Subscription subscription = observation::observe{Counter, Metrics}(&app, counter, metrics, &counter_changed)!;
    defer subscription.cancel()!!;
    gpui::Subscription event_subscription = event_subscription::subscribe{Counter, CounterChange, Metrics}(&app, counter, metrics, &counter_event)!;
    defer event_subscription.cancel()!!;
    el::Tree tree;
    tree.init(&app)!;
    defer tree.close()!!;
    text_input::Controller* edit_controller = mem::new(text_input::Controller);
    defer mem::free(edit_controller);
    gpu::Input* batch = mem::new(gpu::Input);
    defer mem::free(batch);
    bindings::NamedKeymap* keymap = mem::new(bindings::NamedKeymap);
    defer mem::free(keymap);
    (void)keymap.set_timeout_policy(bindings::TimeoutPolicy.NEEDED)!;
    input::keyboard::Snapshot* keyboard = mem::new(input::keyboard::Snapshot); defer mem::free(keyboard);
    if (catch err = input::keyboard::capture(keyboard)) { io::eprintfn("Keyboard layout capture unavailable: %s", err); }
    else { (void)keymap.set_keyboard(keyboard)!; }
    (void)keymap.bind({input::Key.I, input::CONTROL}, INCREMENT, APP_CONTEXT)!;
    (void)keymap.bind({input::Key.F5, (input::Modifiers)0}, RESET, APP_CONTEXT)!;
    (void)keymap.add_binding_text("F5", {.action = SWAP, .condition = "Demo > Editor && mode == single-line"}, platform::current())!;
    // Register the fallback before its longer sequence so the later pending
    // binding retains precedence under ordered resolution.
    (void)keymap.bind({input::Key.K, input::CONTROL}, SWAP, APP_CONTEXT)!;
    (void)keymap.add_binding_text("ctrl-k ctrl-r", {.action = RESET, .condition = "Demo"}, platform::current())!;
    if (keymap.has_keyboard)
    {
        (void)keymap.add_logical_binding("g h", {.action = SWAP, .condition = "Demo"}, platform::current())!;
        (void)keymap.add_logical_binding("ctrl-@", {.action = SWAP, .condition = "Demo"}, platform::current(), input::keyboard::Policy.US_EQUIVALENTS)!;
    }
    else { (void)keymap.add_binding_text("g h", {.action = SWAP, .condition = "Demo"}, platform::current())!; }
    input::Size size = {960, 640};
    el::ChordResult* chord_result = mem::new(el::ChordResult);
    defer mem::free(chord_result);
    EventContext context = {&tree, &app, counter, metrics, editor, edit_controller, &size, logo, renderer, keymap, chord_result};
    (void)rebuild(&tree, &app, counter, metrics, editor, edit_controller, size, logo)!;
    (void)gpu::text_input(renderer, tree.text_input(edit_controller.composing)!)!;
    bool quit = false;
    uint frames = 0;
    ulong start = gpu::ticks();
    while (desktop::poll(&app, renderer, batch, smoke || !app.needs_work()!, app.wait_ms(smoke ? 20 : tree.chord_wait(gpu::ticks())!)!)!)
    {
        if (smoke && gpu::ticks() - start >= 10000) return TIMEOUT~;
        if (batch.dirty) app.invalidate()!;
        bool changed = false;
        foreach (event : batch.events()!)
        {
            if (event.kind == input::Kind.RESIZE) size = event.size;
            if (context.handle(event, &changed)!) { quit = true; break; }
        }
        if (quit) break;
        tree.expire_chords_when(keymap, gpu::ticks(), chord_result, edit_controller.composing)!;
        if (context.deliver(chord_result, &changed)!) break;
        if (rebuild(&tree, &app, counter, metrics, editor, edit_controller, size, logo)!) changed = true;
        (void)gpu::text_input(renderer, tree.text_input(edit_controller.composing)!)!;
        if (changed || smoke)
        {
            if (gpu::draw(renderer, tree.quads()!, tree.text_pixels()!, tree.image_pixels()!,tree.image_pages()!)!) frames++;
        }
        if (smoke && frames >= 3) break;
    }
    uint errors = gpu::errors(renderer)!;
    io::printfn("Rendered frames: %d; GPU errors: %d", frames, errors);
    if (errors || (smoke && frames < 3)) return gpu::RENDER_FAILED~;
}

struct MultiModel { uint clicks; bool second; }
fn void? render_multi(entity::Context{MultiModel} model, el::ComposeContext context)
{
    MultiModel value=model.read()!;
    (void)context.add(el::box((el::Key)3,54).shaped_label(value.second ? "Second window" : "First window",24,ui::rgb(0xffffff)))!;
    (void)context.add(el::box((el::Key)4,54).on_click((ui::Action)1).bg(ui::rgb(value.second ? 0x336688 : 0x664488))
        .shaped_label("Click: update this window",18,ui::rgb(0xffffff)))!;
    // Alternating a visible block shows independent model-driven redraw.
    (void)context.add(el::box((el::Key)5,40).width(el::px(40+(float)(value.clicks%5)*25)).bg(ui::rgb(0x44aa88)))!;
}
fn void? run_multi(bool smoke)
{
    gpui::App app; app.init()!; defer app.close()!!;
    entity::Store{MultiModel} models; models.init(&app)!; defer models.close()!!;
    ui::views::Registry views; views.init(&app)!; defer views.close()!!;
    desktop::Host host; host.init(&app)!; defer host.close()!!;
    for (uint i=0;i < 2;i++)
    {
        entity::Entity{MultiModel} model=models.new({0,i == 1})!; defer model.release()!!;
        ui::view::View{MultiModel} typed=ui::view::clone_entity{MultiModel}(&app,model,&render_multi)!; defer typed.dispose();
        ui::views::AnyView root=ui::view::erase{MultiModel}(&views,&typed)!; defer root.dispose();
        (void)host.open(&root,i == 1 ? "GPUI C3 | Second window" : "GPUI C3 | First window",480,320)!;
    }
    desktop::RoutedBatch* batch=mem::new(desktop::RoutedBatch); defer mem::free(batch);
    uint frames=0; ulong start=gpu::ticks();
    while (true)
    {
        desktop::Step step=host.next(batch,true,smoke ? 20 : uint::max)!;
        if (step == desktop::Step.EMPTY) break;
        if (step == desktop::Step.INPUT)
        {
            foreach (event : batch.input.events()!)
            {
                bool closing=event.kind == input::Kind.KEY_DOWN && event.key == input::Key.ESCAPE;
                ui::Action action=closing ? (ui::Action)0 : batch.window.dispatch(event)!;
                if (event.key_ticket.present()) host.key_decision(batch.window,event.key_ticket,closing || action != (ui::Action)0)!;
                if (closing) { batch.window.remove()!; break; }
                if (action == (ui::Action)1)
                {
                    ui::window::WindowHandle{MultiModel} window=ui::window::downcast{MultiModel}(batch.window)!;
                    window.@update(&app; entity::Context{MultiModel} model, ui::windows::Context context)
                    { MultiModel value=model.read()!; value.clicks++; model.set(value)!; }!;
                }
            }
        }
        (void)app.flush()!;
        frames+=host.draw()!;
        if (smoke && frames >= 2) break;
        if (smoke && gpu::ticks()-start >= 10000) return TIMEOUT~;
    }
    if (smoke && frames < 2) return gpu::RENDER_FAILED~;
}
fn int main(String[] args)
{
    if (args.len == 2 && (args[1] == "--multi" || args[1] == "--multi-smoke"))
    {
        if (catch err=run_multi(args[1] == "--multi-smoke")) { io::eprintfn("Multi-window demo failed: %s",err); return 1; }
        return 0;
    }
    bool smoke = args.len > 1 && args[1] == "--smoke";
    if (args.len > 1 && !smoke)
    {
        io::printn("Usage: gpui-c3 [--smoke|--multi|--multi-smoke]");
        return 2;
    }
    if (catch err = run(smoke))
    {
        io::eprintfn("Demo failed: %s", err);
        return 1;
    }
    return 0;
}
