# API audit batch 1: missing and partial items

Scope: gpui::window and gpui::app methods reviewed in batch 1 (pinned f0d896f2). Source of truth is config/api-parity-map.json; this list is a ranking only.
Ranked by importance for a Windows GPUI app, highest first. One line each: status, item, gap. Pinned gpui_windows no-ops are marked missing with that note.

## 1. Pointer capture, hit-testing, hover, tooltips
Every interactive widget (sliders, splitters, drag handles, hover cards) needs these; retained Tree hit-test is internal only.

- [missing] window::Window::capture_pointer: no pointer capture for drags/sliders/splitters; drag::Registry is in-process only
- [missing] window::Window::release_pointer: pairs with capture_pointer
- [missing] window::Window::captured_hitbox: query of capture owner
- [missing] window::Window::insert_hitbox: no public Hitbox handle; Tree.hit/hover private
- [missing] window::Hitbox::is_hovered: hover query on a hitbox
- [missing] window::Hitbox::is_hovered_at: hover at explicit point
- [missing] window::Hitbox::should_handle_scroll: scroll-routing query
- [missing] window::HitboxId::is_hovered: id form of hover query
- [missing] window::HitboxId::should_handle_scroll: id form of scroll query
- [missing] window::Window::is_window_hovered: no window-level hover state
- [missing] window::Window::mouse_position: no window-relative pointer position query (only event coordinates)
- [missing] window::Window::set_tooltip: no tooltip registration or id
- [missing] window::TooltipId::is_hovered: no tooltip identity
- [missing] window::Window::insert_window_control_hitbox: custom caption-button hit regions for client chrome
- [missing] window::Window::has_long_press_capture: touch long-press capture state
- [missing] window::Window::capture_long_press: touch long-press capture

## 2. Async bridge and executors
Any app that does IO needs to get back on the main thread; C3 uses polled Tasks, no async closure.

- [missing] window::Window::to_async: no AsyncWindowContext
- [missing] app::App::to_async: no AsyncApp
- [missing] app::ApplicationHandle::to_async: no AsyncApp handle
- [partial] window::Window::spawn: only App-level polled future Task; no Window-bound spawn that cancels with the window
- [partial] window::Window::spawn_with_priority: only background has priority; foreground future has none

## 3. Window chrome and native window actions (Windows)
Custom titlebars and resize/move are core Windows app features; pinned Windows implements these.

- [missing] window::Window::window_controls: no WindowControls capability value (min/max/close availability)
- [missing] window::Window::window_decorations: no Decorations value; only Host.set_window_chrome
- [missing] window::Window::client_inset: no client inset query
- [missing] window::Window::set_client_inset: no client inset setter (Linux CSD in pinned; Windows constant)
- [missing] window::Window::insets: only partial safe-area/inset value
- [missing] window::Window::set_client_corner_radii: no client corner radii setter
- [missing] window::Window::start_window_move: no drag-to-move for custom titlebars
- [missing] window::Window::start_window_resize: no edge-resize start
- [missing] window::Window::show_window_menu: no system menu at a point (Alt+Space / titlebar right click)
- [missing] window::Window::request_attention: no taskbar flash/attention request
- [missing] window::Window::native_window_state: no opaque native state save
- [missing] window::Window::restore_native_window_state: no native state restore
- [partial] window::Window::is_minimizable: partial; no capability getter
- [partial] window::Window::is_resizable: partial; no capability getter
- [missing] window::Window::fully_visible_bounds: no visible-bounds query across monitors
- [missing] window::Window::visual_viewport_bounds: no visual viewport
- [missing] window::Window::set_document_path: no document path (mac title proxy); trait default on Windows
- [missing] window::Window::set_window_edited: mac dirty dot; trait default on Windows
- [missing] window::Window::set_app_id: Linux app id; trait default on Windows
- [missing] window::Window::set_input_region: Wayland/X11 input region; trait default on Windows
- [missing] window::Window::is_simple_fullscreen: mac simple fullscreen
- [missing] window::Window::toggle_simple_fullscreen: mac simple fullscreen
- [missing] window::Window::titlebar_double_click: mac titlebar action; trait default on Windows
- [missing] window::Window::set_exclusive_zone: Wayland layer shell; trait default on Windows

## 4. Element state, id stack and rem/content-mask stacks
Immediate-mode element phase API; C3 uses a retained Tree with explicit keys, so most are design gaps, but ports of Zed elements rely on them.

