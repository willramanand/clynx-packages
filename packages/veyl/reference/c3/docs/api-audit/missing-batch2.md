# API audit batch 2: missing and partial items

Scope: gpui::elements::div, gpui::styled, gpui::geometry and gpui::platform methods reviewed in batch 2 (pinned f0d896f2). Source of truth is config/api-parity-map.json; this list is a ranking only. No C3 build or runtime qualification was run for this audit.
Ranked by importance for a Windows GPUI app, highest first. One line each: status, item, gap. Items of identical shape on several owners (Interactivity, InteractiveElement, StatefulInteractiveElement) are listed once per owner.

## 1. Hover, active and focus-driven styling, tooltips, mouse exit and out events
Hover cards, tooltips, pressed/focus states and outside-click dismissal are baseline desktop widget behavior; C3 has colour-only hover/pressed/focus.

- [missing] elements::div::InteractiveElement::drag_over: no group() name or group_hover/active/drag_over styling
- [missing] elements::div::InteractiveElement::focus_visible: no in_focus / focus_visible style states
- [missing] elements::div::InteractiveElement::group: no group() name or group_hover/active/drag_over styling
- [missing] elements::div::InteractiveElement::group_drag_over: no group() name or group_hover/active/drag_over styling
- [missing] elements::div::InteractiveElement::group_hover: no group() name or group_hover/active/drag_over styling
- [missing] elements::div::InteractiveElement::in_focus: no in_focus / focus_visible style states
- [missing] elements::div::InteractiveElement::on_mouse_down_out: no click-outside listener (popover/menu dismissal needs it)
- [missing] elements::div::InteractiveElement::on_mouse_exit: no per-element mouse-exit listener
- [missing] elements::div::InteractiveElement::on_mouse_up_out: no click-outside listener (popover/menu dismissal needs it)
- [missing] elements::div::Interactivity::hover_listener_mode: no on_hover listener / tooltip / hover-delay API
- [missing] elements::div::Interactivity::hoverable_tooltip: no on_hover listener / tooltip / hover-delay API
- [missing] elements::div::Interactivity::on_hover: no on_hover listener / tooltip / hover-delay API
- [missing] elements::div::Interactivity::on_mouse_down_out: no click-outside listener (popover/menu dismissal needs it)
- [missing] elements::div::Interactivity::on_mouse_exit: no per-element mouse-exit listener
- [missing] elements::div::Interactivity::on_mouse_up_out: no click-outside listener (popover/menu dismissal needs it)
- [missing] elements::div::Interactivity::tooltip: no on_hover listener / tooltip / hover-delay API
- [missing] elements::div::Interactivity::tooltip_show_delay: no on_hover listener / tooltip / hover-delay API
- [missing] elements::div::StatefulInteractiveElement::group_active: no group() name or group_hover/active/drag_over styling
- [missing] elements::div::StatefulInteractiveElement::hover_listener_mode: no on_hover listener / tooltip / hover-delay API
- [missing] elements::div::StatefulInteractiveElement::hoverable_tooltip: no on_hover listener / tooltip / hover-delay API
- [missing] elements::div::StatefulInteractiveElement::on_hover: no on_hover listener / tooltip / hover-delay API
- [missing] elements::div::StatefulInteractiveElement::tooltip: no on_hover listener / tooltip / hover-delay API
- [missing] elements::div::StatefulInteractiveElement::tooltip_show_delay: no on_hover listener / tooltip / hover-delay API
- [partial] elements::div::InteractiveElement::capture_any_mouse_down: any-button down/up constructors exist but their own paths are untested
- [partial] elements::div::InteractiveElement::capture_any_mouse_up: any-button down/up constructors exist but their own paths are untested
- [partial] elements::div::InteractiveElement::focus: focus style is ring colour only; no refinement closure
- [partial] elements::div::InteractiveElement::hover: hover is background colour only; no refinement of other style fields
- [partial] elements::div::InteractiveElement::on_any_mouse_down: any-button down/up constructors exist but their own paths are untested
- [partial] elements::div::Interactivity::capture_any_mouse_down: any-button down/up constructors exist but their own paths are untested
- [partial] elements::div::Interactivity::capture_any_mouse_up: any-button down/up constructors exist but their own paths are untested
- [partial] elements::div::Interactivity::on_any_mouse_down: any-button down/up constructors exist but their own paths are untested
- [partial] elements::div::StatefulInteractiveElement::active: active is pressed background only; no refinement of other style fields

## 2. Element identity, groups, tab order, occlusion and debug hooks
Stateful elements, group styling and mouse occlusion underpin menus, popovers and overlays.

