# Credential tasks

`gpui::credentials::write`, `read` and `delete` return checked foreground
Tasks backed by the existing CPU worker service. Inputs and results are bounded
copied C3 values from `platform::credentials`; native Credential Manager pointers
stay private. Call these functions on the App's owning thread. Explicit Task
clone, take, release, detach and result operations follow the ordinary Task
contract. App shutdown joins accepted worker work.

Construct a `Target` with `platform::credentials::target`, including an
application-specific namespace, for example `example.app:url=https://example.invalid`.
Targets preserve the supplied key exactly and admit at most 4,096 UTF8 bytes.
The application supplies the namespace; the framework does not use Zed's key
prefix or choose a global application identity. Empty targets, embedded NUL and
invalid UTF8 are rejected. `username` admits empty or valid NUL-free UTF8 up to
2,048 bytes; the Windows adapter additionally bounds its UTF16 representation to
the SDK's 513 units. `password` accepts arbitrary bytes, including NUL and
non-UTF8 sequences, up to the Windows 2,560-byte blob limit.

Write/delete Tasks contain `Completion`; a successful operation sets
`completed=true`. Read returns `ReadResult { found, username, password }`.
`found=false` represents a missing credential, including a successful native
read that returns a null credential pointer. An existing credential with null
username or password pointers produces empty copied values. Read converts
`ERROR_NOT_FOUND` to missing; other native errors and delete of a missing key
remain `NATIVE_FAILED`. Bounds violations report `CAPACITY`; malformed copied
values report `INVALID_VALUE`. Errors raised during worker execution are
preserved in the Task's failure status.

The Windows adapter uses generic credentials and local-machine persistence,
matching pinned GPUI. Read copies native output before exactly one `CredFree`,
including conversion and capacity failures. These are ordinary copied values:
assignment can leave additional password copies, and cleanup makes no wiping,
encryption, memory-safety or sandbox claim. Task cancellation does not undo an
operation already accepted by the operating system.

The source behavior is pinned Zed commit
`f0d896f2c18a543335eb155f729d36b624695591`,
`crates/gpui_windows/src/platform.rs:1037-1130,1895-1915`
(SHA256 `2249e81cbdd101f26cafa43aa03fdaaa5d52dbf819d100f1592c472e5c2f39d0`).
`crates/gpui_windows/src/util.rs:89-91` supplies the upstream `zed:url=`
prefix (SHA256 `e9bdd79c80149f7d60d2a35f4e86398343762a6c2549fd67de1de4de9ab65147`);
the explicit application target is a documented C3 adaptation. Attribution:
Zed Industries, Apache-2.0.

Tests use injected fixture APIs exclusively. An independent actual Windows SDK
oracle verifies the private credential layout and constants. Native conversion,
copying, missing/empty/error results and one-time cleanup checks do not access
the user's credential store. Actual desktop credential-store qualification and
other operating systems remain separate.
