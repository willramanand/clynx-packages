# Auxiliary queue idle-spin fix

T222 / V266 / B564 fixes a controlled native message-loop busy spin. The thread
wait used QS_ALLINPUT/MWMO_INPUTAVAILABLE, but the following HWND-filtered pump
left thread/helper messages queued. Seen-but-unremoved messages can therefore
wake every subsequent poll, as documented by Microsoft's [wait contract](https://learn.microsoft.com/en-us/windows/win32/api/winuser/nf-winuser-msgwaitformultipleobjectsex).
The [PeekMessage contract](https://learn.microsoft.com/en-us/windows/win32/api/winuser/nf-winuser-peekmessagew)
distinguishes global/thread-only filtering, dispatches incoming nonqueued sent
messages and preserves special WM_QUIT retrieval.

The adapter now inspects the global queue front, stops for any owned GPUI HWND
(including closed-but-not-yet-destroyed owners), and services up to64 auxiliary
messages. Removal selects the inspected target and message type; thread-only
removal uses HWND-1. Processing auxiliary work returns control without blocking,
so caller effects can run. Pending keys still reject polling before auxiliary
work. Error/overflow/quit/close checks run before any own-window pump can acquire
a NULL HWND filter. Raw ABI packets and public C3 signatures are unchanged.

The real hidden probe creates one nonactivating64x64 owned window, warms its
creation packets and posts one application-owned WM_APP thread message. It
performs no keyboard/mouse injection, visible launch, GPU presentation or system
setting changes. The loop observes roughly300ms with50ms requested waits.

A reconstructed baseline uses native window.c from commit9bdd009 and the same
final probe entry and matching dependent headers. It records46,458 polls in
313ms,46,438 under5ms, no input events and an unremoved seed. Process CPU advances
0.3125s; that is almost a full core, consistent with about3.1% normalized across
32 logical processors. The baseline assertion fails with exit10. Copied source
hashes and its binary identity were preserved; the current worktree was never
rolled back or replaced.

The frozen fixed-source probe records7 polls in359ms, one under5ms, no input
events, a removed seed and no CPU-counter advance. An earlier live fixed run
records6 polls in312ms with the same state. CPU counters have finite resolution;
this does not claim literal zero work. [Structured before/after data](auxiliary-idle-results.json)
retains the observations, identities and exact native source commit.

The SDK fake adapter checks thread/helper draining, next idle wait, current input
from a callback, own pending-key gate, other-window key/close isolation, a new
owned key inserted between inspection and removal,64-message budget with own
input progress, callback error/overflow/close, close during global inspection,
closed owner preservation and WM_QUIT. It also reruns the original multi-window
cases. Existing modal and file-drop fake adapters pass their original ordering,
input retention and reentry checks.

Complete Windows checked and portable unchecked O1 suites and all67 tooling
tests pass against immutable wave `auxiliary-idle-20261112a` (1,098 project
inputs). All frozen/current hashes match. The opt-in SDK/O2 native probe also
passes against that wave. Default1MiB PE stack reservations are verified.

| Entry | SHA-256 |
|---|---|
| Windows checked O1 | `711c07823be433af33294bf00a98705a7ed81bd4fcf0807aa4ec4b0fc2e42832` |
| Portable unchecked O1 | `4fd050f7f393914c60d87ecdefe5a9ff9e128e40501f6cb61265eb0ebdaa5456` |
| Native SDK/O2 probe | `d172b43a97f97344aded51928d79ef1f7f9a2379dfb4a8f08419ccc5e0c90c91` |

Run `tools/check-native-idle.ps1 [-Wave manifest.json]`; `-Observe` records data
without applying the idle assertion. B565 records correction of its frozen-output
lane and the baseline transitive-header fixture. Full samples/source manifests
are under the wave results and `.local/native-idle-before-9bdd009/`.

This fixes the queued-auxiliary-message condition; it does not establish the
cause of the user's visible prototype3% observation. Visible idle after work,
full input/IME/accessibility/multi-monitor qualification and memory reductions
remain open under T220. The production GPU backend default is unchanged.

The local `build/windows-prototype/gpui-c3-prototype.exe` was rebuilt with the
fix, checked O1, embedded PMv2/CommonControls manifest and no Kit sources. All582
recorded project inputs match. Its window-free checks pass; no visible launch
was made. Prototype executable SHA-256:
`78b1cce6ac1c847ee44e2df470a1d1c14becfa205343baf2b4603a3fbeab37bb`.
The default1MiB stack is retained. Local logs:
`.local/auxiliary-prototype-build.log` and
`.local/auxiliary-prototype-headless.log`.