- [missing] elements::div::InteractiveElement::block_mouse_except_scroll: no hitbox occlusion (overlay input blocking)
- [missing] elements::div::InteractiveElement::id: no .id() element state key (Stateful split)
- [missing] elements::div::InteractiveElement::occlude: no hitbox occlusion (overlay input blocking)
- [missing] elements::div::Interactivity::block_mouse_except_scroll: no hitbox occlusion (overlay input blocking)
- [missing] elements::div::Interactivity::occlude_mouse: no hitbox occlusion (overlay input blocking)
- [missing] elements::div::Interactivity::source_location: no element source-location (inspector) facility
- [partial] elements::div::InteractiveElement::on_boxed_action: no boxed dyn Action with fields; id-only on_action plus typed delivery
- [partial] elements::div::InteractiveElement::tab_index: tab_stop/tab_index set on FocusHandle, not Element builders
- [partial] elements::div::InteractiveElement::tab_stop: tab_stop/tab_index set on FocusHandle, not Element builders
- [partial] elements::div::Interactivity::on_boxed_action: no boxed dyn Action with fields; id-only on_action plus typed delivery

## 3. Accessibility authoring on elements
Windows UIA coverage comes from typed Semantics sources; gaps are authoring conveniences and synthetic children.

- [partial] elements::div::StatefulInteractiveElement::a11y_synthetic_children: no author synthetic-children hook (editor-only synthetic run)
- [partial] elements::div::StatefulInteractiveElement::aria_column_count: set-position and column index/count properties modelled but untested; no Element method
- [partial] elements::div::StatefulInteractiveElement::aria_column_index: set-position and column index/count properties modelled but untested; no Element method
- [partial] elements::div::StatefulInteractiveElement::aria_position_in_set: set-position and column index/count properties modelled but untested; no Element method
- [partial] elements::div::StatefulInteractiveElement::aria_size_of_set: set-position and column index/count properties modelled but untested; no Element method

## 4. Scrolling: overflow, anchors and handle queries
Scrollable panes, lists and reveal-on-focus need these; C3 has a leased ScrollHandle registry.

- [missing] elements::div::ScrollAnchor::for_handle: no element-bound ScrollAnchor (scroll to non-child element target)
- [missing] elements::div::StatefulInteractiveElement::anchor_scroll: no element-bound ScrollAnchor (scroll to non-child element target)
- [missing] elements::div::StatefulInteractiveElement::restrict_scroll_to_axis: no restrict_scroll_to_axis (diagonal wheel gets both axes)
- [partial] elements::div::ScrollAnchor::scroll_to: scroll-to-anchor only via ScrollHandle.reveal(ElementId); no ScrollAnchor object

## 5. Gestures, pressure, drag payloads and window-control areas
Touch/trackpad gestures, external drag payloads and per-element caption areas.

- [missing] elements::div::InteractiveElement::capture_mouse_pressure: no mouse-pressure event or listener kind (macOS force touch)
- [missing] elements::div::InteractiveElement::capture_pinch: no pinch/back-gesture event or listener
- [missing] elements::div::InteractiveElement::on_back_gesture: no pinch/back-gesture event or listener
- [missing] elements::div::InteractiveElement::on_mouse_pressure: no mouse-pressure event or listener kind (macOS force touch)
- [missing] elements::div::InteractiveElement::on_pinch: no pinch/back-gesture event or listener
- [missing] elements::div::InteractiveElement::window_control_area: no per-element window control area (drag/min/max/close regions)
- [missing] elements::div::Interactivity::capture_mouse_pressure: no mouse-pressure event or listener kind (macOS force touch)
- [missing] elements::div::Interactivity::capture_pinch: no pinch/back-gesture event or listener
- [missing] elements::div::Interactivity::external_drag_payload: no external drag-payload resolver (only ExternalPaths via on_file_drop)
- [missing] elements::div::Interactivity::on_back_gesture: no pinch/back-gesture event or listener
- [missing] elements::div::Interactivity::on_mouse_pressure: no mouse-pressure event or listener kind (macOS force touch)
- [missing] elements::div::Interactivity::on_pinch: no pinch/back-gesture event or listener
- [missing] elements::div::Interactivity::window_control_area: no per-element window control area (drag/min/max/close regions)
- [missing] elements::div::StatefulInteractiveElement::external_drag_payload: no external drag-payload resolver (only ExternalPaths via on_file_drop)
- [partial] elements::div::DragMoveEvent::dragged_item: no &dyn Any dragged_item; typed Ref only

## 6. Styled and style-refinement builders
Fluent style authoring: C3 has Refinement/TextRefinement and typed builders, not the full Tailwind-like Styled surface.

- [partial] styled::Styled::bg: bg takes Color only; gradient separate; no pattern fill on Element
- [partial] styled::Styled::col_span_full: no col_span_full/row_span_full builder; negative end line untested
- [partial] styled::Styled::content_normal: no content_normal (cannot clear align_content on an Element)
- [partial] styled::Styled::flex_1: no flex_1/auto/initial/none shorthand; compose grow+shrink+flex_basis
- [partial] styled::Styled::flex_auto: no flex_1/auto/initial/none shorthand; compose grow+shrink+flex_basis
- [partial] styled::Styled::flex_initial: no flex_1/auto/initial/none shorthand; compose grow+shrink+flex_basis
- [partial] styled::Styled::flex_none: no flex_1/auto/initial/none shorthand; compose grow+shrink+flex_basis
- [partial] styled::Styled::items_baseline: no baseline alignment on Element.align/align_self (layout engine supports it)
- [partial] styled::Styled::justify_around: no justify space-around / space-evenly on Element.justify
- [partial] styled::Styled::justify_evenly: no justify space-around / space-evenly on Element.justify
- [partial] styled::Styled::row_span_full: no col_span_full/row_span_full builder; negative end line untested
- [partial] styled::Styled::self_baseline: no baseline alignment on Element.align/align_self (layout engine supports it)

