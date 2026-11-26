# Density, animation and pointer APIs

Tree layout, font sizes, scrolling, hit testing and `text_caret` use logical
pixels. Set `Tree.set_scale` and `Atlas.set_raster_scale` to the current monitor
scale, then refresh before routing input. Convert raw pointer coordinates with
`Tree.logical_event` once. Wheel amounts and resize extents retain their units.
`Tree.text_input` supplies device coordinates to the operating system.

Changing Atlas density resets masks and expires glyph/color epochs. Run pixel
dimensions and UV coordinates are physical; logical text geometry remains stable.
Scene output scales ordinary geometry once; already physical GlyphScene packets
are tagged. Accepted scales are finite, greater than zero and at most eight.
The fixed Atlas capacity and existing primitive limits still apply.

The prototype embeds PerMonitorV2 awareness. Libraries do not change the embedding
process's awareness; another executable must declare its own startup policy.
Focused tests cover 96/144/192 DPI and return. Live cross-monitor behavior remains
a separate check.

`ui::animation` provides copied easing values, Animation descriptors and Timeline
sequences. Timelines sample explicit millisecond clocks and return a value, a
completion flag and demand for another frame. Reduced motion yields the final
stage's static endpoint. Finite zero-duration behavior and strict duration
boundaries are explicit; arbitrary easing outputs are checked for finiteness.

`App.frame_scheduler` returns a non-owning checked scheduler. Typed
`gpui::frame` captures use explicit adoption for resources. A timer marks a
request ready; its callback runs after successful Host presentation, or an explicit
`presented` boundary. Reentrant requests wait for another frame. Handles support
take, cancel, detach and disposal; assignment aliases authority. Clear captures
before closing resources they retain, and keep the App header alive while handles
exist. This scheduler uses App-global timer pacing rather than a native display
link. It does not read or change operating-system motion preferences.

Copied SpringConfig/State values add analytic underdamped, critical and overdamped
motion, moving-target ramps and conservative settlement times. SpringDuration
represents infinity explicitly. SpringMotion preserves velocity when retargeted
and supports pause, stop, complete, cancel and reduced-motion sampling. The caller
owns its clock and frame requests. SampledSpring preserves overshoot between
exact endpoints; scalar AnimationPhase helpers support arbitrary interpolation
ranges. Generic target projections and retained spring Element wrappers remain.

Pointer events carry explicit button, pressed-button and click-count metadata.
The native adapter supports primary, secondary, middle, back and forward buttons
and leave events. Legacy authored events with button NONE keep primary behavior.
Nonprimary presses do not activate ordinary controls or move editor carets.
Adjacent moves coalesce only when metadata matches; semantic events remain
ordering barriers. Checked window cursor requests expose the requested style;
the query does not claim to observe the global system cursor. Tree cursor
inference covers editable fields and actions. Generic listeners, gestures,
OLE drops and an explicit per-element cursor request stack remain separate work.

## Word and visual editor movement

The single-line History now handles Ctrl+Left/Right and Ctrl+Backspace/Delete;
Shift extends word selection. Word classes use the existing Unicode17
Alphabetic/Number/underscore, whitespace and symbol groups, always stopping at
extended grapheme boundaries. This policy is not UAX29 or dictionary breaking.

Plain Left/Right and Shift use the committed field's shaped primary caret
positions on Windows, including physical selection collapse. Ctrl-word movement
remains logical. One temporary layout and bounded caret queries serve each
visual move; unsupported shaping backends explicitly retain logical grapheme
movement. History selection still validates divergence and corrupt state.
`Tree.text_range_bounds` returns clipped committed caret/selection geometry.

The current selection model stores byte positions without dual bidi affinity.
Actual DirectWrite Hebrew/Arabic/mixed-run tests exercise this bounded primary
caret policy; they do not establish broad bidi or performance qualification.
