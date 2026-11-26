# Editing default recognition

The T211 editor prerequisite now reports DispatchOutcome{change,handled} from actual History and Controller branches. Legacy dispatch delegates to that implementation and keeps its Change return. No event observer is emitted here and T211 remains incomplete.

Native and portable checked O1 focused executables pass editing, editing-input, clipboard, composition, pointer/editor and Element-listener suites. Their recorded source/dependency hashes match and PE stacks retain the default1MiB reserve. Tests establish recognized empty-buffer navigation/delete/select/undo, accepted text mutation, inactive/unsupported/modifier rejection, default prevention/one-use authority, empty copy, clipboard failure and composition Escape-versus-Tab behavior. Existing change-only tests execute unchanged. No actual clipboard/input/window operations are used.

A no-op can be handled without claiming text or selection changed. Failure returns a typed fault without a successful handled result. Environmental resets do not claim keyboard handling; Escape consumes active provisional cancellation while Tab remains available for traversal. This is an explicit C3 single-line editor policy and a prerequisite for genuine post-resolution key reporting, rather than inferred buffer-difference reports.

Pending-input subscriptions, App-global keystroke transport, reservations and the scoped real routing/completion adapter remain open under T211. Fixed progress stays60%overall/67%Windows, Kit excluded; no broader native, IME, accessibility or performance qualification is implied.
