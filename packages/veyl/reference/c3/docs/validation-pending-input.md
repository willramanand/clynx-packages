# Copied pending shortcut inspection

T211 now includes copied pending-state inspection through Resolver, Tree,
AnyWindowHandle and scoped Window Context. V249 records the value and failure
contract. T211 remains incomplete; no observer or handled-event report is emitted
by these inspection methods.

Focused native and portable checked O1 executables pass the new pending-input
suite plus existing Tree chord and paused-timeout suites. Both retain the normal
1 MiB PE stack reserve. The native run records 544 C3 inputs and the portable run
697; each verifies source and reused native-dependency hashes after compilation.
Portable unchecked O1 also passes the same suites, including all lifetime/scope
and invalid-output guards, with the same normal 1 MiB stack reserve.
The two checked executable SHA-256 values are respectively
`b3ba647eca3c8c221addfaf26f9303e4700e341f2c0f36481d9a208517da8b55` and
`b3c2a56a219a79514bfd0c5e186f4427b22447e80926d4610ede731ef8ff85ce`.

Executed cases cover canonical empty/cancelled values, actual received key/text
copies, independent output mutation, captured layout replacement and missing
layout rejection, timed/untimed/due/paused prefixes, no expiry during inspection,
key-up exclusion, blur retirement, final-owner disposal-time resume, invalid
clock/null output, closed Tree/registry and expired Window scope. Existing chord
replay, focus retention, map/capacity/clock guards, timeout ownership and release
checks execute alongside them. All checks are headless.

The helper and exact manifests are retained under
`.local/check-pending-input-solo.ps1` and `.local/pending-input-solo/`.
The new suite is registered in both complete runtime entrypoints; those complete
entries have not been rerun for this focused change. Fixed planning percentages
remain 60% overall / 67% Windows, excluding Kit. No broad platform, IME,
accessibility or performance qualification is claimed.
