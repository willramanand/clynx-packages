# Application, style and motion services

Frozen wave `application-style-spring-20261112a` contains 720 inputs and passes
all four complete optimized native/portable runtime modes. Manifest SHA256:
`4ae22636727655363cda339fe0ba28d242fd0247615b520ca7d42fd97e765ba5`.
All 72 compiler-rejection fixtures pass, including application runtime copying
and resource-capture admission/read restrictions. All 58 relevant tooling checks
pass; seven unchanged wave-helper fixtures retain their preceding 65-test result.

T170 adds checked copied menu/command models, scoped typed callback ownership and
launch/deferred-quit/finish lifecycle around the caller's existing loop. Native
posting is injected in tests; no actual quit message or desktop mutation occurs.
Replacement, stale views/tokens, disabled ancestors, callback faults and cleanup
are exercised. Native menu UI, restart and power notification breadth remain.

T171 adds 50 copied style fields, optional refinement merging and explicit
typography inheritance mapped to real Element layout/paint. Tests exercise zero,
false, clear and per-edge/corner overrides, rich/non-style preservation and stale
borrowed font rejection. It does not add an automatic cascade or new layout engine.

T172 demonstrates finite navigation/selection/progress transitions and static
reduced-motion fallback. The optimized checked prototype passes 97 production
headless frames, including deterministic presentation/readiness/idle/cancellation
checks and existing DPI/controller flows. Binary SHA256:
`7572fba17e5edd8978bd123881d853cc7a0da6f4213b40fa92aed05e18f33fa7`.
Build manifest SHA256:
`33973ffeaf3d64e540613d97fee1df3e915a29034d4889b0b98a35e431b6cca2`.
The updated live-source GPU preview also passes both palettes at 96/144/192 DPI
and exact return to 96 DPI; the prior documented image-UV tie policy is unchanged.
Its 374-input manifest SHA256 is
`796ef632473eff7320ba6dc3558bc5e3748172829e53d68c558737c9a458b9f6`.

T173 adds analytic spring propagation, ramp targets, conservative settling,
playback/retarget/reduced-motion policy and scalar phase interpolation.
An independent double-precision differential-equation integrator checks all
damping regimes. Additional checks cover frame partition, determinant, steady
moving-target lag, settlement envelopes, overshoot and atomic clock/config faults.
Caller-owned SpringMotion is distinct from a retained animated Element wrapper.

These are bounded framework capabilities. Native display-link scheduling,
generic spring projections, full Style surface, live DPI/IME/accessibility,
performance and other-platform qualification remain. Fixed progress stays
54% overall / 60% Windows, Kit excluded; API coverage is unset.
