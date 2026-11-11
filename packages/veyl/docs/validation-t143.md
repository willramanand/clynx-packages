# T143 explicit focus ownership and tracking evidence

V178 adds lazy App-owned focus leases, weak IDs, transactional element/description
pins, logical unbound/remount focus and stable signed tab-stop traversal. Existing
ElementFocusHandle remains a non-owning keyed view. No implicit copy retention or
compiler-enforced move is claimed.

Final source-stable focused runs passed at `-O1` in native and portable modes,
each checked and optimized, executing new ownership/tracking plus existing focus
scope/input suites. The final 545-input `owned-focus-images-20261111a` wave passed
both complete runtime suites in both modes. Combined tooling passed 64 tests.
Isolated compiler rejection 58 rejects copying a FocusHandle through entity
read; it is registered. This does not imply a complete 58-fixture sweep.

Cases cover aliases/clones/take/weak expiry, object/lease exhaustion without dirty/
resource/generation changes, App closure and thread/move guards; creation before
Tree, unbound focus, remount under another key, independent same-App Trees and
final binding pins; duplicate/foreign/admission capacity and aborted-frame
rollback; erased caller release and failed attach; negative/tied tab indices,
default non-stop targets, both pointer overlap directions and containment;
disabled/clipped logical focus, initial/remount editable selection/caret in the
first frame; nested/empty trap repair, exact saved owned identity after keyed
replacement, unbound restoration and real chord cancellation on retirement.

B394 fixes unpublished constructor cleanup invalidating App. B397 fixes an empty
trap retaining logical focus when ElementId zero appeared unchanged. B401 retains
current focus when no tab stop exists, matching the pinned source. B402 prevents
restoring a replacement owner through the old keyed element identity. Each has a
targeted regression; the existing V178 contract covers or explicitly clarifies it.

Tab-group path ordering, typed focus listeners, common visual-context forwarding,
native OS focus and accessibility remain. Broad IME/platform/performance work is
deferred. INPUT-08 stays partial; fixed progress remains 52% overall / 58% Windows,
Kit excluded; audited API coverage remains unset.
