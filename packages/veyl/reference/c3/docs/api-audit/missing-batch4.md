# API audit batch 4: missing and partial items

Scope: 352 methods in gpui modules that batches 1-3 left unreviewed and that matter to a Windows app: app::async_context, app::context, app::entity_map, asset_cache, assets, view, global, executor, queue, subscription, platform::{keystroke, keyboard, app_menu, platform_info, threaded_dispatcher}, scene, color, colors, path_builder, style, spring, util, gestures, svg_renderer, window::{a11y, prompts}, taffy, inspector, debug_overlay (pinned f0d896f2). Source of truth is config/api-parity-map.json; this list is a ranking only. No C3 build or runtime qualification was run for this audit; adapted means a bounded C3 counterpart exists, never verified.

Counts (352 methods): adapted 150, partial 93, missing 56, out_of_scope 53.

| Module | adapted | partial | missing | out_of_scope |
|---|---:|---:|---:|---:|
| app::async_context | 8 | 13 | 0 | 1 |
| app::entity_map | 14 | 6 | 3 | 0 |
| asset_cache | 0 | 1 | 0 | 0 |
| assets | 6 | 1 | 0 | 0 |
| app::context | 31 | 9 | 1 | 0 |
| view | 5 | 4 | 0 | 0 |
| global | 3 | 0 | 0 | 0 |
| gpui | 3 | 1 | 0 | 0 |
| executor | 9 | 4 | 7 | 18 |
| queue | 0 | 0 | 0 | 9 |
| platform::threaded_dispatcher | 0 | 0 | 0 | 5 |
| subscription | 1 | 0 | 2 | 0 |
| platform::keystroke | 4 | 18 | 13 | 0 |
| platform::keyboard | 2 | 2 | 0 | 0 |
| platform::platform_info | 0 | 1 | 0 | 0 |
| platform::app_menu | 10 | 1 | 0 | 4 |
| scene | 10 | 8 | 0 | 7 |
| color | 0 | 3 | 19 | 0 |
| colors | 0 | 5 | 0 | 0 |
| path_builder | 17 | 1 | 0 | 0 |
| style | 5 | 10 | 1 | 0 |
| spring | 16 | 2 | 2 | 0 |
| util | 0 | 1 | 5 | 0 |
| gestures | 0 | 0 | 1 | 4 |
| svg_renderer | 4 | 0 | 0 | 0 |
| window::a11y | 1 | 2 | 0 | 0 |
| window::prompts | 0 | 0 | 1 | 0 |
| taffy | 1 | 0 | 0 | 0 |
| inspector::conditional | 0 | 0 | 0 | 4 |
| inspector::inspector_reflection | 0 | 0 | 0 | 1 |
| debug_overlay | 0 | 0 | 1 | 0 |

## Not reviewed in this batch (331 methods, all review-eligible)

Test, benchmark and profiler support, deferred by the 350-item cap: app::test_context 87, app::test_app 48, randomized_element_tree 44, app::visual_test_context 32, app::bench_context 27, app::headless_app_context 14, platform::visual_test 2 (254 test-support, expected out_of_scope), and profiler 44, profiler::journal 16, profiler::actions 9, profiler::hang 8 (77, cross-platform frame/hang profiler, needs a real decision). Non-method items (fields, variants, structs, enums, traits, re-exports, functions: 1981) remain unreviewed everywhere; earlier batches reviewed methods plus selected fields only.

## Tiers for a Windows app

Tier 1 (user-visible or blocks common app code):
- color::Hsla and Rgba helpers (19 missing): no Hsla type; theming, hover/disabled tints, fade_out, grayscale, blend and opacity must be written by hand on render::color::Linear.
- platform::keystroke::KeybindingKeystroke wrapper and Keystroke is_modifier_key / with_simulated_ime: keymap display and simulated-typing paths.
- Modifiers helpers (secondary, secondary_key, is_subset_of, number_of_modifiers, modified): raw bit flags only, so cross-platform shortcut code needs its own helpers.
- executor scoped / scoped_priority / Scope (4): no way to run borrowed-data parallel jobs that join before return.
- scene Path clipped_bounds, view cache replay: partial only.

