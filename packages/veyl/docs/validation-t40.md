# T40: native deadline wakeup

Executed on Windows x64, 2026-11-09.

`tools/check.ps1` passes generated-file identity, five tooling tests, checked/
unchecked suites and compile-fail fixtures. A new fake-wait native check verifies
finite, zero and indefinite intervals, queued/dirty bypass, input-available flags
and explicit wait failure. It runs without windows in headless mode too.

The real Win32 input regression now exercises an idle finite timeout returning a
live empty batch, nonblocking zero interval, a queued message previously observed
without removal, a new key message posted by a delayed helper, and dirty input
bypassing indefinite wait. Its posting helper touches only its own test window
and joins/closes its thread handle. Existing ordered click/wheel/key/lifecycle/
composition/overflow checks continue to pass.

The smoke path uses a finite 20 ms poll interval and presents three GPU frames
with zero reported GPU errors. Ordinary demo calls keep indefinite demand-driven
waiting. Final Windows binaries use checked compilation. Shared checked/unchecked
tests verify resolver wait intervals shrinking to zero, an empty resolver allowing
indefinite wait, pure query behavior and backward-clock rejection.

`gpu::poll` exposes C3 boolean/uint interval values only. The native adapter uses
`MsgWaitForMultipleObjectsEx` with `MWMO_INPUTAVAILABLE`; waiting failures map to
the existing platform fault. A timeout is not a synthetic input event or window
closure. Early system-message wakeups are allowed; callers re-evaluate absolute
deadlines. This does not add general async tasks, timers or native chord dispatch.
Tree chord lifecycle/replay and key/text correlation remain next requirements.

Reference: [Microsoft MsgWaitForMultipleObjectsEx contract](https://learn.microsoft.com/en-us/windows/win32/api/winuser/nf-winuser-msgwaitformultipleobjectsex).
No broad scheduler timing, performance, platform, IME or accessibility qualification
is claimed by these focused checks.