## 7. Geometry value operations
Rust generic Point/Size/Bounds/Edges/Corners helpers; C3 has concrete float/ui value types.

- [missing] geometry::AbsoluteLength::is_zero: no AbsoluteLength is_zero/to_rems helpers
- [missing] geometry::AbsoluteLength::to_rems: no AbsoluteLength is_zero/to_rems helpers
- [missing] geometry::Along::along: no Along trait for per-axis get/apply
- [missing] geometry::Along::apply_along: no Along trait for per-axis get/apply
- [missing] geometry::Anchor::is_bottom: no Anchor methods (opposite/other_side_along/is_center/is_bottom); flip() is private in ui::anchored
- [missing] geometry::Anchor::is_center: no Anchor methods (opposite/other_side_along/is_center/is_bottom); flip() is private in ui::anchored
- [missing] geometry::Anchor::opposite: no Anchor methods (opposite/other_side_along/is_center/is_bottom); flip() is private in ui::anchored
- [missing] geometry::Anchor::other_side_along: no Anchor methods (opposite/other_side_along/is_center/is_bottom); flip() is private in ui::anchored
- [missing] geometry::Axis::invert: no Axis value type with invert (only ScrollAxis enum without ops)
- [missing] geometry::Bounds::bottom: no Rect helpers for corner/edge points, union, inset/dilate/extend, space_within, localize, is_empty, map; anchored corner()/from_anchor() are private
- [missing] geometry::Bounds::bottom_center: no Rect helpers for corner/edge points, union, inset/dilate/extend, space_within, localize, is_empty, map; anchored corner()/from_anchor() are private
- [missing] geometry::Bounds::bottom_left: no Rect helpers for corner/edge points, union, inset/dilate/extend, space_within, localize, is_empty, map; anchored corner()/from_anchor() are private
- [missing] geometry::Bounds::bottom_right: no Rect helpers for corner/edge points, union, inset/dilate/extend, space_within, localize, is_empty, map; anchored corner()/from_anchor() are private
- [missing] geometry::Bounds::center: no Rect helpers for corner/edge points, union, inset/dilate/extend, space_within, localize, is_empty, map; anchored corner()/from_anchor() are private
- [missing] geometry::Bounds::centered_at: no Rect helpers for corner/edge points, union, inset/dilate/extend, space_within, localize, is_empty, map; anchored corner()/from_anchor() are private
- [missing] geometry::Bounds::corner: no Rect helpers for corner/edge points, union, inset/dilate/extend, space_within, localize, is_empty, map; anchored corner()/from_anchor() are private
- [missing] geometry::Bounds::dilate: no Rect helpers for corner/edge points, union, inset/dilate/extend, space_within, localize, is_empty, map; anchored corner()/from_anchor() are private
- [missing] geometry::Bounds::extend: no Rect helpers for corner/edge points, union, inset/dilate/extend, space_within, localize, is_empty, map; anchored corner()/from_anchor() are private
- [missing] geometry::Bounds::from_anchor_and_size: no Rect helpers for corner/edge points, union, inset/dilate/extend, space_within, localize, is_empty, map; anchored corner()/from_anchor() are private
- [missing] geometry::Bounds::from_corners: no Rect helpers for corner/edge points, union, inset/dilate/extend, space_within, localize, is_empty, map; anchored corner()/from_anchor() are private
- [missing] geometry::Bounds::half_perimeter: no Rect helpers for corner/edge points, union, inset/dilate/extend, space_within, localize, is_empty, map; anchored corner()/from_anchor() are private
- [missing] geometry::Bounds::inset: no Rect helpers for corner/edge points, union, inset/dilate/extend, space_within, localize, is_empty, map; anchored corner()/from_anchor() are private
- [missing] geometry::Bounds::is_contained_within: no Rect helpers for corner/edge points, union, inset/dilate/extend, space_within, localize, is_empty, map; anchored corner()/from_anchor() are private
- [missing] geometry::Bounds::is_empty: no Rect helpers for corner/edge points, union, inset/dilate/extend, space_within, localize, is_empty, map; anchored corner()/from_anchor() are private
- [missing] geometry::Bounds::left_center: no Rect helpers for corner/edge points, union, inset/dilate/extend, space_within, localize, is_empty, map; anchored corner()/from_anchor() are private
- [missing] geometry::Bounds::localize: no Rect helpers for corner/edge points, union, inset/dilate/extend, space_within, localize, is_empty, map; anchored corner()/from_anchor() are private
- [missing] geometry::Bounds::map: no Rect helpers for corner/edge points, union, inset/dilate/extend, space_within, localize, is_empty, map; anchored corner()/from_anchor() are private
- [missing] geometry::Bounds::map_origin: no Rect helpers for corner/edge points, union, inset/dilate/extend, space_within, localize, is_empty, map; anchored corner()/from_anchor() are private
- [missing] geometry::Bounds::map_size: no Rect helpers for corner/edge points, union, inset/dilate/extend, space_within, localize, is_empty, map; anchored corner()/from_anchor() are private
- [missing] geometry::Bounds::right: no Rect helpers for corner/edge points, union, inset/dilate/extend, space_within, localize, is_empty, map; anchored corner()/from_anchor() are private
- [missing] geometry::Bounds::right_center: no Rect helpers for corner/edge points, union, inset/dilate/extend, space_within, localize, is_empty, map; anchored corner()/from_anchor() are private
- [missing] geometry::Bounds::scale: no public Bounds scale/to_pixels/to_device_pixels
- [missing] geometry::Bounds::space_within: no Rect helpers for corner/edge points, union, inset/dilate/extend, space_within, localize, is_empty, map; anchored corner()/from_anchor() are private
- [missing] geometry::Bounds::to_device_pixels: no public Bounds scale/to_pixels/to_device_pixels
- [missing] geometry::Bounds::to_pixels: no public Bounds scale/to_pixels/to_device_pixels
- [missing] geometry::Bounds::top_center: no Rect helpers for corner/edge points, union, inset/dilate/extend, space_within, localize, is_empty, map; anchored corner()/from_anchor() are private
- [missing] geometry::Bounds::top_right: no Rect helpers for corner/edge points, union, inset/dilate/extend, space_within, localize, is_empty, map; anchored corner()/from_anchor() are private
- [missing] geometry::Bounds::union: no Rect helpers for corner/edge points, union, inset/dilate/extend, space_within, localize, is_empty, map; anchored corner()/from_anchor() are private
- [missing] geometry::Corners::all: no Corners helpers (all/to_pixels/scale/max/map)
- [missing] geometry::Corners::map: no Corners helpers (all/to_pixels/scale/max/map)
- [missing] geometry::Corners::max: no Corners helpers (all/to_pixels/scale/max/map)
- [missing] geometry::Corners::scale: no Corners helpers (all/to_pixels/scale/max/map)
- [missing] geometry::Corners::to_pixels: no Corners helpers (all/to_pixels/scale/max/map)
- [missing] geometry::DevicePixels::to_bytes: no DevicePixels::to_bytes
- [missing] geometry::Edges::all: no Edges helpers (all/zero/auto/map/any/max/scale); only plain structs anchored::Edges, MetricEdges, DimensionEdges
- [missing] geometry::Edges::any: no Edges helpers (all/zero/auto/map/any/max/scale); only plain structs anchored::Edges, MetricEdges, DimensionEdges
- [missing] geometry::Edges::auto: no Edges helpers (all/zero/auto/map/any/max/scale); only plain structs anchored::Edges, MetricEdges, DimensionEdges
- [missing] geometry::Edges::map: no Edges helpers (all/zero/auto/map/any/max/scale); only plain structs anchored::Edges, MetricEdges, DimensionEdges
- [missing] geometry::Edges::max: no Edges helpers (all/zero/auto/map/any/max/scale); only plain structs anchored::Edges, MetricEdges, DimensionEdges
- [missing] geometry::Edges::scale: no Edges helpers (all/zero/auto/map/any/max/scale); only plain structs anchored::Edges, MetricEdges, DimensionEdges
- [missing] geometry::Edges::zero: no Edges helpers (all/zero/auto/map/any/max/scale); only plain structs anchored::Edges, MetricEdges, DimensionEdges
- [missing] geometry::Edges::zero: no Edges helpers (all/zero/auto/map/any/max/scale); only plain structs anchored::Edges, MetricEdges, DimensionEdges
- [missing] geometry::Edges::zero: no Edges helpers (all/zero/auto/map/any/max/scale); only plain structs anchored::Edges, MetricEdges, DimensionEdges
- [missing] geometry::Half::half: no Half trait
- [missing] geometry::IsZero::is_zero: no IsZero trait
- [missing] geometry::Pixels::scale: no Pixels::scale to ScaledPixels
- [missing] geometry::Point::clamp: no Point arithmetic helpers (map/scale/magnitude/relative_to/max/min/clamp)
- [missing] geometry::Point::magnitude: no Point arithmetic helpers (map/scale/magnitude/relative_to/max/min/clamp)
- [missing] geometry::Point::map: no Point arithmetic helpers (map/scale/magnitude/relative_to/max/min/clamp)
- [missing] geometry::Point::max: no Point arithmetic helpers (map/scale/magnitude/relative_to/max/min/clamp)
- [missing] geometry::Point::min: no Point arithmetic helpers (map/scale/magnitude/relative_to/max/min/clamp)
- [missing] geometry::Point::relative_to: no Point arithmetic helpers (map/scale/magnitude/relative_to/max/min/clamp)
- [missing] geometry::Point::scale: no Point arithmetic helpers (map/scale/magnitude/relative_to/max/min/clamp)
- [missing] geometry::Rems::from_pixels: no Rems::from_pixels(length, window)
- [missing] geometry::Size::center: no Size helpers (map/center/scale/max/min)
- [missing] geometry::Size::map: no Size helpers (map/center/scale/max/min)
- [missing] geometry::Size::max: no Size helpers (map/center/scale/max/min)
- [missing] geometry::Size::min: no Size helpers (map/center/scale/max/min)
- [missing] geometry::Size::scale: no Size helpers (map/center/scale/max/min)
- [missing] geometry::Size::to_device_pixels: no public Size to_pixels / to_device_pixels (layout resolves internally)
- [missing] geometry::Size::to_pixels: no public Size to_pixels / to_device_pixels (layout resolves internally)
- [partial] geometry::AbsoluteLength::to_pixels: rem/length to_pixels only inside layout resolve; no public conversion
- [partial] geometry::Bounds::intersects: no Bounds::intersects bool (derive from Rect.intersection)
- [partial] geometry::Corners::corner: corner lookup by quadrant sign only; no Anchor lookup
- [partial] geometry::DefiniteLength::to_pixels: rem/length to_pixels only inside layout resolve; no public conversion
- [partial] geometry::Edges::to_pixels: edge to_pixels only inside layout resolve; no public conversion
- [partial] geometry::Edges::to_pixels: edge to_pixels only inside layout resolve; no public conversion
- [partial] geometry::Rems::to_pixels: rem/length to_pixels only inside layout resolve; no public conversion
- [partial] geometry::Size::auto: no Size::full/auto constructors; compose percent(1) / zero Dimensions
- [partial] geometry::Size::full: no Size::full/auto constructors; compose percent(1) / zero Dimensions

