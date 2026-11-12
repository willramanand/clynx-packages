# Focus, preferences and typography integration

T196/T197/T199 are implemented and integrated. The frozen `focus-preferences-typography-20261112b` wave captures964 inputs. Both native Windows and portable complete runtime suites pass at O1 with compiler checks enabled and disabled; all93 compiler-rejection fixtures and67 tooling tests pass. Runtime lifetime checks remain enabled in optimized builds.

Focus subscriptions use successful-frame snapshots and explicit scoped ownership. Notifications, restoration, cancellation, callback faults and retirement execute against the retained Window/Host machinery. Typography adds explicit copied style/refinement values and borrowed Element paint authoring, with actual DirectWrite weight, feature and fallback measurements. No automatic style cascade is claimed.

Read-only Windows preference probes compare the production adapter against independent SDK queries, preserve COM apartment ownership, and exercise failure cleanup. Appearance, contrast and motion following are explicit policies; notification capture requests a later guarded refresh. No live settings changes or visual desktop qualification were performed.

The combined suites also retain the normal1MiB-stack rich text regressions and existing ownership/failed-frame checks. Actual hidden-provider smoke was rerun after correcting its include-search form; see validation-hidden-provider.md.

Progress remains58%overall/64%Windows under the original fixed milestone ledger, excluding GPUI-Kit. Full API parity, other platforms, live DPI movement, IME, assistive-technology and performance qualification remain open.
