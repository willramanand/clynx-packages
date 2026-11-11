# T141 retained glyph image diagnostics evidence

V176 exposes copied per-glyph format flags, glyph-zero missing status and an
independent color-translation observation. Focused native and synthetic checks
passed at `-O1` with checks enabled and disabled. The final 545-input frozen wave
`owned-focus-images-20261111a` also passed complete Windows runtime and portable
core suites in both modes. Combined tooling discovery passed 64 tests; generated
DirectWrite declarations and the method inventory pass no-write checks.

The SDK probe now verifies 127 facts. Independent compiled SDK virtual dispatch
proved that MSVC places the two same-interface Face4 overloads in a different
order from their declarations: per-glyph slot49 and font-wide slot50. B395
records the failed initial query, corrected generator and both independent slot
facts. A sentinel detects success that never writes the format result. The
selected-interface audit found no other affected same-class overload group.

The actual fixture's per-glyph SDK query returned no advertised image formats at
the selected sizes while color A translated successfully; same-face B returned
NOCOLOR. Tests compare flags with an independent SDK oracle and deliberately do
not infer color from flags or IsColorFont. Injected native and synthetic queries
cover all nine bits, exact size forwarding, bitmap size sensitivity, malformed
results and unknown bits, unavailable interfaces, HRESULT/enum cleanup and retry.
Original ligature/space/zero/fallback, clear/clone/source release, stale/foreign/
thread checks and unchanged original Draw/capture lifetimes also execute.

No rasterization or semantic emoji classification is claimed. Missing-grapheme
reporting, wider physical raster, force-width, Window text services and broad
font/platform qualification remain. Fixed progress stays 52% overall / 58%
Windows, Kit excluded; API coverage remains unset.