Tier 2 (ergonomics and completeness):
- ForegroundExecutor::to_send and SendForegroundExecutor::spawn: no Send foreground spawn (deliberate per AGENTS.md; needs a design note).
- Subscription::join / new, TaskExt::detach_and_log_err(_with_backtrace).
- Context::on_app_restart: no restart path.
- style::ObjectFit get_bounds (ScaleDown, None missing), Style::has_opaque_background, Style::overflow_mask/paint as values.
- gestures::OngoingScroll::filter: dominant-axis lock for precision touchpads.
- window::prompts::PromptHandle::with_view: custom prompt UI.
- spring::SpringTarget trait and generic Interpolate: only float targets.
- AnyWeakEntity::assert_released / new_invalid, WeakEntity::new_invalid.
- util::FluentBuilder (when / when_some / map): replaced by plain if in C3.
- debug_overlay::DebugFrameOverlayMode: no frame-time overlay.

Tier 3 (out of scope or deferred): test-support executor controls, queue and threaded_dispatcher internals, inspector developer tool, macOS/iOS/Android-only items (prevent_app_nap, os_submenu, ScrollPhysics presets), Rust owned/borrowed menu duplicates.

## Top 10 for a Windows app

1. color::Hsla (alpha, blend, fade_out, grayscale, opacity, to_rgb and constants): no HSL color type or tint helpers.
2. executor::BackgroundExecutor::scoped / scoped_priority and Scope::spawn: no scoped parallel jobs.
3. platform::keystroke::Modifiers secondary / secondary_key / is_subset_of / number_of_modifiers: shortcut matching helpers.
4. platform::keystroke::KeybindingKeystroke (inner, key, modifiers, set_key, set_modifiers, remove_key_char): no mutable mapped-keystroke wrapper.
5. platform::keystroke::Keystroke::is_modifier_key and with_simulated_ime: modifier-only detection and simulated typing.
6. gestures::OngoingScroll::filter: precision-touchpad axis lock.
7. executor::ForegroundExecutor::to_send / SendForegroundExecutor::spawn: Send foreground spawn.
8. style::ObjectFit::get_bounds (ScaleDown, None) and Style::has_opaque_background.
9. window::prompts::PromptHandle::with_view: in-window custom prompts.
10. app::context::Context::on_app_restart plus Subscription::join/new.

## Uncertain calls

- Context observe/subscribe/on_focus/on_release family marked adapted: the C3 form is a free typed-capture function taking App*, a Target and a VisualOrigin, not a Context method; none runtime-verified.
- AsyncApp has_global, try_read_global, subscribe, on_drop marked partial: they work via AsyncApp.app() hop but have no AsyncApp-direct method; AsyncApp read_global/update_global marked adapted via the shared context_origin_app facade.
- AnyEntity/AnyWeakEntity marked adapted or partial against Entity/WeakEntity: C3 Entity is already type-erased, so no separate AnyEntity type exists.
- Hsla methods all marked missing although apps can compute colors by hand; ui::Color is linear RGBA, not HSLA.
- queue::PriorityQueue* marked out_of_scope as internal: they are pub in Rust, but only the dispatchers use them.
- executor::BackgroundExecutor::dispatcher/new and scheduler_executor marked out_of_scope (raw platform ABI stays private); ForegroundExecutor::block_on marked partial against the bounded Task.block_with_timeout.
- Menu::owned / MenuItem::owned marked out_of_scope as Rust ownership duplicates; MenuItem::os_submenu out_of_scope as macOS-only.
- PlatformGestures::tuning / native_recognizers marked out_of_scope as trait defaults: gpui_windows has no PlatformGestures implementation (pinned crate grep).
- Inspector items marked out_of_scope as a developer tool; if an in-app inspector becomes a goal they move to missing.
- Scene Primitive / PrimitiveBatch / Scene::batches / finish marked out_of_scope as renderer-private; C3 stages gpu::Quad records in insertion order and has no sort stage.
- Keystroke::display marked adapted via Keystroke.format(os); the pinned display form is mapper-aware.
- FluentBuilder marked missing although plain if expresses the same flow.

