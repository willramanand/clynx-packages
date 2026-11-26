# Tree keyboard defaults and raw deferral

T211 now has real Tree default outcomes and a private raw-only keyboard route.
`Tree.key_outcome` reports handled/action from the branch that executes, including
button arming/repeats, matching release, Escape cancellation and Tab traversal.
The existing `Tree.key` delegates and preserves its action-only behavior. The
default result is separate from editor `DispatchOutcome` and raw propagation.

The private deferred mode of `dispatch_tree_event` runs the existing source
listener/click ordering once and issues the same default token, while delaying
Tree keyboard defaults. `complete_key_default` checks and spends that authority,
honors propagation/prevention and native character preference, and executes the
real Tree default. The editor consumes the same token, so it cannot also be used
to replay a Tree default. Existing public dispatch timing remains unchanged.

Focused headless checks cover unfocused/inactive/unsupported/modified keys,
arming and repeat without action emission, exactly one release activation,
single-target Tab traversal without a focus difference, ignored Tab repeats and
releases, Escape, closed Tree/invalid input, listener-free character preference,
raw listener order, prevention/stop/fault cleanup, stale authority and a focused
editor's actual caret movement. Existing focus scopes/actions, tab groups,
Element listeners, pending observations, copied inspection, timeout ownership
and Tree chord suites run alongside them. V251 records this contract.

Native checked O1 and portable unchecked O1 focused executables pass all these
suites. Their recorded source/dependency hashes match current inputs and both
retain the normal 1 MiB stack reserve. The local reproducible helper is
`.local/check-key-default-solo.ps1`, with exact manifests under
`.local/key-default-solo/`. The new suite is registered in both complete runtime
entries; those complete entries were not rerun for this focused change. These
checks use no desktop input and establish no broad IME/platform qualification.

No resolved-keystroke reports are emitted here. T211 still requires the scoped
binding/action/raw/editor consumer and App-global resolved-key observation;
fixed planning progress remains 60% overall / 67% Windows, Kit excluded.
