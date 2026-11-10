# T22 composing field/controller

Windows host, 2026-11-09. The controller binds explicit composition start to the
eligible keyed field. Provisional updates use copied presentation text, a scalar
caret/selection and a clipped underline; the committed model/history remain
unchanged. Final text is one history edit. A following preedit may begin another
edit within the same native lifecycle. The demo stages the controller/session and
buffer together before entity admission.

Focused DirectWrite/tree checks cover provisional painting/clip, scalar caret
inside a grapheme, aborted-frame preservation and stale display rejection, final
undo restoring a directional selection, result followed by new preedit, edit-key
ownership, malformed updates, hit mapping on cancellation, blur, resize, Escape,
one-target Tab wrap and rejection of late results. The focused checks
also verify that a retired field generation cannot transfer composition authority
to its replacement. An entity-admission-capacity regression stages final text and
history, rejects publication, and confirms the original session/model/history
remain unchanged. Native message-loop checks
add start/end isolation, suppression of provisional WM_CHAR and stale result
messages, and Escape cancellation without a close command. Those lifecycle
checks do not acquire a real IMM context; query/cleanup uses the T21 fake table.

`tools/check.ps1` passed focused safe/unchecked checks, native queue checks and a
three-presented-frame GPU smoke with zero reported GPU errors. Portable safe and
unchecked checks also passed. The updated native lifecycle regression was rebuilt
and rerun successfully after its final additions. Final application/check builds
have safety enabled.

With computer control available, live app review observed DirectWrite text,
click caret placement, select-all/drag highlighting, physical-key typing, undo,
End movement and deletion of the existing emoji. The command-launched review app
exited normally after 161 frames with zero reported GPU errors. Both review
windows were closed. The literal Unicode typing helper produced no visible edit,
so that path is not counted as passed; Unicode decoding/model coverage is from
the executed packet and conformance checks. A scroll-helper attempt also produced
no visible motion and adds no new scrolling evidence.

Real IME preedit/candidate interaction, native candidate positioning, clause
attributes, reconversion, broad language/font coverage, TSF, accessibility and
broader platform/performance qualification remain open. Real clipboard data was
not read or changed by application tests.
