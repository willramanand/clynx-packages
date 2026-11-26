# API audit batch 3: missing and partial items

Scope: gpui::element, gpui::elements (except div: text, img, image_cache, svg, list, uniform_list, anchored, deferred, animation, surface), gpui::text_system, gpui::input, gpui::interactive, gpui::keymap and gpui::action methods reviewed in batch 3 (pinned f0d896f2). Source of truth is config/api-parity-map.json; this list is a ranking only. No C3 build or runtime qualification was run for this audit; adapted means a bounded C3 counterpart exists, never verified. canvas has no review-eligible methods (free function only) and is not counted.

Counts (267 methods): adapted 167, partial 33, missing 62, out_of_scope 5.

| Module | adapted | partial | missing | out_of_scope |
|---|---:|---:|---:|---:|
| action | 5 | 2 | 0 | 0 |
| element | 18 | 3 | 2 | 0 |
| elements::anchored | 7 | 0 | 0 | 0 |
| elements::animation | 7 | 1 | 2 | 0 |
| elements::deferred | 2 | 0 | 0 | 0 |
| elements::image_cache | 0 | 0 | 12 | 0 |
| elements::img | 1 | 1 | 6 | 1 |
| elements::list | 32 | 0 | 0 | 0 |
| elements::surface | 0 | 0 | 0 | 1 |
| elements::svg | 6 | 2 | 2 | 0 |
| elements::text | 6 | 5 | 15 | 0 |
| elements::uniform_list | 15 | 1 | 0 | 1 |
| input | 12 | 0 | 4 | 0 |
| interactive | 10 | 4 | 8 | 1 |
| keymap (all) | 16 | 7 | 9 | 1 |
| text_system (all) | 30 | 7 | 2 | 0 |

## Top 10 for a Windows app

1. elements::text::InteractiveText (on_click/on_hover/tooltip per range): no per-span interaction, blocks links and hover cards.
2. elements::text::TextLayout accessors (bounds, line_layouts, index_for_position on non-editable text): hit-testing static text.
3. elements::image_cache (AnyImageCache, ImageCache, RetainAllImageCache, ImageCacheItem): no keyed async image loading or eviction.
4. elements::img with_fallback / with_loading / image_cache / full ObjectFit (ScaleDown, None).
5. input::EntityInputHandler set_selected_text_range, text_length_utf16, text_input_editable_range, paste: Windows IME reconversion.
6. interactive::ClickEvent first_focus and MouseDownEvent/MouseUpEvent is_focusing: first-click-to-focus behavior.
7. interactive touch_event / PlatformInput::kind_name: no Windows touch input events.
8. keymap::KeyContext extend/clear/primary/secondary/new_with_defaults plus KeyBinding meta and action_input.
9. elements::text::StyledText with_font_family_overrides and range with_highlights/with_default_highlights.
10. elements::svg::Svg element (data, external_path, path, with_transformation): icon element.

## Uncertain calls

- Element trait paint/prepaint/request_layout marked adapted via CustomCallbacks (src/ui/anchored/canvas.c3); retained node tree, not a trait object.
- ListState/uniform scroll items marked adapted although split across ui::list::State and ScrollHandle; none runtime-verified.
- ClickEvent helpers is_right_click, is_middle_click, is_secondary marked partial: data present in Click.down.button, no helper or ctrl-click mapping.
- image_cache items marked missing; assets::decode plus image::Registry may suffice for apps that load images explicitly.
- Text::new_inaccessible marked missing; accessibility defaults to Element.accessible_text opt-in, so no equivalent opt-out is needed.
- uniform_list::is_scrolled_to_end partial: implemented in list_state.c3 and may not cover uniform lists.
- Action::name_for_type partial: type-level static name absent, per-owner name_copy present.
- KeyBinding::load partial: string keystroke parsing lives in input/keystroke*.c3 and was not traced end to end.

## 1. Interactive text, text layout queries and rich-text styling
Links, hover cards on spans, editors and markdown viewers need range-addressable text; C3 only answers hit/caret queries for editable fields.

- [missing] elements::text::InteractiveText::new: No InteractiveText wrapper.
- [missing] elements::text::InteractiveText::on_click: No per-range click listener on text.
- [missing] elements::text::InteractiveText::on_hover: No per-range hover listener on text.
- [missing] elements::text::InteractiveText::tooltip: No per-range text tooltip.
- [missing] elements::text::StyledText::layout: No TextLayout handle on a text element; only editable-field Tree queries.
- [missing] elements::text::StyledText::with_font_family_overrides: No per-range font-family override.
- [missing] elements::text::Text::new_inaccessible: No opt-out of accessibility node for a text element.
- [missing] elements::text::TextLayout::bounds: No TextLayout bounds for non-editable text.
- [missing] elements::text::TextLayout::len: No TextLayout len.
- [missing] elements::text::TextLayout::line_height: No TextLayout line_height accessor.
- [missing] elements::text::TextLayout::line_layout_for_index: No per-index wrapped line layout accessor on elements.
- [missing] elements::text::TextLayout::line_layouts: No element line_layouts accessor.
- [missing] elements::text::TextLayout::paint_background: No TextLayout paint_background entry.
- [missing] elements::text::TextLayout::paint_foreground: No TextLayout paint_foreground entry.
- [missing] elements::text::TextLayout::wrapped_text: No wrapped_text accessor.
- [partial] elements::text::StyledText::with_default_highlights: HighlightStyle and TextStyle.highlight exist; no range-highlight StyledText builder.
- [partial] elements::text::StyledText::with_highlights: HighlightStyle exists; ranges go through explicit TextRun styled_label.
- [partial] elements::text::TextLayout::index_for_position: Tree.text_hit returns index plus inside flag for editable fields only.
- [partial] elements::text::TextLayout::position_for_index: Tree.text_caret / text_range_bounds for editable fields only.
- [partial] elements::text::TextLayout::text: Tree.text_value for editable fields.