## 8. Platform traits, Windows services and input handler
Windows host services (notifications, restart, power, URLs, jump list, attention), window queries, IME handler requests, clipboard/image values. Ranked within the tier: most visible app features first.

- [missing] platform::Platform::dismiss_system_notification: no system (toast) notifications
- [missing] platform::Platform::on_system_notification_response: no system (toast) notifications
- [missing] platform::Platform::restart: no Platform::restart (relaunch the app with args)
- [missing] platform::Platform::set_app_identity: no set_app_identity (AppUserModelID for notifications and taskbar grouping)
- [missing] platform::Platform::show_system_notification: no system (toast) notifications
- [missing] platform::InputHandler::paste: no input-handler paste(ClipboardItem) entry point
- [missing] platform::InputHandler::set_selected_text_range: no set_selected_text_range request
- [missing] platform::InputHandler::text_input_editable_range: no text_input_editable_range request
- [missing] platform::InputHandler::text_length_utf16: no text_length_utf16 request
- [missing] platform::Platform::on_open_urls: no on_open_urls (deep-link delivery to a running app)
- [missing] platform::Platform::perform_dock_menu_action: no taskbar jump-list tasks (dock menu) or perform_dock_menu_action
- [missing] platform::Platform::register_url_scheme: no register_url_scheme
- [missing] platform::Platform::set_dock_menu: no taskbar jump-list tasks (dock menu) or perform_dock_menu_action
- [missing] platform::Platform::update_jump_list: no Windows jump list (update_jump_list)
- [missing] platform::PlatformInputHandler::paste: no input-handler paste(ClipboardItem) entry point
- [missing] platform::PlatformInputHandler::set_selected_text_range: no set_selected_text_range request
- [missing] platform::PlatformInputHandler::text_input_editable_range: no text_input_editable_range request
- [missing] platform::PlatformInputHandler::text_length_utf16: no text_length_utf16 request
- [missing] platform::PlatformWindow::play_system_bell: no play_system_bell
- [missing] platform::PlatformWindow::request_attention: no request_attention (taskbar flash)
- [missing] platform::ActivityGuard::new: no ActivityGuard (release-on-drop guard for idle-sleep prevention)
- [missing] platform::ActivityGuard::noop: no ActivityGuard (release-on-drop guard for idle-sleep prevention)
- [missing] platform::InputHandler::prefers_ime_for_printable_keys: no prefers_ime_for_printable_keys request
- [missing] platform::Platform::on_keyboard_layout_change: no on_keyboard_layout_change callback
- [missing] platform::Platform::on_power_mode_change: no power_mode (low-power/battery saver) query or change callback
- [missing] platform::Platform::on_thermal_state_change: no thermal state / change callback
- [missing] platform::Platform::power_mode: no power_mode (low-power/battery saver) query or change callback
- [missing] platform::Platform::prevent_idle_sleep: no prevent_idle_sleep (keep display/system awake during playback or long work)
- [missing] platform::Platform::should_auto_hide_scrollbars: no should_auto_hide_scrollbars system preference
- [missing] platform::Platform::thermal_state: no thermal state / change callback
- [missing] platform::PlatformInputHandler::query_prefers_ime_for_printable_keys: no prefers_ime_for_printable_keys request
- [missing] platform::PlatformWindow::capslock: no polled mouse_position / modifiers / capslock on the window
- [missing] platform::PlatformWindow::is_hovered: no window hover status / on_hover_status_change
- [missing] platform::PlatformWindow::modifiers: no polled mouse_position / modifiers / capslock on the window
- [missing] platform::PlatformWindow::mouse_position: no polled mouse_position / modifiers / capslock on the window
- [missing] platform::PlatformWindow::on_hover_status_change: no window hover status / on_hover_status_change
- [partial] platform::Platform::set_menus: menu model stored and dispatched; no native Win32 app menu bar
- [partial] platform::PlatformWindow::on_hit_test_window_control: declarative ChromeLayout regions; no per-event window-control hit-test callback
- [missing] platform::Platform::path_for_auxiliary_executable: no path_for_auxiliary_executable
- [missing] platform::PlatformDisplay::default_bounds: no PlatformDisplay::default_bounds (centered default window rectangle)
- [missing] platform::PlatformDisplay::uuid: no stable display uuid
- [missing] platform::WindowBounds::centered: no WindowBounds::centered(size, display)
- [partial] platform::Platform::activate: window ACTIVATE only; no app-level activate(ignoring_other_apps)
- [partial] platform::Platform::background_executor: no BackgroundExecutor/ForegroundExecutor values (App-owned jobs and tasks only)
- [partial] platform::Platform::foreground_executor: no BackgroundExecutor/ForegroundExecutor values (App-owned jobs and tasks only)
- [partial] platform::Platform::on_displays_changed: no app-level displays-changed callback (per-window display notice only)
- [partial] platform::Platform::platform_info: Capabilities flags only; no PlatformInfo (OS name/version) value
- [partial] platform::Platform::read_from_clipboard_async: clipboard read is synchronous; no async read Task / ClipboardReadError
- [partial] platform::PlatformInputHandler::compute_ime_candidate_bounds: IME candidate bounds via text_caret; no named compute/selected bounds helpers
- [partial] platform::PlatformInputHandler::ime_candidate_bounds: IME candidate bounds via text_caret; no named compute/selected bounds helpers
- [partial] platform::PlatformInputHandler::selected_bounds: IME candidate bounds via text_caret; no named compute/selected bounds helpers
- [partial] platform::PlatformTextSystem::set_missing_glyph_sink: missing-glyph callback delivery exists; Windows sink is a no-op (no detection)
- [partial] platform::PlatformWindow::on_request_frame: FrameScheduler handles, not a per-window request-frame callback with RequestFrameOptions
- [partial] platform::PlatformWindow::set_input_handler: leased Handler registry; no per-window set/take handler pair
- [partial] platform::PlatformWindow::take_input_handler: leased Handler registry; no per-window set/take handler pair
- [missing] geometry::Bounds::centered: no Bounds::centered / maximized from a display (window placement helpers)
- [missing] geometry::Bounds::maximized: no Bounds::centered / maximized from a display (window placement helpers)
- [missing] platform::ImageFormat::extension: no ImageFormat mime_type/extension/from_mime_type helpers
- [missing] platform::ImageFormat::from_mime_type: no ImageFormat mime_type/extension/from_mime_type helpers
- [missing] platform::ImageFormat::mime_type: no ImageFormat mime_type/extension/from_mime_type helpers
- [missing] platform::PlatformInputHandler::dispatch_input: no dispatch_input fallback to dispatch typed text
- [missing] platform::PlatformInputHandler::focus_id: no PlatformInputHandler::focus_id
- [partial] platform::ClipboardItem::new_string_with_json_metadata: metadata is a plain String; no JSON-serializing constructor
- [partial] platform::Image::from_bytes: EncodedImage bytes for clipboard; no standalone Image::from_bytes
- [partial] platform::Image::get_render_image: decode via Item.decode_image into registry Owner; no Image render-image cache accessors
- [partial] platform::Image::to_image_data: decode via Item.decode_image into registry Owner; no Image render-image cache accessors
- [partial] platform::Image::use_render_image: decode via Item.decode_image into registry Owner; no Image render-image cache accessors
- [partial] platform::InputHandler::element_bounds: element bounds passed in requests, not queried
- [partial] platform::Platform::get_menus: menu snapshot is a flat MenuModel, not OwnedMenu
- [partial] platform::Platform::keyboard_mapper: mapping via Snapshot.map; no PlatformKeyboardMapper value
- [partial] platform::PlatformInputHandler::element_bounds: element bounds passed in requests, not queried
- [partial] platform::PlatformInputHandler::new: leased Handler publish; no PlatformInputHandler wrapper
- [partial] platform::PlatformInputHandler::query_accepts_focused_text_input: no focused-text-input accepts query beyond has_input_handler
- [partial] platform::PlatformWindow::gpu_specs: no GpuSpecs (adapter/driver info) query
- [partial] platform::PlatformWindow::on_close: release observers, not a window on_close once-callback
- [partial] platform::PlatformWindow::on_input: polled input batches; no on_input callback
- [missing] platform::ClipboardString::metadata_json: no JSON metadata helpers on clipboard text
- [missing] platform::ClipboardString::with_json_metadata: no JSON metadata helpers on clipboard text
- [missing] platform::Image::empty: no Image::empty / id / remove_asset
- [missing] platform::Image::id: no Image::empty / id / remove_asset
- [missing] platform::Image::remove_asset: no Image::empty / id / remove_asset
- [missing] platform::Platform::is_screen_capture_supported: no screen capture support query or sources
- [missing] platform::Platform::screen_capture_sources: no screen capture support query or sources
- [missing] platform::ScreenCaptureSource::metadata: no screen capture source/stream types
- [missing] platform::ScreenCaptureSource::stream: no screen capture source/stream types
- [missing] platform::ScreenCaptureStream::metadata: no screen capture source/stream types
- [partial] platform::ClipboardItem::into_entries: index-based entry reads; no consuming into_entries iterator
- [partial] platform::ClipboardString::text_hash: text hash is private to clipboard_items
- [partial] platform::DisplayId::new: DisplayId is snapshot-scoped {snapshot,index}; no DisplayId::new(u64)
- [partial] platform::Platform::can_select_mixed_files_and_dirs: OpenKind exclusive FILES/FOLDERS; no can_select_mixed query
- [partial] platform::PlatformWindow::a11y_update_window_bounds: bounds ride the frame publish; no separate bounds-update call
- [partial] platform::PlatformWindow::on_button_layout_changed: BUTTON_LAYOUT notice exists; no Windows driver source

