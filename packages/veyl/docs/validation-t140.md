# T140 frozen verification wave evidence

Seven fixture tests passed safe fresh-name admission, path/link containment,
existing-wave refusal, source membership/hash drift, frozen inputs independent
of later live additions, output isolation and scoped compiler-directory cleanup
on both success and failure. A 600-source fixture reproduced the Windows command
limit: absolute paths exceed 32,767 characters while relative arguments stay
under 30,000. B388 records the actual integration launch failure and correction.
All seven changed PowerShell files parsed successfully.

The final `displays-integrated-20261111a` wave froze 531 project inputs. Complete
Windows runtime and portable core suites passed in checked and optimized modes
against that wave, including native packet tests, 114 DirectWrite facts, 39
display facts, 951 wgpu ABI facts and 288 descriptor defaults. Optimized runtime
ownership guards remain enabled. The earlier 526-input
`glyph-context-focus-20261111a` wave passed checked/optimized offscreen color and
wrapped-text comparisons: respectively 14 frames/430,080 channels and 18
frames/552,960 channels per mode, zero mismatches and maximum ideal error 1/255.
The earlier wave's runtime/portable launch attempts failed before compiler
startup; their success is not inferred from the later wave.

Combined tooling discovery passed 64 tests. Project source/config/native/header/
embed bytes are frozen; compiler, SDK, native kernel dependency builds and OS are
external. The feature is not a hermetic build or OS sandbox. Native window/input,
IME, accessibility, broad GPU/platform and performance qualification remain
deferred. Fixed progress stays 52% overall / 58% Windows, Kit excluded.