- [missing] window::Window::use_state: no keyed per-element state hook
- [missing] window::Window::use_keyed_state: no keyed state with explicit key
- [missing] window::Window::with_element_state: no element state store
- [missing] window::Window::with_optional_element_state: no optional element state
- [missing] window::Window::with_global_id: no global element id accumulation
- [missing] window::Window::with_id: no id stack push
- [missing] window::Window::with_element_namespace: no namespace stack
- [missing] window::Window::set_view_id: no per-paint view id stack
- [missing] window::Window::current_view: no current view id during paint
- [missing] window::Window::element_offset: no offset stack
- [missing] window::Window::with_element_offset: no offset stack
- [missing] window::Window::with_absolute_element_offset: no offset stack
- [missing] window::Window::content_mask: no mask value; clipping is internal
- [missing] window::Window::with_content_mask: no mask stack
- [missing] window::ContentMask::scale: no ContentMask value
- [missing] window::ContentMask::intersect: no ContentMask value
- [missing] window::ElementId::named_usize: no (name, index) element id; Key = ulong
- [partial] window::Window::rem_size: partial; only root em size default
- [missing] window::Window::set_rem_size: no per-window rem setter
- [missing] window::Window::with_rem_size: no scoped rem override
- [partial] window::Window::text_style: partial; only root default and TextRefinement.resolve
- [missing] window::Window::with_text_style: no text-style stack
- [partial] window::Window::text_system: partial; paint-scoped Frame.text_system only
- [missing] window::Window::line_height: no window line-height helper
- [missing] window::Window::transact: no transaction scope
- [partial] window::Window::defer: partial; Context deferred covers App, not draw-phase defer
- [missing] window::Window::with_image_cache: no image-cache scope
- [missing] window::Window::request_autoscroll: no autoscroll request
- [missing] window::Window::take_autoscroll: no autoscroll read

## 5. Input state, key dispatch and text input (IME)
Text editors and key-driven apps; partials already carry the core path.

- [missing] window::Window::modifiers: no live modifier query on Window (input events carry them)
- [missing] window::Window::capslock: no caps-lock query
- [missing] window::Window::last_input_was_keyboard: no input-modality query
- [missing] window::Window::last_input_was_touch: no input-modality query
- [missing] window::Window::keystroke_text_for: no localized keystroke label helper
- [partial] window::Window::dispatch_keystroke: partial; synthetic key via Tree.dispatch, no Window call
- [partial] window::Window::on_key_event: partial; typed listeners with phase, no raw closure
- [partial] window::Window::on_mouse_event: partial; typed listeners with phase, no raw closure
- [partial] window::Window::on_modifiers_changed: partial; element listener only
- [partial] window::Window::notify_text_input_changed: partial; Host.sync_text_input
- [partial] window::Window::notify_text_selection_changed: partial; Host.sync_text_input
- [partial] window::Window::invalidate_character_coordinates: partial; sync only through Host
- [missing] window::Window::show_character_palette: no emoji panel
- [missing] window::Window::request_virtual_keyboard: touch keyboard
- [missing] window::Window::dismiss_virtual_keyboard: touch keyboard
- [missing] window::Window::set_touch_prediction_enabled: touch
- [missing] window::Window::touch_prediction_enabled: touch

## 6. Actions and keymap
Command palette, menus and shortcut hints need lookup APIs; copied-value forms exist on NamedKeymap.

- [partial] app::App::bind_keys: partial; NamedKeymap is caller-owned, no App-wide keymap
- [partial] app::App::key_bindings: partial; no App keymap getter
- [partial] app::App::clear_key_bindings: partial; NamedKeymap.clear
- [partial] window::Window::bindings_for_action: partial; needs committed-scope Window wrapper
- [partial] window::Window::bindings_for_action_in: partial; no FocusHandle scoped form
- [partial] window::Window::bindings_for_action_in_context: partial; explicit ScopePath form
- [partial] window::Window::highest_precedence_binding_for_action: partial; no Window wrapper
- [partial] window::Window::highest_precedence_binding_for_action_in: partial
- [partial] window::Window::highest_precedence_binding_for_action_in_context: partial
- [partial] window::Window::possible_bindings_for_input: partial
- [partial] window::Window::context_stack: partial; Tree.key_contexts only
- [missing] window::Window::available_actions: no list of all available actions at focus
- [partial] window::Window::is_action_available: partial; typed/numeric App route only
- [partial] window::Window::is_action_available_in: partial
- [partial] window::Window::dispatch_action: partial; Window-scoped typed dispatch exists, no dyn Action
- [partial] app::App::dispatch_action: partial; numeric and typed alternatives
- [partial] app::App::is_action_available: partial
- [partial] app::App::on_action: partial; keyed by ui::Action, not TypeId
- [partial] app::App::active_window: partial; native-active selection, no focus fallbacks
- [partial] app::App::action_schemas: partial; caller-supplied schema JSON, no generator
- [partial] app::App::build_action: partial; strict JSON builders, no derive