## 9. Element lifecycle hooks, dispatcher, atlas and rendering internals
Per-element request_layout/prepaint/paint/compute_style protocol and image caching.

- [missing] elements::div::Div::image_cache: no per-element image_cache / dynamic prepaint order
- [missing] elements::div::Div::on_children_prepainted: no on_children_prepainted bounds callback
- [missing] elements::div::Div::with_dynamic_prepaint_order: no per-element image_cache / dynamic prepaint order
- [missing] platform::PlatformDispatcher::dispatch_on_main_thread_when_idle: no idle-time dispatch, idle_time_remaining, public now() or timer-resolution guard
- [missing] platform::PlatformDispatcher::idle_time_remaining: no idle-time dispatch, idle_time_remaining, public now() or timer-resolution guard
- [missing] platform::PlatformDispatcher::increase_timer_resolution: no idle-time dispatch, idle_time_remaining, public now() or timer-resolution guard
- [missing] platform::PlatformDispatcher::is_main_thread: no public is_main_thread query
- [missing] platform::PlatformDispatcher::now: no idle-time dispatch, idle_time_remaining, public now() or timer-resolution guard
- [partial] elements::div::Interactivity::compute_style: lifecycle is internal to Tree frame stages; no public per-element hook
- [partial] elements::div::Interactivity::paint: lifecycle is internal to Tree frame stages; no public per-element hook
- [partial] elements::div::Interactivity::prepaint: lifecycle is internal to Tree frame stages; no public per-element hook
- [partial] elements::div::Interactivity::request_layout: lifecycle is internal to Tree frame stages; no public per-element hook
- [partial] platform::AtlasState::get_or_insert_with: concrete prepare per atlas; no generic get_or_insert_with
- [partial] platform::PlatformAtlas::get_or_insert_with: concrete prepare per atlas; no generic get_or_insert_with
- [partial] platform::PlatformDispatcher::dispatch: background jobs with priority; no runnable dispatch
- [partial] platform::PlatformDispatcher::dispatch_after: delay via Deferred/timers; no runnable dispatch_after
- [partial] platform::PlatformDispatcher::dispatch_on_main_thread: main-thread delivery of job results; no runnable dispatch
- [partial] platform::PlatformDispatcher::spawn_realtime: dedicated thread, not real-time priority
- [partial] platform::PlatformWindow::sprite_atlas: atlases renderer-owned; no window PlatformAtlas accessor
- [missing] platform::AtlasBackend::insert: no AtlasBackend (insert/remove) abstraction
- [missing] platform::AtlasBackend::remove: no per-tile atlas remove
- [missing] platform::AtlasKey::texture_kind: no AtlasKey::texture_kind
- [missing] platform::AtlasState::contains: no generic AtlasState (new/contains)
- [missing] platform::AtlasState::new: no generic AtlasState (new/contains)
- [missing] platform::AtlasState::remove: no per-tile atlas remove
- [missing] platform::AtlasTextureList::drain: no AtlasTextureList (drain/iter_mut)
- [missing] platform::AtlasTextureList::iter_mut: no AtlasTextureList (drain/iter_mut)
- [missing] platform::NoopTextSystem::new: no NoopTextSystem fallback
- [missing] platform::PlatformAtlas::remove: no per-tile atlas remove
- [missing] platform::PlatformFrameSignal::capture: no PlatformFrameSignal (frame-request timestamp and source capture)
- [missing] platform::PlatformFrameSignal::new: no PlatformFrameSignal (frame-request timestamp and source capture)
- [missing] platform::PlatformFrameSignal::record: no PlatformFrameSignal (frame-request timestamp and source capture)
- [missing] platform::PlatformFrameSignal::take: no PlatformFrameSignal (frame-request timestamp and source capture)
- [partial] platform::AtlasState::clear: Atlas.reset per atlas; no AtlasState.clear
- [partial] platform::PlatformTextSystem::glyph_dilation_for_color: no public glyph_dilation_for_color
- [partial] platform::PlatformTextSystem::recommended_rendering_mode: rendering mode recommended internally; no public query

