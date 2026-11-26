# Windows core integration evidence

The combined T261–T264 source gate uses1,225 selected inputs, manifest SHA-256
`31f8631781e77f9b3bdc5f7d2fab7faad81aa1ebb0e82ed4860500dad2c5e1c2`.
Full optimized Windows checked and portable unchecked runtimes pass, including
typed named Window/Host attachment. All1,223 selected tracked inputs match the
preserved index after ordinary newline normalization; two pinned external headers
are separately hashed. The default counter builds in optimized checked mode from
those frozen library inputs plus separately captured source/embedded image; it
is not launched. Every checked executable keeps the normal1MiB stack reserve.
Default library, example and runtime checks now select only the core engine.

Additional checks have their own explicit source scopes:

| Check | Executed scope |
| --- | --- |
| T261 hidden native UIA protocol | Captured harness and native bridge: ValuePattern/TextPattern requests, owned Unicode/BSTR data, copied selection positions,2,048/2,049-byte boundary,128-request FIFO with2drops, nonconsuming drain, revision/incarnation, wake and stale provider cleanup. Unarmed executable exits2. Hidden/inactive/input assertions remain. |
| T262 named attachment | Committed predicates/full named values and depth, ordered candidates, canonical Unbind/NoAction, source identity/revision/ABA, callback revalidation, ignored repeat, pending rematch/order/timing, owned report and injected Host ticket retry. |
| T263 GPU policy observation | Same isolated optimized binary, three fresh Auto and three D3D12-first hidden runs, plus injected device-stage failure. All normal runs27–28 deliberate polls with no rapid wakes/input/redraw. Failed preferred initialization releases before fresh Auto reconstruction and actual presentation. |
| T263 rendering regression | Checked optimized Auto/DX12Only/VulkanOnly offscreen matrix:303frames,8,665,344channel comparisons, zero mismatches. Actual production-main headless100frames pass on its identified candidate sources. |

The generic opener still defaults to Auto. The prototype explicitly requests
the typed Windows D3D12-first policy. Median **idle-interval sampled peak** private
bytes are443.76→382.68MiB (13.76% lower), total working set230.48→218.52MiB
(5.19% lower). Working-set ranges overlap; not every preferred run uses less
working set. These are not whole-startup process peaks or exclusive allocator/
driver ownership measurements. The injected fallback has a higher sampled peak;
settled and release snapshots are recorded separately. CPU counters have finite
resolution. This does not meet or establish a final footprint/visible-idle target.

The native protocol builds seven configured adapters but links its harness/window
object and actual accessibility DLL, not a C3 application. Native-to-editor delivery
is not proved end to end by combining separate model tests with that protocol.
Actual UIA Focus, malformed client UTF-16, visible input/IME/compositor/AT and
release qualification remain open. The GPU policy/pixel projections and native
protocol wave differ from the later combined runtime wave; their identities are
preserved rather than represented as one binary.

[Machine-readable evidence](windows-core-results.json) retains source/index proofs,
binary/log/script hashes, per-run metric ranges and provenance. The production GPU
policy files match the combined captured source after newline normalization; the
prototype/script versions are separately checked against the preserved index.
Compiler/SDK/driver/dependency caches are external. No hermetic build, leak proof,
or cause of the previously observed visible CPU usage is claimed. Fixed planning
estimates remain62%overall/69%Windows; semantic API coverage remains unset.
