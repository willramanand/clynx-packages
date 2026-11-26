# Typed logical keyboard bindings

T273 connects owned typed actions to the existing logical keyboard mapper.
Named maps copy a keyboard snapshot, retain logical patterns and layout policies,
and resolve them into the Window/Host routing path. Physical shortcut APIs remain
available. Binding inspection and display preserve logical metadata.

Layout refresh changes map identity/revision without cloning action payloads.
Capture failure suspends logical matching while retaining registrations for a
later successful refresh. Physical shortcuts continue to work. Canonical Unbind
and NO_ACTION rules use the same normalized logical aliases as ordinary actions.
Pending chords rematch with the original deadline and ordered native evidence.
Invalid layouts, failed action clones and copied-owner access remain checked.

The production workbench refreshes keyboard metadata on layout and focus events;
its number shortcuts now use logical keys. Injected French shifted digits and a
subsequent focus-triggered layout refresh exercise the shared application model.
The test Host also checks exact ticket acknowledgement, duplicate rejection and
retry without replaying a delivered action. These are injected input checks,
not proof of a physical keyboard-layout switch or IME behavior.

Full optimized checked Windows and unchecked portable runtime suites pass.
The optimized production app passes 100 headless frames and the actual hidden,
nonactivating two-window lifecycle check. Verification results and source identities are recorded in
[machine evidence](typed-logical-results.json). The source snapshot contains
1,266 inputs; the candidate uses optimized checked C3 with the normal 1 MiB
stack. Visible Windows interactions, monitor movement, actual layout switching,
IME, assistive technology and performance budgets remain separate open gates.
The planning ledger remains 62% overall and 69% Windows; this package closes a
specific integration gap without earning another whole baseline criterion.
