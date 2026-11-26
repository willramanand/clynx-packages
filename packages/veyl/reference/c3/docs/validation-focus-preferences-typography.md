# Focus, preferences and typography integration

T196/T197/T199 are implemented and integrated. The frozen `focus-preferences-typography-20261112b` wave captures964 inputs. Both native Windows and portable complete runtime suites pass at O1 with compiler checks enabled and disabled; all93 compiler-rejection fixtures and67 tooling tests pass. Runtime lifetime checks remain enabled in optimized builds.

Focus subscriptions use successful-frame snapshots and explicit scoped ownership. Notifications, restoration, cancellation, callback faults and retirement execute against the retained Window/Host machinery. Typography adds explicit copied style/refinement values and borrowed Element paint authoring, with actual DirectWrite weight, feature and fallback measurements. No automatic style cascade is claimed.

Read-only Windows preference probes compare the production adapter against independent SDK queries, preserve COM apartment ownership, and exercise failure cleanup. Appearance, contrast and motion following are explicit policies; notification capture requests a later guarded refresh. No live settings changes or visual desktop qualification were performed.

The combined suites also retain the normal1MiB-stack rich text regressions and existing ownership/failed-frame checks. Actual hidden-provider smoke was rerun after correcting its include-search form; see validation-hidden-provider.md.

Progress remains58%overall/64%Windows under the original fixed milestone ledger, excluding GPUI-Kit. Full API parity, other platforms, live DPI movement, IME, assistive-technology and performance qualification remain open.

The separately captured Kit-free Windows prototype rebuilt against the same964-input base passes100 production headless frames. Binary SHA256 `b5d9a6639913671ae9ca21a33a4cb86116e43521cc33522999c221f934f2e363`; embedded PerMonitorV2/CommonControls manifests were extracted and verified. Versioned output: `build/windows-prototype-focus/gpui-c3-prototype.exe`. This does not qualify a visible native window, monitor drag or GPU modal callback.