## 7. Paint primitives and pixel snapping
Needed for custom elements; most reachable through CustomContext, gaps in lower-level helpers.

- [missing] window::Window::paint_layer: no layer/stacking scope
- [missing] window::Window::paint_glyph: no direct glyph paint (shaped text path only)
- [partial] window::Window::paint_emoji: no direct color-glyph paint
- [missing] window::Window::paint_strikethrough: no strikethrough primitive
- [partial] window::Window::paint_underline: partial; CustomContext.underline
- [partial] window::Window::paint_underline_with_exclusions: partial; glyph exclusions in text path
- [partial] window::Window::paint_image: no direct image paint beyond elements
- [partial] window::Window::paint_svg: partial; svg frame element path
- [partial] window::Window::underline_bounds: partial; internal
- [partial] window::Window::pixel_snap: partial; fractional-scale snapping exists in layout/device
- [partial] window::Window::pixel_snap_f64: partial
- [partial] window::Window::pixel_snap_point: partial
- [partial] window::Window::pixel_snap_bounds: partial

## 8. Assets and images
Image/svg apps; C3 has explicit sources and per-type caches instead of a generic Asset trait.

- [missing] window::Window::use_asset: no async Asset loader with cache
- [missing] window::Window::get_asset: no Asset cache get
- [missing] app::App::fetch_asset: no generic Asset fetch
- [missing] app::App::remove_asset: no cache removal
- [missing] window::Window::drop_image: no window texture eviction
- [partial] app::App::drop_image: partial; image::Owner.release only

## 9. App lifecycle, platform services (Windows implemented in pinned)
Notifications, identity, power and restart are real on pinned Windows.

- [missing] app::App::set_app_identity: no AppUserModelID; toast/jump-list identity
- [missing] app::App::show_system_notification: no toast notifications
- [missing] app::App::dismiss_system_notification: no toast notifications
- [missing] app::App::on_system_notification_response: no toast response
- [missing] app::App::restart: no restart service
- [missing] app::App::set_restart_path: no restart service
- [missing] app::App::on_app_restart: no restart callback
- [missing] app::App::set_quit_mode: no QuitMode (last-window-closed policy)
- [missing] app::Application::with_quit_mode: no QuitMode
- [missing] app::Application::with_restart_arguments: no restart
- [missing] app::App::prevent_idle_sleep: no power request
- [missing] app::App::power_mode: no low-power query
- [missing] app::App::thermal_state: constant Nominal on Windows
- [missing] app::App::on_thermal_state_change: no-op on Windows
- [missing] app::App::platform_info: no PlatformInfo
- [missing] app::App::should_auto_hide_scrollbars: no overlay scrollbar setting query
- [missing] app::App::set_window_appearance: no app-wide appearance override
- [partial] app::App::set_text_rendering_mode: partial; per element only
- [partial] app::App::text_rendering_mode: partial; per element only
- [missing] app::App::register_url_scheme: unimplemented on pinned Windows
- [missing] app::Application::on_open_urls: no launch-URL callback
- [missing] app::Application::on_reopen: no reopen callback
- [partial] app::App::on_window_closed: partial; per-window observation only
- [partial] app::App::open_window: partial; Host.open(root,title,w,h)
- [partial] app::App::refresh_windows: partial; per-window refresh plus App.invalidate
- [missing] app::App::window_stack: no z-order list
- [missing] app::App::activate: Windows empty body; per-window ACTIVATE exists
- [missing] app::App::hide: Windows empty body
- [missing] app::App::hide_other_apps: unimplemented on pinned Windows
- [missing] app::App::unhide_other_apps: unimplemented on pinned Windows
- [missing] app::App::observe_displays: no App-level display topology observer
- [partial] app::App::on_keyboard_layout_change: partial; KEYBOARD_LAYOUT input event only
- [partial] app::App::button_layout: partial; change notification only
- [partial] app::App::text_system: partial; binding only
- [partial] app::Application::text_system: partial; binding only
- [partial] app::Application::new_inaccessible: partial; per-window install
- [partial] app::App::read_from_clipboard_async: partial; sync only
- [missing] app::App::set_prompt_builder: native prompts only
- [missing] app::App::reset_prompt_builder: native prompts only
- [missing] app::App::add_recent_document: no recent documents
- [missing] app::App::update_jump_list: no jump list
- [missing] app::App::set_dock_menu: no taskbar/dock menu
- [missing] app::App::perform_dock_menu_action: no taskbar/dock menu
- [missing] app::App::cursor_hide_mode: no CursorHideMode
- [missing] app::App::set_cursor_hide_mode: no CursorHideMode
- [missing] app::App::on_app_lifecycle: no lifecycle phases
- [missing] app::App::on_memory_warning: no-op on Windows
- [missing] app::App::http_client: no HttpClient
- [missing] app::App::set_http_client: no HttpClient
- [missing] app::Application::with_http_client: no HttpClient
- [missing] app::App::init_colors: no default colors global
- [missing] app::App::is_screen_capture_supported: no capture
- [missing] app::App::screen_capture_sources: no capture
- [missing] app::App::compositor_name: trait default on Windows
- [missing] app::App::graphical_environment: diagnostics only
- [missing] app::App::path_for_auxiliary_executable: no lookup
- [missing] app::Application::path_for_auxiliary_executable: no lookup
- [missing] app::App::request_windowing: Wayland/X11 choice
- [missing] app::Application::with_windowing: Wayland/X11 choice
- [missing] app::App::set_activation_policy: mac activation policy
- [missing] app::Application::run_embedded: no embedded run
- [missing] app::App::is_test: no test-mode flag
- [missing] app::App::get_name: debug/test diagnostics

