# T7: checked entities and weak observation — 2026-11-09

Executed on Windows x64 with C3 0.8.5_1 and wgpu-native v29.0.1.1.

The counter now uses `gpui::App`, a typed store and scoped context updates. A
second typed entity displays notifications delivered by a weak observer. Rendering
still consumes the existing C3 quad scene; no renderer ABI or native dependency
was added. This completes the entity/context slice of T5, not all of T5.

`./tools/check.ps1` passes:

- Existing generated-binding drift/stub checks, 768 ABI facts and 194 defaults.
- Entity assignment versus explicit clone, scope pinning, weak expiry/reuse,
  copied-context expiry/reuse, zero handles and foreign app rejection.
- Shared reads, exclusive writes, readonly mutation rejection and guard cleanup
  after a regular fault; previously committed state/notifications remain.
- Wrong-thread guard branch (stored identity deliberately mismatched). This is
  not an OS worker-thread or thread-safety qualification.
- Copied app/store address checks, close-with-owners rejection.
- Coalesced deferred notifications, callback-generated next-flush work and
  subscriptions registered during delivery excluded from that batch.
- Recursive/in-scope flush rejection, self-cancellation, old subscription tokens
  after slot reuse, weak endpoint retirement and continued delivery after a fault.
- Notification saturation rejects the write before state/revision commit;
  subscription capacity is explicit, with cleanup after failed registration.
- Compile-time rejection of disposable entity state, disposable lease reads and
  cross-family GPU handle misuse.
- Existing ownership/scene checks; all runtime entity checks also pass with
  compiler safety disabled. Final binary rebuilt with safety enabled.
- Real renderer initialization and three presented frames, zero GPU errors.

Native computer-use review observed counter `0 → 1 → 2 → 0`, observer deliveries
`0 → 1 → 2 → 3`, and matching last-click values `0 → 1 → 2 → 0`. Escape exited;
the process logged 81 rendered frames and zero GPU errors. A subsequent window
inventory confirmed no demo window remained. Pointer movement itself invalidates
the prototype scene; the frame count is not a performance measurement.

The first automation click was rejected by the helper's screenshot-ID cache;
after a fresh observation, its supported window-relative coordinate API worked.
This was an automation-helper issue, not a demo failure.

App/store memory must outlive every token and remain stable on the UI thread.
Runtime checks cannot validate freed container pointers or protect arbitrary raw
pointer fields. Value-state construction rejects disposable types, rather than
pretending shallow copies own resources safely. Callbacks use typed function
pointers and weak endpoints. The prototype has fixed capacities and global
invalidation; it does not provide Rust lifetimes, automatic destructors, async
contexts, a GPUI window dependency graph, full element lifecycle, text shaping,
focus/IME, Kit controls or macOS/Linux adapters.
