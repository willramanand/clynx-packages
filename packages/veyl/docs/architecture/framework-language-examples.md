# Framework language — example excerpts

Companion to [framework-language.md](framework-language.md) (Example — Lumen Quick Settings). Illustrative; the
language doc is normative.

## Lumen token excerpt

`motion-fast`, `frost` illustrative; Lumen reference defines no motion tokens.

```json
{"$schema":"ui-tokens/1","$modes":{"appearance":["light","dark"],"transparency":["full","reduced"]},
 "accent":{"$type":"color","$value":{"light":"#0b7a70","dark":"#3fd0bc"}},
 "motion-fast":{"$type":"motion","$value":{"duration":"120ms","easing":"cubic-bezier(.2,0,0,1)","reduced":"0ms"}},
 "frost":{"$type":"material","$value":{"tint":"{glass-pane}","blur":"{blur-pane}","saturate":1.5,
          "edge":"{glass-edge}","rim":"{rim}","fallback":"{glass-solid}"}},
 "sans":{"$type":"font-family","$value":{"families":["fonts/Geist.ttf"],"fallback":"system"}}}
```

## Host line (QuickSettings)

Host (C++): `qs.on_toggled([&](std::string_view id){ net.toggle(id); qs.tiles().update(row_of(id), ...); });`