## 10. Window-level platform and diagnostics
Lower value on Windows, or developer-only.

- [missing] window::Window::gpu_specs: no GPU adapter info query
- [missing] window::Window::play_system_bell: no system sound
- [missing] window::Window::has_active_prompt: no active-prompt query
- [missing] window::Window::debug_a11y_tree_json: no accessibility tree dump
- [partial] window::Window::on_a11y_action: partial; Host drain/handlers, no listener closure
- [partial] window::Window::is_a11y_enabled: partial; ProviderStatus via Host
- [partial] window::Window::is_a11y_active: partial; ProviderStatus via Host
- [missing] window::Window::frame_duration_snapshot: no frame timing snapshot
- [missing] window::Window::input_latency_snapshot: no input latency snapshot
- [missing] window::Window::debug_frame_overlay_mode: no frame overlay
- [missing] window::Window::set_debug_frame_overlay_mode: no frame overlay
- [missing] window::Window::cycle_debug_frame_overlay_mode: no frame overlay
- [missing] window::Window::reset_debug_frame_overlay_stats: no frame overlay
- [missing] window::Window::toggle_inspector: inspector feature
- [missing] window::Window::is_inspector_picking: inspector feature
- [missing] window::Window::with_inspector_state: inspector feature
- [missing] window::Window::insert_inspector_hitbox: inspector feature
- [missing] app::App::register_inspector_element: inspector feature
- [missing] app::App::set_inspector_renderer: inspector feature
- [missing] app::App::foreground_journal: profiler feature
- [missing] app::App::start_hang_monitor: profiler feature

## 11. macOS native window tabs (no Windows effect)
Types are not cfg-gated in pinned source but only macOS drives them.

- [missing] window::Window::tabbed_windows: mac tabs
- [missing] window::Window::tab_bar_visible: mac tabs
- [missing] window::Window::merge_all_windows: mac tabs
- [missing] window::Window::move_tab_to_new_window: mac tabs
- [missing] window::Window::toggle_window_tab_overview: mac tabs
- [missing] window::Window::set_tabbing_identifier: mac tabs
- [missing] app::SystemWindowTab::new: mac tabs
- [missing] app::SystemWindowTabController::new: mac tabs
- [missing] app::SystemWindowTabController::init: mac tabs
- [missing] app::SystemWindowTabController::tab_groups: mac tabs
- [missing] app::SystemWindowTabController::tabs: mac tabs
- [missing] app::SystemWindowTabController::init_visible: mac tabs
- [missing] app::SystemWindowTabController::is_visible: mac tabs
- [missing] app::SystemWindowTabController::set_visible: mac tabs
- [missing] app::SystemWindowTabController::update_last_active: mac tabs
- [missing] app::SystemWindowTabController::update_tab_position: mac tabs
- [missing] app::SystemWindowTabController::update_tab_title: mac tabs
- [missing] app::SystemWindowTabController::add_tab: mac tabs
- [missing] app::SystemWindowTabController::remove_tab: mac tabs
- [missing] app::SystemWindowTabController::move_tab_to_new_window: mac tabs
- [missing] app::SystemWindowTabController::merge_all_windows: mac tabs
- [missing] app::SystemWindowTabController::select_next_tab: mac tabs
- [missing] app::SystemWindowTabController::select_previous_tab: mac tabs
- [missing] app::SystemWindowTabController::get_next_tab_group_window: mac tabs
- [missing] app::SystemWindowTabController::get_prev_tab_group_window: mac tabs

Totals: 180 missing, 60 partial.
