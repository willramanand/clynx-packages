# Port boundaries and source references

Reference snapshots selected on 2026-11-09:

- GPUI in Zed: `f0d896f2c18a543335eb155f729d36b624695591`.
- GPUI Kit: `0a2a64339c1821e9914e4c19603c0e543f618f7d`.
- GPU binary/header boundary: wgpu-native `v29.0.1.1`.

These are reference identities, not dependencies of the demo. No GPUI or Kit
implementation code has been copied yet. GPUI/Kit work must preserve source
attribution when actual implementation portions are adapted.

| Upstream concept | Current C3 experiment | Next port work |
|---|---|---|
| GPUI Entity / WeakEntity | Typed checked owner/weak leases retaining Counter | Context-mediated access, notifications, subscriptions, reentrancy rules |
| GPUI Render / element descriptions | Counter render function, value Element, fluent bg/on_click | Typed render contract and element lifecycle |
| GPUI layout/prepaint/paint | Column geometry + separate Scene hit/paint | Layout engine integration, clipping, ordering and stable element identity |
| GPUI platform adapters | Separate private Win32 window/input module | macOS/Linux |
| GPUI text | Temporary 5x7 ASCII quads | Proven shaping/rasterization/cache + editing/IME |
| wgpu Rust/C API | Generated private C3 raw subset + C3 device/pipeline/frame lifecycle | Grow typed resource APIs on demand; broader surface/platform support |
| GPUI Kit controls | Counter's two rectangular pointer targets | Actual behavioral/component ports after focus/text foundations |

The renderer boundary consumes a quad slice. Application and UI code do not
reference native GPU descriptors. T4 preserves that boundary while replacing the
GPU bootstrap bridge. Expose additional resource APIs only when a real element needs
them; give each resource a typed owner and document its parent/thread/lifetime.