## Out of scope (not ranked)
Pinned items cfg-gated to other OSes, test-only, or not part of the Windows prototype surface. Recorded for completeness; no work implied.

- Linux/FreeBSD windowing environment detection (GraphicalEnvironment) (9): platform::GraphicalEnvironment::apply_to, platform::GraphicalEnvironment::apply_to, platform::GraphicalEnvironment::apply_to, platform::GraphicalEnvironment::detect, platform::GraphicalEnvironment::detect, platform::GraphicalEnvironment::detect, platform::GraphicalEnvironment::guess_compositor, platform::Platform::compositor_name, platform::Platform::graphical_environment
- Linux/Wayland client-side decoration, layer-shell and primary selection (24): platform::Platform::read_from_primary, platform::Platform::request_windowing, platform::Platform::set_initial_windowing, platform::Platform::write_to_primary, platform::PlatformWindow::inner_window_bounds, platform::PlatformWindow::map_window, platform::PlatformWindow::request_decorations, platform::PlatformWindow::set_app_id, platform::PlatformWindow::set_client_corner_radii, platform::PlatformWindow::set_client_inset, platform::PlatformWindow::set_exclusive_edge, platform::PlatformWindow::set_exclusive_zone, platform::PlatformWindow::set_input_region, platform::PlatformWindow::show_window_menu, platform::PlatformWindow::start_window_move, platform::PlatformWindow::start_window_resize, platform::PlatformWindow::window_controls, platform::PlatformWindow::window_decorations, platform::Tiling::is_tiled, platform::Tiling::tiled, platform::WindowButton::id, platform::WindowButtonLayout::format, platform::WindowButtonLayout::linux_default, platform::WindowButtonLayout::parse
- debug_assertions-only overlay (debug, debug_below) (2): styled::Styled::debug, styled::Styled::debug_below
- macOS-only behavior (tabs, document, simple fullscreen, state restore, app hide, pasteboard, activation) (31): platform::InputHandler::apple_press_and_hold_enabled, platform::Platform::hide, platform::Platform::hide_other_apps, platform::Platform::on_reopen, platform::Platform::read_from_find_pasteboard, platform::Platform::set_activation_policy, platform::Platform::unhide_other_apps, platform::Platform::write_credentials_if_not_exists, platform::Platform::write_to_find_pasteboard, platform::PlatformDispatcher::prevent_app_nap, platform::PlatformInputHandler::apple_press_and_hold_enabled, platform::PlatformWindow::is_simple_fullscreen, platform::PlatformWindow::merge_all_windows, platform::PlatformWindow::move_tab_to_new_window, platform::PlatformWindow::native_window_state, platform::PlatformWindow::on_merge_all_windows, platform::PlatformWindow::on_move_tab_to_new_window, platform::PlatformWindow::on_select_next_tab, platform::PlatformWindow::on_select_previous_tab, platform::PlatformWindow::on_toggle_tab_bar, platform::PlatformWindow::restore_native_window_state, platform::PlatformWindow::set_document_path, platform::PlatformWindow::set_edited, platform::PlatformWindow::set_tabbing_identifier, platform::PlatformWindow::set_traffic_light_position, platform::PlatformWindow::show_character_palette, platform::PlatformWindow::tab_bar_visible, platform::PlatformWindow::tabbed_windows, platform::PlatformWindow::titlebar_double_click, platform::PlatformWindow::toggle_simple_fullscreen, platform::PlatformWindow::toggle_window_tab_overview
- mobile/web only (insets, soft keyboard, back, viewport, app lifecycle) (13): platform::Platform::on_app_lifecycle, platform::Platform::on_memory_warning, platform::PlatformWindow::hide_soft_keyboard, platform::PlatformWindow::insets, platform::PlatformWindow::on_insets_changed, platform::PlatformWindow::on_visual_viewport_changed, platform::PlatformWindow::prepare_frame, platform::PlatformWindow::set_back_enabled, platform::PlatformWindow::set_back_handler, platform::PlatformWindow::show_soft_keyboard, platform::PlatformWindow::text_input_state_changed, platform::PlatformWindow::visual_viewport_bounds, platform::WindowInsets::effective
- not overridden by pinned gpui_windows (trait default); no Windows behavior to match (10): platform::Platform::add_recent_document, platform::Platform::button_layout, platform::Platform::gestures, platform::Platform::set_window_appearance, platform::Platform::window_stack, platform::PlatformWindow::can_start_external_drag, platform::PlatformWindow::frame_waker, platform::PlatformWindow::schedule_frame, platform::PlatformWindow::set_text_input_configuration, platform::PlatformWindow::start_external_drag
- raw HWND kept private by design (AGENTS.md: raw platform ABI stays private) (1): platform::PlatformWindow::get_raw_handle
- test or debug-assertions only helper (debug_selector) (2): elements::div::InteractiveElement::debug_selector, elements::div::InteractiveElement::debug_selector
- test-support only (cfg test / test-support / bench-support) (9): platform::Image::is_asset_cached, platform::PlatformAtlas::contains, platform::PlatformDispatcher::as_test, platform::PlatformDispatcher::as_threaded, platform::PlatformHeadlessRenderer::render_scene, platform::PlatformHeadlessRenderer::render_scene_to_image, platform::PlatformHeadlessRenderer::sprite_atlas, platform::PlatformWindow::as_test, platform::PlatformWindow::render_to_image