## Per-item list (missing and partial)


- [missing] app::entity_map::AnyWeakEntity::assert_released: No assert_released leak-test helper.
- [missing] app::entity_map::AnyWeakEntity::new_invalid: No invalid-weak constructor; zero value fails upgrade.
- [missing] app::entity_map::WeakEntity::new_invalid: No invalid-weak constructor; zero value fails upgrade.
- [missing] app::context::Context::on_app_restart: No restart callback or restart request path.
- [missing] executor::BackgroundExecutor::scoped: No scoped spawn that joins borrowed-data jobs before return.
- [missing] executor::BackgroundExecutor::scoped_priority: No scoped spawn with priority.
- [missing] executor::ForegroundExecutor::to_send: No Send foreground executor; AGENTS rules claim no Send/Arc transfer.
- [missing] executor::Scope::num_cpus: No scoped executor (see BackgroundExecutor.scoped).
- [missing] executor::Scope::spawn: No scoped executor (see BackgroundExecutor.scoped).
- [missing] executor::SendForegroundExecutor::spawn: No Send foreground executor; workers hop back via foreground tasks.
- [missing] executor::TaskExt::detach_and_log_err_with_backtrace: No log-on-error detach with backtrace.
- [missing] subscription::Subscription::join: No combine-two-subscriptions helper.
- [missing] subscription::Subscription::new: Handles come only from registrations; no callback-on-cancel constructor.
- [missing] platform::keystroke::KeybindingKeystroke::inner: No KeybindingKeystroke wrapper; Mapped holds key/modifiers directly.
- [missing] platform::keystroke::KeybindingKeystroke::key: No KeybindingKeystroke wrapper.
- [missing] platform::keystroke::KeybindingKeystroke::modifiers: No KeybindingKeystroke wrapper.
- [missing] platform::keystroke::KeybindingKeystroke::remove_key_char: No mutable KeybindingKeystroke.
- [missing] platform::keystroke::KeybindingKeystroke::set_key: No mutable KeybindingKeystroke.
- [missing] platform::keystroke::KeybindingKeystroke::set_modifiers: No mutable KeybindingKeystroke.
- [missing] platform::keystroke::Keystroke::is_modifier_key: No is-modifier-key predicate on Keystroke (input::modifier_key maps Modifiers to Key only).
- [missing] platform::keystroke::Keystroke::with_simulated_ime: No simulated-IME key_char fill for dispatched keystrokes.
- [missing] platform::keystroke::Modifiers::is_subset_of: No subset predicate; flags are raw bit masks.
- [missing] platform::keystroke::Modifiers::modified: No modified predicate; compare the flag value to zero.
- [missing] platform::keystroke::Modifiers::number_of_modifiers: No modifier count helper.
- [missing] platform::keystroke::Modifiers::secondary: No platform-secondary modifier selector (Control on Windows).
- [missing] platform::keystroke::Modifiers::secondary_key: No platform-secondary modifier selector.
- [missing] color::Background::is_transparent: No Fill transparency predicate.
- [missing] color::Background::opacity: No Fill opacity method (Element opacity is a layer property).
- [missing] color::Hsla::alpha: No Hsla type; ui::Color is linear RGBA (render::color::Linear).
- [missing] color::Hsla::black: No Hsla type.
- [missing] color::Hsla::blend: No Hsla blend; typography highlight_blend is private.
- [missing] color::Hsla::blue: No Hsla type.
- [missing] color::Hsla::fade_out: No Hsla fade_out; HighlightStyle fade_out is separate.
- [missing] color::Hsla::grayscale: No Hsla type.
- [missing] color::Hsla::green: No Hsla type.
- [missing] color::Hsla::is_opaque: No Hsla type.
- [missing] color::Hsla::is_transparent: No Hsla type.
- [missing] color::Hsla::opacity: No Hsla type.
- [missing] color::Hsla::red: No Hsla type.
- [missing] color::Hsla::to_rgb: No Hsla type.
- [missing] color::Hsla::transparent_black: No Hsla type.
- [missing] color::Hsla::white: No Hsla type.
- [missing] color::LinearColorStop::opacity: ColorStop has no opacity method.
- [missing] color::Rgba::blend: No Rgba blend.
- [missing] color::Rgba::opacity: No Rgba opacity builder.
- [missing] style::Style::has_opaque_background: No opaque-background predicate for occlusion.
- [missing] spring::SpringTarget::resolve: No SpringTarget trait (spring targets are plain floats).
- [missing] spring::SpringTarget::target: No SpringTarget trait.
- [missing] util::FluentBuilder::map: No closure-based builder combinator; C3 callers branch with plain if.
- [missing] util::FluentBuilder::when: No closure-based conditional builder; plain if.
- [missing] util::FluentBuilder::when_else: No closure-based conditional builder; plain if/else.
- [missing] util::FluentBuilder::when_none: No Option-based conditional builder.
- [missing] util::FluentBuilder::when_some: No Option-based conditional builder.
- [missing] gestures::OngoingScroll::filter: No dominant-axis scroll filter; input::ScrollEvent carries raw delta and touch_phase.
- [missing] window::prompts::PromptHandle::with_view: Only native PromptOptions prompts; no custom prompt view handle.
- [missing] debug_overlay::DebugFrameOverlayMode::next: No frame-time debug overlay.
- [partial] app::async_context::AsyncApp::background_executor: No executor handle; background::spawn takes App*, reached from AsyncApp via AsyncApp.app().
- [partial] app::async_context::AsyncApp::foreground_executor: No executor handle; future::spawn accepts an AsyncApp origin and polls on the App thread.
- [partial] app::async_context::AsyncApp::has_global: globals::has{T}(app) after AsyncApp.app(); no AsyncApp-direct method.
- [partial] app::async_context::AsyncApp::on_drop: release_observation via AsyncApp.app(); no AsyncApp-direct on_drop.
- [partial] app::async_context::AsyncApp::open_window: Host.open on the main thread; no AsyncApp-initiated open_window.
- [partial] app::async_context::AsyncApp::read_default_global: globals::ensure{T} plus get{T}; no single read-default helper.
- [partial] app::async_context::AsyncApp::subscribe: event_subscription::subscribe takes App*; reached via AsyncApp.app().
- [partial] app::async_context::AsyncApp::try_read_global: globals::try_get{T}(app, &out) after AsyncApp.app().
- [partial] app::async_context::AsyncWindowContext::on_next_frame: NextFrame scheduler is on the window Context, not the async handle.
- [partial] app::async_context::AsyncWindowContext::prompt: Host.prompt_async needs the owner window handle; no AsyncWindowContext.prompt.
- [partial] app::async_context::AsyncWindowContext::read_global: Global reads go through AsyncWindowContext.app() and globals::get.
- [partial] app::async_context::AsyncWindowContext::update_global: Global writes go through AsyncWindowContext.app() and globals::set/@update.
- [partial] app::async_context::AsyncWindowContext::update_root: Root view update via window handle @update; no root-typed helper.
- [partial] app::entity_map::AnyEntity::downcast: Entity is already type-erased; typed reads validate the concrete type at the call (Entity.read{T}).
- [partial] app::entity_map::AnyEntity::entity_type: Type identity checked in typed reads; no public entity_type accessor on Entity (AnyView has one).
- [partial] app::entity_map::AnyWeakEntity::is_upgradable: Upgrade returns a fault when released; no bool probe.
- [partial] app::entity_map::Entity::update_in: Window-scoped entity update is via window observer origins; no direct update_in method.
- [partial] app::entity_map::WeakEntity::update: Upgrade then Entity.@update; no one-call weak update.
- [partial] app::entity_map::WeakEntity::update_in: Upgrade then window-scoped update; no one-call weak update_in.
- [partial] asset_cache::Asset::load: assets::source Source.load/LoadContext cover byte loads; no generic keyed Asset trait.
- [partial] assets::RenderImage::as_bytes: Owner.copy_rgba copies frame pixels; no borrowed byte view.
- [partial] app::context::Context::defer_in: deferred_app::schedule/at/after queue App-thread work; no window-scoped defer_in.
- [partial] app::context::Context::entity_id: Entity.id(app) after Context.entity(); no Context.entity_id.
- [partial] app::context::Context::focus_self: AnyWindowHandle.focus(handle) takes an explicit FocusHandle.
- [partial] app::context::Context::focus_view: AnyWindowHandle.focus takes a FocusHandle, not a view entity.
- [partial] app::context::Context::listener: Typed element listeners and processor::bind capture entity context explicitly; no closure factory.
- [partial] app::context::Context::observe_self: observation::observe with Source and Target both the entity; no dedicated helper.
- [partial] app::context::Context::on_drop: Release-observer or Subscription lifetime; no on_drop-for-handle helper.
- [partial] app::context::Context::on_next_frame: NextFrame scheduler on the window context; no entity-context wrapper.
- [partial] app::context::Context::subscribe_self: event_subscription::subscribe with Source and Target the entity; no dedicated helper.
- [partial] view::AnyView::cached: CachedView/CacheDependencies track view-cache reuse; no AnyView.cached style toggle.
- [partial] view::AnyView::downcast: AnyView carries Info.value_type; typed access validates the concrete type.
- [partial] view::View::render: Retained node tree: View.mount/render_existing build element descriptions; no render(window, cx) trait method.
- [partial] view::ViewElement::new: View.mount mounts a view as an element node; no ViewElement wrapper type.
- [partial] gpui::BorrowAppContext::update_default_global: globals::ensure{T} then @update; no single call.
- [partial] executor::BackgroundExecutor::is_main_thread: App owner-thread check (platform::thread_id) guards every App use; no public bool query.
- [partial] executor::BackgroundExecutor::timer: Context.sleep_for/sleep_until in tasks and deferred_app::after; no Timer future value.
- [partial] executor::ForegroundExecutor::block_on: Task.block_with_timeout drives the App thread with a bounded timeout; no unbounded block_on.
- [partial] executor::TaskExt::detach_and_log_err: Task.detach exists; no log-on-error variant.
- [partial] platform::keystroke::AsKeystroke::as_keystroke: No trait; keystroke::Keystroke is used directly.
- [partial] platform::keystroke::KeybindingKeystroke::display: BindingDisplay / keyboard::Mapped carry display_key and display_modifiers.
- [partial] platform::keystroke::KeybindingKeystroke::from_keystroke: keyboard::Snapshot.map maps a Keystroke to Mapped (native plus display form).
- [partial] platform::keystroke::KeybindingKeystroke::new: keyboard::Snapshot.map builds the mapped pair from a Keystroke.
- [partial] platform::keystroke::KeybindingKeystroke::new_with_mapper: Snapshot.map with Policy (CURRENT_LAYOUT or US_EQUIVALENTS) is the mapper.
- [partial] platform::keystroke::KeybindingKeystroke::unparse: Keystroke.format(os) renders; Mapped has no own unparse.
- [partial] platform::keystroke::Keystroke::is_ime_in_progress: InputText.present/length exposes the field; no helper predicate.
- [partial] platform::keystroke::Keystroke::should_match: Snapshot.matches(target, event, Policy) checks typed vs target both ways.
- [partial] platform::keystroke::Modifiers::alt: input::ALT flag constant; no constructor method.
- [partial] platform::keystroke::Modifiers::command: Maps to input::SUPER; Windows has no Command modifier.
- [partial] platform::keystroke::Modifiers::command_shift: Combine SUPER plus SHIFT flags; no named constructor.
- [partial] platform::keystroke::Modifiers::control: input::CONTROL flag constant.
- [partial] platform::keystroke::Modifiers::control_shift: Combine CONTROL plus SHIFT flags; no named constructor.
- [partial] platform::keystroke::Modifiers::function: input::FUNCTION flag constant.
- [partial] platform::keystroke::Modifiers::none: Zero-valued Modifiers; no named constructor.
- [partial] platform::keystroke::Modifiers::shift: input::SHIFT flag constant.
- [partial] platform::keystroke::Modifiers::super_key: input::SUPER flag constant.
- [partial] platform::keystroke::Modifiers::windows: input::SUPER flag (Windows key).
- [partial] platform::keyboard::PlatformKeyboardLayout::name: Snapshot has id only; no separate display name.
- [partial] platform::keyboard::PlatformKeyboardMapper::get_key_equivalents: Windows equivalents live inside Snapshot entries; no HashMap accessor.
- [partial] platform::platform_info::PlatformInfo::is_mac: platform::OperatingSystem enum; no is_mac helper (Windows build always false).
- [partial] platform::app_menu::Menu::items: MenuNode children by parent index; no items vector accessor.
- [partial] scene::Path::clipped_bounds: Path.bounds returns unclipped triangle bounds; no content-mask clip.
- [partial] scene::Path::new: path::fill/stroke create a Builder; Path is a baked immutable triangle resource.
- [partial] scene::Path::scale: Builder.scale(amount) transforms before build; no post-build scale.
- [partial] scene::Scene::insert_primitive: Typed Scene.quad/rounded/shadow/path/sprite add records; no generic insert.
- [partial] scene::Scene::len: Scene.count field; no len method.
- [partial] scene::Scene::pop_layer: Scene.@clip scopes clipping; no explicit layer stack.
- [partial] scene::Scene::push_layer: Scene.@clip scopes clipping; no explicit layer stack.
- [partial] scene::Scene::replay: View-cache packets replay prior paint output.
- [partial] color::Background::as_solid: style::Fill.kind SOLID plus Fill.color; no as_solid accessor.
- [partial] color::Background::color_space: GradientSpace on LinearGradient (SRGB or OKLAB).
- [partial] color::Rgba::alpha: Linear.a field; no builder method.
- [partial] colors::Colors::dark: kit::theme dark() Theme; field set differs from Colors.
- [partial] colors::Colors::for_appearance: dark()/light() chosen by caller; no appearance selector.
- [partial] colors::Colors::get_global: Theme is a plain value; no global Colors accessor.
- [partial] colors::Colors::light: kit::theme light() Theme.
- [partial] colors::DefaultColors::default_colors: No DefaultColors trait; Theme defaults only.
- [partial] path_builder::PathBuilder::with_style: Builder.set_options replaces style/options; no PathStyle enum builder.
- [partial] style::BoxShadow::blur_radius: blur is a box_shadow() argument and BoxShadow field; no builder method.
- [partial] style::BoxShadow::inset: inset is a box_shadow() argument and BoxShadow field.
- [partial] style::BoxShadow::spread_radius: spread is a box_shadow() argument and BoxShadow field.
- [partial] style::HighlightStyle::color: HighlightStyle built from a TextRefinement color; no color accessor.
- [partial] style::HighlightStyle::highlight: TextStyle.highlight applies a HighlightStyle; no HighlightStyle-on-HighlightStyle merge.
- [partial] style::ObjectFit::get_bounds: ImageFit supports CONTAIN, STRETCH and COVER only; no ScaleDown or None.
- [partial] style::Style::overflow_mask: Overflow clipping via Scene.@clip and element clip; no overflow_mask value.
- [partial] style::Style::paint: Element tree paints quads, borders and shadows directly; no Style.paint entry.
- [partial] style::Style::text_style: TextRefinement.resolve derives the text style from refinements.
- [partial] style::TextStyle::font: TextStyle.font_face field holds the text::Font; no font() method.
- [partial] spring::Interpolate::interpolate: Float interpolation only; no generic Interpolate trait for Point/Hsla.
- [partial] spring::SpringAnimation::to: Target is the spring_animation constructor argument; no to() setter.
- [partial] util::FutureExt::with_timeout: Task.block_with_timeout and Context.sleep_until bound waits; no future combinator.
- [partial] window::a11y::A11ySubtreeBuilder::parent_node: accessibility Frame.push opens the parent node; no mutable parent accessor.
- [partial] window::a11y::A11ySubtreeBuilder::push_child: Frame.push/leaf with synthetic=true adds a synthetic child node.
