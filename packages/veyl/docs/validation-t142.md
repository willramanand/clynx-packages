# T142 common-context window access evidence

V177 adds UI-side `@update_window` and typed `@read_window` to the common checked
context facade. Existing erased/typed window scopes perform the actual work;
the core facade gains no UI imports or public owning type.

Final focused checked and optimized `-O1` runs passed from identical immutable
`build/t142-inputs/manifest.json`: 238 compiler inputs, 250 hashed files, compiler
and four CPU-kernel link identities. Five origin kinds execute both operations.
The counter matrix verifies ten origin evaluations, ten target evaluations and
ten bodies. It does not claim delayed evaluation of target expressions.

Stale/foreign/moved/thread/root-type/replaced/removed guards, same-window busy
rejection, cross-window nesting, saved scope expiry, fault/normal-return/capacity
cleanup, exact temporary owner counts and retained dependency invalidation pass.
B391/B392/B393/B396 record isolated harness/import/expression-helper corrections.
The final 545-input `owned-focus-images-20261111a` wave passed complete Windows
runtime and portable core checks in checked and optimized modes. All 64 tooling
tests passed.

Entity-to-current-window lookup, background/common borrow breadth and complete
Window services remain separate work. No native window/input/GPU execution is
implied. CORE-08 remains partial; fixed progress stays 52% overall / 58% Windows,
Kit excluded and API coverage unset.