## 2. Image loading, caching and fit
Any app with avatars, icons or thumbnails needs keyed async loading, fallback/loading elements and full object-fit.

- [missing] elements::image_cache::AnyImageCache::load: No image cache entity or async resource loader; images decode explicitly into image::Owner.
- [missing] elements::image_cache::ImageCache::load: No ImageCache trait; see AnyImageCache.load.
- [missing] elements::image_cache::ImageCacheItem::get: No ImageCacheItem; explicit decode only.
- [missing] elements::image_cache::ImageCacheItem::new: No ImageCacheItem; explicit decode only.
- [missing] elements::image_cache::ImageCacheItem::use_image: No ImageCacheItem; explicit decode only.
- [missing] elements::image_cache::ImageCacheProvider::provide: No ImageCacheProvider element hook.
- [missing] elements::image_cache::RetainAllImageCache::clear: No RetainAllImageCache.
- [missing] elements::image_cache::RetainAllImageCache::is_empty: No RetainAllImageCache.
- [missing] elements::image_cache::RetainAllImageCache::len: No RetainAllImageCache.
- [missing] elements::image_cache::RetainAllImageCache::load: No RetainAllImageCache.
- [missing] elements::image_cache::RetainAllImageCache::new: No RetainAllImageCache.
- [missing] elements::image_cache::RetainAllImageCache::remove: No RetainAllImageCache.
- [missing] elements::img::ImageSource::remove_asset: No keyed asset cache to evict from.
- [missing] elements::img::Img::extensions: No supported-extension list exposed by the codec.
- [missing] elements::img::Img::image_cache: No per-Img image cache selection.
- [missing] elements::img::StyledImage::image_style: No ImageStyle accessor; fit/grayscale are Element fields.
- [missing] elements::img::StyledImage::with_fallback: No fallback element for failed image load.
- [missing] elements::img::StyledImage::with_loading: No loading element for pending image.
- [partial] elements::img::StyledImage::object_fit: ImageFit has CONTAIN/STRETCH/COVER only; no ScaleDown or None.
- [out_of_scope] elements::img::ImageSource::is_asset_cached: Pinned cfg(any(test, feature = "test-support")) only.

## 3. IME and text-input handler completeness
Windows IME reconversion and accessibility text queries rely on set-selection, length, editable range and paste hooks.

- [missing] input::EntityInputHandler::paste: No paste request kind (matches PlatformInputHandler::paste).
- [missing] input::EntityInputHandler::set_selected_text_range: No SET_SELECTED request kind.
- [missing] input::EntityInputHandler::text_input_editable_range: No editable-range request kind.
- [missing] input::EntityInputHandler::text_length_utf16: No text-length request kind.

## 4. Click and mouse event detail, touch
Context menus, ctrl-click, first-click focus and Windows touch need event detail beyond raw fields.

- [missing] interactive::ClickEvent::first_focus: No first_focus flag on click events.
- [missing] interactive::FileDragPaths::entries: No directory-flagged file drag entries.
- [missing] interactive::FileDragPaths::new: No FileDragPaths constructor.
- [missing] interactive::MouseButton::all: No MouseButton enumeration helper.
- [missing] interactive::MouseDownEvent::is_focusing: No is_focusing flag on mouse-down.
- [missing] interactive::MouseUpEvent::is_focusing: No is_focusing flag on mouse-up.
- [missing] interactive::PlatformInput::kind_name: No kind_name for input kinds.
- [missing] interactive::PlatformInput::touch_event: No touch events (ScrollEvent carries touch_phase only).
- [partial] interactive::ClickEvent::is_middle_click: Click.down.button carries MIDDLE; no helper.
- [partial] interactive::ClickEvent::is_right_click: Click.down.button carries RIGHT; no helper.
- [partial] interactive::ClickEvent::is_secondary: Button plus modifiers available; no is_secondary helper (ctrl-click mapping not modelled).
- [partial] interactive::ClickEvent::standard_click: Kind.CLICK vs AUX_CLICK split; no standard_click helper.
- [out_of_scope] interactive::InputEvent::to_platform_input: C3 input::Event is already the platform event; no separate typed event to convert.

## 5. Keymap and key context authoring
Config-driven keybindings need KeyContext editing, defaults, binding metadata and bulk add.

