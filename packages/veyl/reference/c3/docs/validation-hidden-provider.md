# Actual hidden Windows accessibility provider

The opt-in `tests/native-smoke/check-provider.ps1` passes using the actual
production NativeWindow adapter, generation-property/wake recipient and pinned
AccessKit bridge. A separate balanced MTA UI Automation client walks only its
own synthetic subtree. The owning child keeps the window unshown, inactive and
unfocused; no Renderer/GPU, OS input, clipboard, desktop enumeration or external
assistive technology is used.

The final optimized /W4 /WX executable SHA256 is
`4b3bbd66f10bd11046f586cb0844bbf7d3968bf0d12166d358bc4640ba71e7d7`.
Harness SHA256 is
`0d174bafe9ffa6846d2becb9fa8656654dcad5441157eab806b1f2ddbcdb08f0`.
Runner SHA256 is
`dd7be61315fd2d9a1b4b53b6eb1b6ddad3e369833d10f2369925326ed8fd2294`.
The accepted run uses the independently immutable930-input
`element-semantics-worker-20261112b` source wave; source/harness integrity is
validated after execution. Child and parent timeouts close/terminate only their
own resources. Running the executable without its explicit child switch exits2
before creating a window. The check remains outside ordinary unit suites.

The real protocol exercises null-Snapshot installation, WM_GETOBJECT placeholder
demand, repeated-demand cutoff, invalid first/later publication preserving prior
state, full publication, native role/name/device bounds/enabled properties,
Invoke-to-copied stamped action and wake, removed/reintroduced incarnations,
clear/destruction and stale target/property/wake rejection. Late removed/cleared/
destroyed name and Invoke calls returned0x80040201 in this run; this is an
observation, not a universal native HRESULT or AT-detach guarantee.

The initial action probe exposed the UIA client's default automatic target focus
before Invoke. The test client now sets and reads back its own
IUIAutomation2.AutoSetFocus=FALSE before any pattern action. Copied input state,
GetFocus/GetActiveWindow and visibility assertions remain active throughout.
This changes only that client instance, not provider options or system policy.

This focused executed service scope earns the unchanged A11Y-03 Windows native
provider criterion. A11Y-02 full native focus/selection/value delivery coverage
and A11Y-05 assistive-technology qualification remain unearned; no broad UIA,
focus, live desktop, display, performance or other-platform qualification is
claimed. Fixed100/90denominators remain:58%overall/64%Windows(58/90rounded),
Kit excluded. API-symbol and engineering-hours percentages remain unset.

Run contract and primary API/source attribution:
[hidden provider smoke](../tests/native-smoke/README.md).

A subsequent include-search correction keeps future verification freezes valid.
The unchanged hidden protocol passes again against the combined930-input wave.
Updated captured harness SHA256: `eaefa09288d0e069e70ec45f7117ed48008fb5c56a0c987aae41a53adc049886`;
updated executable SHA256: `3eb73cedbec296833c092fef919a27af3181b802787925c3b39e0cbee7674fee`.
The runner hash is unchanged.
