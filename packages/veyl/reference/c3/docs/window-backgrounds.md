# Native window backgrounds

`platform::windowing::BackgroundAppearance` provides `OPAQUE`, `TRANSPARENT`,
`BLURRED`, `MICA` and `MICA_ALT`. Set `Options.background` before option-based
creation, or call `set_background_appearance` on the checked Window, renderer or
Host. The matching `background_appearance` query returns copied status.

`BackgroundStatus` separates three facts:

| Field | Meaning |
|---|---|
| `configured` / `requested` | The request the adapter recorded, including unavailable requests. |
| `available` / `accepted` | The native API passed its build/entrypoint gate and accepted the call. Acceptance alone does not prove its visible effect. |
| `surface` | `UNKNOWN` for a native Window query; renderer/Host queries report actual selected premultiplied surface support or `UNSUPPORTED`. |

Windows uses the pinned GPUI accent policy for opaque, transparent and blurred
requests on build 17763 or later. Mica and Mica Alt use the DWM backdrop request
on build 22621 or later. Failed version discovery, unavailable entrypoints and
OS rejection remain explicit in status. DLL handles have scoped cleanup. No OS
handle, accent structure or raw graphics enum enters the public C3 API.

The renderer prefers a supported premultiplied surface mode. It clears opaque
backgrounds to white and nonopaque backgrounds to transparent zero, including
the initial opaque default. The scene supplies application colors and content.
The old hardcoded prototype dark clear has been removed. A surface without the
required composition mode is reported explicitly; callers can choose an opaque
fallback. The separate frame-color/corner appearance service is unchanged.

Captured values use existing checked main-thread owners. Renderer setters pin
their owner across the native call. Host services reject reentry, unknown modes
and malformed responses; missing hooks preserve older driver support. Other OS
adapters and live compositor/material qualification remain open.

Behavioral references are pinned GPUI
[Windows background requests](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui_windows/src/window.rs#L918)
and [renderer clear policy](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui_windows/src/directx_renderer.rs#L350),
Zed Industries, Apache-2.0. Native requests are distinct from the future
framework's ordered in-scene backdrop blur/material rendering.