- [missing] keymap::binding::KeyBinding::action_input: No action-input display string accessor.
- [missing] keymap::binding::KeyBinding::meta: No binding meta index.
- [missing] keymap::binding::KeyBinding::set_meta: No binding meta index.
- [missing] keymap::binding::KeyBinding::with_meta: No binding meta index.
- [missing] keymap::context::KeyContext::clear: No KeyContext.clear.
- [missing] keymap::context::KeyContext::extend: No KeyContext.extend.
- [missing] keymap::context::KeyContext::new_with_defaults: No OS-default context identifiers.
- [missing] keymap::context::KeyContext::primary: No primary entry accessor.
- [missing] keymap::context::KeyContext::secondary: No secondary entries iterator.
- [partial] action::Action::action_json_schema: Schema is fetched by name (ActionSchema.json); no per-type generated schema fn.
- [partial] action::Action::name_for_type: Name resolves through App.action_type_by_name / owner; no type-level static name fn.
- [partial] keymap::Keymap::add_bindings: Keymap.bind_sequence per binding; no bulk add.
- [partial] keymap::Keymap::bindings: Keymap.entries field readable; no iterator accessor.
- [partial] keymap::Keymap::new: Zero-value Keymap populated via bind; no vec constructor.
- [partial] keymap::binding::KeyBinding::action: Typed Keymap value() per registration; no per-binding action accessor.
- [partial] keymap::binding::KeyBinding::load: Stroke/NamedKeymap.bind_when with condition string; no keystroke-string loader or key-equivalents flag.
- [partial] keymap::context::KeyBindingContextPredicate::is_superset: covers_condition (private) compares rules for inspection only.
- [partial] keymap::context::KeyContext::is_empty: count field; no is_empty.
- [out_of_scope] keymap::context::KeyBindingContextPredicate::eval_inner: Recursion helper; C3 evaluate() is private memoized.

## 6. SVG element and animation wrappers
Icon-heavy UIs want an Svg element; spring/animation element mapping is convenience.

- [missing] elements::animation::AnimationElement::map_element: No AnimationElement wrapper to map; Frame.with_animation animator is a callback.
- [missing] elements::animation::SpringAnimationElement::map_element: No SpringAnimationElement wrapper.
- [missing] elements::svg::Svg::data: No Svg element and no inline-bytes source; Scene.svg takes a named cache entry.
- [missing] elements::svg::Svg::external_path: No external-path Svg source.
- [partial] elements::animation::AnimationExt::with_spring: SpringAnimation values and sampling exist; no element-level with_spring wrapper.
- [partial] elements::svg::Svg::path: Scene.svg paints by asset name through svg::Cache; no Svg element builder.
- [partial] elements::svg::Svg::with_transformation: Scene.svg accepts a SpriteTransform; no element builder.

## 7. Text system paint facades and run access
Convenience entry points over the existing styled glyph paint path.

- [missing] text_system::line::ShapedLine::paint_with_underline_handler: No underline handler callback.
- [missing] text_system::line_layout::WrappedLineLayout::runs: No shaped-run (glyph run) accessor on wrapped lines.
- [partial] text_system::Font::bold: Font weight field and font(weight) ctor; no bold() builder.
- [partial] text_system::Font::italic: Slant.ITALIC via font(slant); no italic() builder.
- [partial] text_system::MissingGlyphSink::report: Receiver polling queue; Windows sink is a no-op (matches set_missing_glyph_sink).
- [partial] text_system::line::ShapedLine::paint: Scene styled glyph paint takes origin; no align/width ShapedLine.paint facade.
- [partial] text_system::line::ShapedLine::paint_background: Run backgrounds painted via styled glyph path; no separate entry.
- [partial] text_system::line::WrappedLine::paint: Scene styled glyph paint with wrap plan; no align/bounds paint facade.
- [partial] text_system::line::WrappedLine::paint_background: Run backgrounds painted via styled glyph path; no separate entry.

## 8. Element erasure, uniform list and other low-impact gaps
Internal or test-only shape differences.

- [missing] element::AnyElement::downcast_mut: AnyElement type-erased borrow is private (begin_borrow); only value_type() is public.
- [missing] element::Element::source_location: No element source-location facility (same as div Interactivity::source_location).
- [partial] element::AnyElement::prepaint: ManualElement.prepaint_at/as_root; no returned focus handle (focus-return not modelled).
- [partial] element::Element::a11y_synthetic_children: Typed synthetic id derivation only; no author hook (matches batch 2 a11y_synthetic_children).
- [partial] element::Element::write_a11y_info: Typed Semantics builders; no raw node write hook.
- [partial] elements::uniform_list::UniformListScrollHandle::is_scrolled_to_end: ScrollHandle.is_scrolled_to_end implemented over list state; uniform-list path unverified.
- [out_of_scope] elements::surface::Surface::object_fit: Pinned Surface is CoreVideo (macOS/iOS) only.
- [out_of_scope] elements::uniform_list::UniformListScrollHandle::logical_scroll_top_index: Pinned cfg(any(test, feature = "test-support")) only.

