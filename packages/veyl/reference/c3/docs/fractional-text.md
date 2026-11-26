# Fractional text sizes

Retained TextSystem/LineCache layout and TextSystem.layout_width now accept a
`float` font size. Atlas shaping, measurement, geometry, styled text, wrapping,
paragraphs, color text and truncation use the same float size path. Valid sizes
are finite, positive and at most 128px; invalid sizes fail before native shaping
or cache publication. Existing whole-number calls retain their behavior.

```c3
text::TextLine line=system.layout_line("Hello",15.5f,font_id)!;
defer line.dispose();
float width=system.layout_width(font_id,15.5f,(input::Scalar)'m')!;
text::Run painted=atlas.prepare_line(line)!;
```

Sizes remain exact floating-point cache keys. The next representable size after
15.5px is a separate key even when its raster happens to look identical. There is
no integer conversion or epsilon comparison on admission. `TextLine.font_size()`
and `WrappedLine.font_size()` return floats. Pixel dimensions, atlas coordinates
and crop start/span remain unsigned integers; rounding occurs at bitmap bounds.

The private DirectWrite format, ranged font setup and drawing-effect boundary
sizes receive floats directly. Retained physical Draw captures and glyph raster
options preserve the actual em size. Cache clear and source release retain their
existing explicit owner/pin behavior, including old retained line painting.

T155 covers the text service and Atlas APIs. T162 extends fractional sizes through
Element labels, styled labels and text fields, including copied descriptions and
committed editor geometry. Retained styled services, wrapper pooling and reporting
transport are also delivered. Full styled/color paint, App reporting delivery,
other-platform execution and broad typography/performance qualification remain.

See [T155 evidence](validation-history.md#validation-t155) and [T160–T162 evidence](validation-history.md#validation-t160-t162).
