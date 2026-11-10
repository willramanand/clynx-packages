# T54: typed entity reservations and construction identity

Executed headlessly on Windows x64, 2026-11-10. This increment implements selected
reserve/insert behavior and an explicit checked construction identity scope.
It does not complete the GPUI Context facade, deferred/async app work or the port.

## Verification

`tools/check-portable.ps1` and `-Unchecked` pass without native platform,
DirectWrite or wgpu linkage. `tools/check.ps1 -Headless` passes five tooling tests,
generated ABI/data checks, private native fake adapters, checked and unchecked
optimized C3 checks, and ten intended compile-time rejections. The application
and check binaries are rebuilt with compiler checks. The counter application
builds with its own identity captured during reserved construction.

No real window/input/clipboard or GPU presentation is exercised. Live review of
this increment and broad IME/accessibility/performance/platform qualification
remain pending. The first native check attempt caught an overlong negative-test
module name before its intended diagnostic; the corrected fixture and complete
headless check both pass.

## Executed cases

`tests/unit/reservations.c3` executes:

- Full typed identity and live ownership before state; app/store closure rejects
  pending ownership. Successful construction preserves that identity and transfers
  the original reservation lease without another allocation.
- Checked construction id/app/entity/weak_entity, unfinished reads through both
  future Entity and forged ordinary Context, recursive insert/cancel rejection,
  active-scope flush rejection and ordinary runtime thread checks.
- Candidate/resource transfer, normal construction-context expiry, copied
  consumed reservation rejection, explicit take, ordinary value-copy insertion,
  final weak expiry and slot/lease reuse without authority revival.
- Cancellation without any uninstalled-state disposer call; fault exit preserving
  pending reservation and caller-owned modified candidate; expired construction
  token after fault; successful retry after a failed builder.
- Cancellation with escaped future handles, rejected cancelled clone/upgrade,
  delayed final-release watch until the last explicit handle releases, and caller
  disposal of the failed candidate separately from placeholder cleanup.
- All 64 object slots reserved; all 256 leases occupied; construction pin admission
  failing without state/candidate mutation; insertion succeeding without another
  lease. A checked read still requires its temporary pin and correctly fails
  until capacity returns.
- All 64 shared scopes occupied; failed construction admission preserving its
  reservation/candidate and releasing the attempted pin; success after capacity
  returns and eventual retirement of every reservation/entity.
- Typed weak self-reference construction, successful same-identity upgrade after
  insertion and final weak expiry without an owning cycle.
- Wrong store, null candidate, wrong thread and installed-payload alias rejection
  before reservation/resource ownership changes.

The new compile-fail fixture rejects generic copying insertion of a disposable
reserved value with the intended insert_adopt/construction diagnostic. The nine
existing ownership/raw-handle fixtures retain their intended diagnostics.

## Lifetime policy

Reservation is an explicit owning lease with stable identity, not an initialized
payload. Normal entity read/update/emission requires installed state. Construction
pins the reserved cell while providing only identity/app/handle methods. It adopts
the caller's candidate on success; ordinary errors/early return restore pending
state and release the construction scope. Candidate edits and independent app
effects already performed by the caller are not rolled back.

Value insertion copies its input; owned insertion/construction clear the adopted
source and reservation. Consumed reservation copies cannot cancel the resulting
entity. Cancellation marks a pending identity cancelled, releases its lease and
never drops uninstalled state. Escaped explicit future handles must still be
released before their store/app can close. Release-watch identity/timing follows
the final explicit handle, including abandoned placeholders.

App/store address stability and main-thread checks remain. Assignment has no
retain hook and moves are not compiler-enforced; resource cleanup and caller
candidate ownership are explicit conventions. This is not a deep ownership or
memory-safety guarantee. Broader construction/context APIs, entity-created
observers, deferred operations and executor scheduling remain open.
See [source references](port-map.md#t54-entity-reservations-and-construction).
