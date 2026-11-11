# T138 committed focus scope evidence

V173 adds action-independent focus eligibility, checked element-bound views and
nested subtree traps. The implementation reuses the ordinary ordered Hit list;
B386 records the overlap bug found when an independent lookup could focus a node
behind the actual topmost target. Both overlap directions now have regressions.

Focused checked/unchecked O1 runs passed new focus tests and existing input tests.
Cases include actionless pointer/keyboard/focus ring, namespaced containment,
nested forward/reverse wrapping, empty traps, restoration, outside focus rejection
with separate outside actions, LIFO/stale/foreign tokens, component namespace
replacement, saved-target disabling, commit removal/disable/clipping repair,
failed-frame rollback, real two-stroke chord cancellation and stale/layout/phase/
moved/closed/thread guards. The final 531-input frozen wave
`displays-integrated-20261111a` passed combined Windows runtime and portable core
checks in checked and optimized modes. No native window, surface, presentation, input injection or clipboard
mutation was used.

ElementFocusHandle is a non-owning checked view. It does not imply completed
owned/unbound GPUI FocusHandle behavior. Those handles, tab properties/listeners and
accessibility remain; INPUT-08 stays partial. Fixed score remains 52% overall /
58% Windows, Kit excluded.
