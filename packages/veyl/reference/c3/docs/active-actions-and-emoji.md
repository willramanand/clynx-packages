# Native-active actions and glyph fidelity

`App.active_window()` returns `ActiveWindow {present, window}` using private Host
providers and native `WindowServices.query().active`. Ambient update scopes and
Tree activation flags do not select the target. Providers hold explicit App
resources; checked identity, generation and query/close guards protect teardown.
Host busy state is preserved while native callbacks query activation.

`App.dispatch_action` selects the native-active Window at request time and queues
its existing captured-focus request. Later activation changes cannot redirect it.
Admission/query failures remain observable and do not invoke global fallback.
Without an active Window, App-only handlers run synchronously. Availability is
the active committed path or matching globals, including when Window lookup or
update fails. These APIs currently carry copied C3 Action IDs; typed dispatched
payload/catalog integration remains separate.

RGB contrast and per-channel gamma now reconstruct encoded ink for the source
helper inputs. Foreground output and blending remain C3 linear. An independent
oracle caught the prior domain error: green188 versus expected185 exceeded the
unchanged two-code tolerance. Corrected checked/unchecked Vulkan and DX12 runs
pass the exact midtone108,185,201,110 anchor and saturated samples within one code.
Target alpha remains110. No encoded Windows swapchain byte equivalence is claimed.

`GlyphRasterMode.EMOJI` distinguishes automatic renderer recovery from explicit
raw `PREFER_COLR`. Automatic emoji use phase zero, skip non-COLR planes and release
partial analyses/masks before one original monochrome retry on color extraction
failure. Metadata and pixel failures are covered. Capacity and invalid-input
faults still propagate. Raw `PREFER_COLR` preserves its explicit failure contract;
monochrome fallback keeps foreground-independent black paint. Failed recovery
leaves prior cache, atlas, Scene and output authority intact.

The frozen 1,187-input Windows checked and portable unchecked suites pass. Both
actual-glyph GPU modes pass40frames/819,200channel comparisons each, zero
mismatches, maximum ideal error1/255. Synthetic comparisons pass on Vulkan and
DX12 in both safety modes. Independent SDK masks, actual NOCOLOR fallback, source
retirement, injected color faults, active-vs-ambient routing and ownership guards
are exercised. See [result identities](active-emoji-results.json).

COLR bitmap/group opacity is implemented in the following worktree task and
awaits its combined gate. Legacy raw text APIs, broad typography/window/IME/AT,
idle CPU/memory, other platforms and release qualification remain separate.
Planning stays61%overall/68%Windows; Kit excluded and global API coverage unset.
