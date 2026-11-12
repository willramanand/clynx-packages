# Windows prototype, controls and desktop services

T164–T166 deliver the core-only Waypoint workbench, checked window options and
controls, and copied native dialog/prompt/open/reveal services. The prototype has
four screens, two palettes, responsive layout, editing/navigation, embedded assets
and background checksum/progress/cancellation. It does not install or launch games.

The optimized checked prototype passed 74 production headless frames with no Kit
inputs. Binary SHA256: `ac207945915e2c01ddb5520ba2433560e312b6e40398f96686a4a1acbf6c19fc`.
Actual offscreen GPU captures of Overview and Library were visually inspected.

Frozen wave `windows-prototype-20261111a` passes complete optimized native suites
with compiler safety enabled and disabled, plus 66 compiler-rejection fixtures.
Its manifest SHA256 is
`1d24f6c9e92e1d9dce2618a4ad195ffdbc1c5cbeac9f923981fb0304386781de`.
The first portable attempt exposed omitted common windowing membership.
Corrected wave `windows-prototype-20261111b` passes both complete optimized
portable suites; manifest SHA256 is
`a04589bda6d9832716d9009a688e1889d37f849f5b3da6c75476b59d3072867e`.
Both 671-input snapshots have identical runtime memberships and source hashes;
the sole changed input is config/targets.json adding portable windowing membership.
Native and rejection results therefore remain applicable. All 58 relevant tooling
checks pass.

Focused checks cover actual native adapters through fake Win32/COM calls, copied
SDK facts, lifetime/thread/owner guards, cancellation, failures and cleanup.
Desktop services are synchronous; per-call active owned-window selection falls
back to no parent. Window coordinates follow caller Win32 coordinates. Activation
respects Windows foreground policy. Popup and titlebar behavior are bounded
adaptations rather than full custom chrome parity.

Live dialog/window interaction, cross-monitor scaling, broad IME/accessibility,
performance and other platforms remain unqualified. DPI integration, animation
and expanded pointer handling are separate subsequent tasks. Fixed planning
progress remains 54% overall / 60% Windows; these tasks do not independently close
an entire remaining capability milestone. API coverage remains unset.
