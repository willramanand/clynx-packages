# OS shell + embedded mode: Ptah for VeryaOS (wlroots) and Vortex (C++ game engine)

Status: design 2026-11-13 (research lane, read-only). Base master `387d9ba`. Not approved.
Inputs: AGENTS.md, ROADMAP.md, docs/reference/veryaos/{README.md, docs/Shell.md, docs/Materials.md,
components/{Shelf,Window}/README.md, tokens/tokens.css}, gpu-rhi.md §1/§2/§9/R1/R3, engine-abi.md (app/window/pump,
steps 4-6), engine-materials.md §1/§5/M5-M6, accessibility.md §Platform seam, two-track-plan (C12, backlog),
product-direction.md:50-61 (Embedding row), framework-contract-draft.md:150-155 (host devices = future adapters),
src/platform/{desktop,windowing,window_chrome,window_background,contracts}.c3, src/ui/window/desktop_host.c3,
pinned upstream `.local/gpui-pinned/crates/gpui/src/platform/{layer_shell.rs,popup.rs}`, `platform.rs`.
The pin has no `gpui_linux` crate (only `gpui` + `gpui_windows`) → reference = pinned trait shapes. Fetch upstream
`gpui_linux` at L1 under Apache-2.0 attribution rules.
Web facts carry links (§Sources). Items marked [unverified] were not confirmed against the primary source. GitLab
blocked automated fetches → wayland.app mirrors + wlroots doc pages.

## Problem
- VeryaOS = Linux desktop, own wlroots compositor. Lumen shell: Shelf, Launcher, Quick Settings, notifications,
  window chrome + snap layouts (`Shell.md:5-26`). Frost / Clear Glass blur + saturate, solid fallback
  (`Materials.md:5-35`).
- Vortex = C++ game engine with its own renderer + UI. May later embed Ptah (launcher now, HUD / inventory later;
  `product-direction.md:61`, `native-ui-framework-design.md:256`). Its GPU API is not recorded in this repo. The
  reference design picked WebGPU "reuses Vortex experience" (`native-ui-framework-design.md:41`) → treat as
  D3D12 / Vulkan / WebGPU-unknown.
- Embedded mode therefore has two consumers: the VeryaOS compositor and Vortex. Shared needs: host-driven loop,
  host-fed input, no own windows, render into host GPU work.
- Ptah today = Windows-only, owns window + device per window (`framework-contract-draft.md:150-151`). Seam = private
  fn-pointer `Driver` + `WindowServices` (`desktop.c3:6-13`, `windowing.c3:116-124`). Linux = stub
  (`src/platform/linux/README.md`). LINUX-01..05 + "Platform boundary" = backlog (ROADMAP.md:117-118).
- Windows-shaped assumptions → later breaks:
  - Bounds = Win32 coordinates with global x/y (`windowing.c3:16-17`).
  - `Kind {NORMAL, DIALOG, POPUP}` only (`windowing.c3:7`).
  - `scale == dpi/96` (`windowing.c3:95`); Wayland scale = n/120.
  - Driver `poll` blocks inside the driver (`desktop.c3:6`, wait at `desktop_host.c3:187-189`).
  - RHI R1 = swapchain → pass, owns its device; no external target / fence / adopted device
    (`gpu-rhi.md:63-64,70-71,89-90`); R3 already asks (`gpu-rhi.md:402-405`).
  - Window material = DWM whole window (`engine-materials.md:37-41`).

## 1. Per piece: process, role, protocols, services, blur

Processes (OS1):
- `verya-shell` = one Ptah app, many surfaces: Shelf, Launcher, QS, toasts + center, OSD, prompts.
- `verya-lock` and `verya-osk` = separate processes.
- Apps = separate xdg-toplevel processes.
- Compositor chrome = embedded Ptah (§2b).

| Piece | Process / role | Wayland protocols | System services | Blur drawn by |
|---|---|---|---|---|
| Shelf | verya-shell; layer `top`, anchor `bottom` only (centred), margin `space-2`, exclusive zone = height+margin, keyboard `on_demand` | wlr-layer-shell v5; wlr-foreign-toplevel-management v3 + ext-foreign-toplevel-list; xdg-activation; xdg-toplevel-icon; ext-workspace-v1 if workspaces; ext-background-effect-v1; fractional-scale + viewporter; cursor-shape | NM, UPower DisplayDevice, audio, clock (timedate1); badges `com.canonical.Unity.LauncherEntry`; SNI host in overflow (OS9) | compositor (Clear Glass); Ptah draws tint, rim, edge, `elevation-3` shadow |
| Launcher | verya-shell; xdg_popup via `zwlr_layer_surface_v1.get_popup` with grab (outside click → `popup_done`; keys via grab) | xdg-shell popup + positioner; xdg-activation | XDG Desktop Entry + icon theme index; spawn into a systemd user scope with `XDG_ACTIVATION_TOKEN` | compositor (Clear Glass) |
| Quick Settings | verya-shell; xdg_popup from the Shelf (grab) | as Launcher; night light via wlr-gamma-control or compositor-native (§5) | NM (+ SecretAgent), BlueZ Adapter1.Powered, UPower, power-profiles-daemon [bus name unverified], audio via libwireplumber (no stable D-Bus volume API, OS8), logind `Session.SetBrightness` (systemd ≥243 [unverified]), airplane = NM + BlueZ off, DND internal | compositor (Frost, saturate 1.5) |
| Notifications | verya-shell owns `org.freedesktop.Notifications` (spec 1.3). Toasts = layer `overlay`, bottom-right above the Shelf. Center = xdg_popup from the clock | layer-shell; xdg-activation (ActivationToken signal) | Notify / Close / GetCapabilities / GetServerInformation; NotificationClosed / ActionInvoked / ActivationToken; critical = no auto-expire | compositor (Clear Glass) |
| OSD | verya-shell; layer `overlay`, keyboard none | `verya_shell_v1` (compositor owns media keys) | audio, brightness | compositor |
| System prompts (polkit, Wi-Fi secret); not in Shell.md, needed | verya-shell; layer `overlay`, keyboard `exclusive` | layer-shell (privileged, §6) | polkit AuthenticationAgent, NM SecretAgent | compositor or solid |
| Lock screen | verya-lock; `ext_session_lock_surface_v1` per output | ext-session-lock-v1; ext-idle-notify-v1; text-input-v3 password purpose; OSK at compositor discretion | logind Lock / Unlock, PrepareForSleep + Inhibit(delay), PAM (`auth include login`, like swaylock) | Ptah in-app E-M blur of the wallpaper file; compositor shows nothing behind a lock |
| OSK / IME | verya-osk: input-method-v2 + virtual-keyboard-v1; panel = layer `overlay` bottom+L+R with exclusive zone; candidates = input_popup_surface_v2. CJK = fcitx5 | input-method-unstable-v2, virtual-keyboard-unstable-v1; apps = text-input-v3 | none | solid / compositor |
| Decorations + snap chooser | compositor-embedded Ptah (§2b): Frost title bar, controls, Halo rim, snap chooser on maximise hover, drag-snap preview, Alt-Tab, overview | xdg-decoration server_side (Ptah + Qt; GTK prefers CSD, OS15) | none | compositor blur pass |
| Settings + apps | xdg-toplevel Ptah apps; request SSD | xdg-shell, xdg-decoration, fractional-scale, viewporter, cursor-shape, text-input-v3, xdg-activation, linux-dmabuf v4+, linux-drm-syncobj-v1; wlr-output-management (displays, privileged) | NM, BlueZ, UPower, AccountsService, timedate1 / locale1 / hostname1, audio | opaque `surface-base`; Frost sidebars via ext-background-effect |
| Greeter | later: greetd + Ptah greeter in compositor greeter mode | — | greetd IPC | — |

Notes:
- Halo: running / focused = foreign-toplevel `activated`. Attention has no standard protocol → compositor marks
  urgent on a denied xdg-activation → `verya_shell_v1`. LauncherEntry `urgent` = second source.
- Shadows outside the shape → input region = shape (R-2).
- Design gap for the VeryaOS owner: controls 32×28 (`Shell.md:17`) vs 44×40 (`Window/README.md:6`).

## 2. Integration routes

### 2a. Shell clients over Wayland (VeryaOS)
- Normal client + privileged roles. Own loop (`app_run`): poll on [wl_display fd, wake eventfd, timerfd, watched
  D-Bus fds].
- Frames paced by `wl_surface.frame` (R-4).
- Present: L1 = wgpu Vulkan Wayland surface; L5 = own Vulkan RHI + linux-dmabuf v4+ feedback + linux-drm-syncobj
  acquire / release points (needs wlroots renderer + backend timeline support); implicit-sync fallback.
- Crash = one surface gone. Lock crash = stays locked (spec).
- Blur = compositor only (client cannot read what is behind; same reason as DWM, `engine-materials.md:38`).

### 2b. Embedded mode: one hook set, two hosts (VeryaOS compositor, Vortex)
Embedded app = `app_create` with flag HOST_DRIVEN. No OS windows, no own loop. Surfaces = role EXTERNAL (R-15).
Private implementation = an "external" Driver via `init_driver(Host*, App*, Driver, WindowServices)`
(`desktop_host.c3:30`): queue-fed poll, no OS window.

| Hook | VeryaOS compositor | Vortex |
|---|---|---|
| Loop (R-3) | `app_wait_source` → epoll fd → `wl_event_loop_add_fd` → cb `app_pump(app,0)`; or deadline → `wl_event_source_timer_update` | game loop calls `app_pump(app,0)` once per game frame. Launcher idle: wait on wake HANDLE + NEEDS_MSG_WAIT |
| Thread | compositor thread = Ptah main (`app_create` there) | thread that calls create / pump / frame = Ptah main. Logic + record on one thread (OS19) |
| Surface (R-15) | one EXTERNAL surface per chrome element (title bar, chooser, switcher) | one per UI layer (HUD, menu, launcher page) |
| Size / scale / focus / visible | host sets per output scale (n/120) | host sets per viewport (render scale) |
| Input (R-16) | host hit-tests the decoration rect → `surface_input`. Ptah returns consumed + ChromeHit (`window_chrome.c3:8`, + RESIZE edges) → host does move / resize / min / max / close / snap | `surface_input` per event. Returns consumed → unconsumed click falls through to the game. `surface_hit(x,y)` pre-query for HUD pass-through |
| Text / IME (R-16) | xkb keysym + utf8 from host | host forwards composition (update / commit) + Ptah returns caret rect for host IME placement; or host gives native window anchor (OS18) |
| Cursor | out callback → `wlr_cursor_set_xcursor` | out callback → game cursor |
| Frame (R-4) | `surface_frame(surface, target, present_ns)` on the output frame event when damage is pending | `surface_frame` inside the game frame, before the HUD composite pass |
| a11y | accesskit_unix in-compositor ("window frames" AT-SPI app); handlers → poster → main | accesskit_windows needs an HWND → host gives native anchor (OS18), Ptah exposes a fragment under it |
| Crash domain | session (compositor TCB) → small scope, §6 | game process; same rules (no plugins, verified bundles) |

### 2c. Render paths for embedded mode
- **(a1) Shared device.** Host passes its device + queue (D3D12 `ID3D12Device` + `ID3D12CommandQueue`, or Vulkan
  instance / physical / device / queue family + enabled features). Ptah records + submits on the host queue on the
  host's thread, into a host texture.
  - Cost: no second device, no cross-device sync, zero copy.
  - Needs: Ptah never owns device lifetime. Device lost → report LOST to host; host re-creates and re-adopts (R-17).
    Required features checked at adopt: Vulkan dynamic_rendering + sync2 (`gpu-rhi.md:398`); D3D12 FL11_0.
  - Queue external sync = host calls on the queue-owning thread.
- **(a2) External memory.** Ptah keeps its own device. Host texture shared via handle:
  - D3D12: shared NT handle (`CreateSharedHandle`) on resource + fence.
  - Vulkan: `VK_KHR_external_memory_fd` / `_win32` + timeline semaphore export.
  - Linux compositor: dmabuf + SYNC_FD → syncobj.
  - Cost: second device (memory + startup; floor numbers `gpu-rhi.md:45`), cross-device fence per frame.
  - Gains: isolation, cross-API (host on D3D11 / GL / WebGPU via its interop import, e.g. Dawn shared texture memory
    [unverified API names]).
- **(b) High-level draw list.** Ptah hands the host scene primitives (quads, sprites, glyph runs, paths, shadows,
  material / backdrop passes, layer groups) + atlas updates + Slang shaders; the host renderer draws.
  - Works on any host API.
  - Freezes Ptah scene semantics into a public ABI: E-M backdrop needs mid-frame sampling of already drawn content
    (`product-direction.md:63-67`); 2.5B groups need intermediate targets; 1.5P coverage = storage buffers;
    dual-source subpixel text.
  - Every engine render feature becomes host work. Pixel parity rests on host code.
- **(b') Host-implemented RHI backend table.** Host implements Ptah's flat backend table (`gpu-rhi.md:112-118`: C shim
  ABI, opaque pointers, no policy; ~25 generic ops: buffer / texture / view / pipeline / pass / bind / draw / fence /
  readback). Ptah ships Slang source + compiled blobs + reflection lock (`gpu-rhi.md:121-159`). Ptah keeps batching,
  materials, groups and policy.
  - Covers hosts Ptah has no backend for (consoles, WebGPU-only, GL).
  - Pixel oracle runs on the host backend via `readback`.

Recommendation:
- VeryaOS compositor: (a2) dmabuf + syncobj (OS6, OS7 unchanged). Isolation from the wlroots renderer, works with the
  GLES renderer too.
- Vortex: (a1) when Vortex runs D3D12 or Vulkan (HUD in its frame, no extra device, no cross-device fence).
  (a2) when its API differs or isolation matters (launcher as a separate surface).
- (b') over (b) for any host whose API Ptah lacks: small, generic, versionable surface. Ptah's render features
  evolve without host changes.
- (b) only if a host must interleave UI primitives inside its own passes, e.g. world-space UI with depth. Even then,
  (a1) render-to-texture + host quad covers most cases → no build now.
- Build none now. Keep cheap seams (§3 R-5, R-15..R-18). Backlog line E-EMB (§7).

### 2d. Route summary
- Shell clients (2a): Shelf, Launcher, QS, notifications, OSD, prompts, lock, OSK, Settings, apps. First.
- Embedded (2b + 2c): compositor chrome (SSD title bars, snap chooser, drag-snap preview, Alt-Tab, overview) after
  L5 + L7; Vortex HUD / launcher per E-EMB (LATER).
- Never put shell panels in the compositor (no reason to grow the TCB).
- Embedded fault = host abort (compositor → session loss). Fallback = out-of-process chrome client (Mutter X11-frames
  precedent) if dogfood shows any fault (OS2).

## 3. Engine requirements + hooks to keep open NOW (Windows-first)
Rule: reserve shapes now, implement later, Windows test per hook. ABI append rules allow later fields (struct_size,
zero tail, EA5). Semantics that would break (R-3, R-4, R-5, R-7, R-17) land now.

| Id | Requirement | Hook now | Lands in |
|---|---|---|---|
| R-1 | Window roles | window desc `role` u32 (0 NORMAL) + role-desc pointer. Reserve LAYER, ANCHORED_POPUP, LOCK, INPUT_PANEL, EXTERNAL → UNSUPPORTED. LayerDesc = {namespace, layer 0-3, anchor T1 B2 L4 R8, margins TRBL, exclusive_zone -1/0/>0, exclusive_edge, keyboard NONE/EXCLUSIVE/ON_DEMAND, output} (`layer_shell.rs:59-77`, protocol v5). PopupDesc = {parent, anchor_rect, anchor, gravity, constraint_adjustment, offset, grab} (`popup.rs:16-52`) | E-A2 step 4; private Kind append later (L3) |
| R-2 | No global positions required; input / opaque region | position optional; popups parent-relative; `window_set_input_region(rects ≤ 32)` reserved | E-A2 step 4 wording |
| R-3 | Host-driven loop + foreign fds | `app_pump(0)` non-blocking contract; `app_wait_source`; `watch_add/release`; app flag HOST_DRIVEN (`app_run` → REENTRANT-style misuse status) | E-A2 step 4 (+ Windows host-loop check) |
| R-4 | Platform / host-driven frame clock | scheduler takes "frame ready" from the driver (Windows waitable, Wayland frame callback, host `surface_frame`); no self-timed vsync | E-RHI R1.5 wording; platform boundary |
| R-5 | External target + sync | RHI kinds `Target` {SWAPCHAIN, TEXTURE, EXTERNAL} + `Fence` (timeline; import / export reserved: NT handle, fd, SYNC_FD). `pass_begin(Target)`, `frame_submit(signal: Fence?, wait: Fence?)`. `texture_create` flag EXPORTABLE reserved. EXTERNAL → UNSUPPORTED until used | E-RHI1 R1.3 (kinds) + R1.5 (present via Target) |
| R-6 | Compositor blur region | `WindowServices.blur_region_set(window, RoundedRect[] ≤ 16)` from E-M BEHIND_WINDOW records. Wayland: ext-background-effect wl_region (corners → staircase, ≤ 2·r rows per corner) + `verya_shell_v1` hint {FROST, CLEAR, radius}. Windows: DWM unchanged | new E-M M6b + `engine-materials.md` §1 |
| R-7 | Rational per-surface scale | public `{num, den}` + float; Windows den 96, Wayland den 120 or 1; host den any. Buffer = ceil(logical × scale), viewporter destination = logical. `windowing.c3:95` = Windows-only invariant | E-A2 step 4 (scale event fields) |
| R-8 | Decoration negotiation + window ops | `ChromeMode.SYSTEM` = request server / OS chrome; ChromeStatus reports the granted mode → CLIENT fallback. Ops start_move, start_resize(edge), show_window_menu, snap_chooser(rect) (`platform.rs:1376-1390`) as ChromeHit results, not Win32 HT codes | platform boundary; 2B-2 |
| R-9 | Input serial | events carry opaque `serial` (Wayland move / resize / grab / activation / clipboard); Windows + hosts 0 | input::Batch; E-A2 event struct reserved field |
| R-10 | Text input + IME role | text-input-v3 (LINUX-02); INPUT_PANEL + input-method (OSK) | L2, L6 |
| R-11 | Shell data protocols as C3 values | `platform::shell` (Capabilities bits append, `contracts.c3:4-7`): toplevels, workspaces, activation tokens, lock, idle, outputs; typed handles, no raw `wl_*` | L6 |
| R-12 | Preferences source | portal `org.freedesktop.appearance` {color-scheme, accent-color, contrast, reduced-motion}; reduce-transparency = VeryaOS key; host-driven apps: host sets prefs | E-M M5 wording |
| R-13 | a11y adapter | accesskit_unix on the seam (`accessibility.md:133-138`). Repo accesskit 0.24.1 (`native/accessibility/Cargo.toml:9`); accesskit_unix 0.24.1 (2026-10-25) needs accesskit ^0.25.2 (OS12) | E-A11Y1 seam; L8 |
| R-14 | Software GPU | lavapipe / WARP → materials solid fallback (`gpu-rhi.md:221-226`) | R3 |
| R-15 | External surface (no OS window) | role EXTERNAL: host sets size, scale, focus, visible; no OS window, no swapchain; draws only via `surface_frame(target)` | E-A2 step 4 (reserved → UNSUPPORTED) |
| R-16 | Host-fed input | `surface_input(surface, PtahInputEvent)` → consumed bool + ChromeHit; `surface_hit(x,y)`; event kinds pointer / button / axis / key (platform-neutral key + keysym + utf8 + mods) / text / composition update+commit / focus; out: cursor, caret rect, IME enable. Same struct for compositor + Vortex | platform boundary wording (input::Batch stays the internal form); E-A2 reserved enum |
| R-17 | Adopted device, not owned | RHI `device_open` desc: mode OWN \| ADOPT (handles + queue) reserved → UNSUPPORTED. Recovery contract (`gpu-rhi.md:197-203`) gains a not-owned branch: lost → status LOST to host, no self re-create; host re-adopts. No Release on adopted objects | E-RHI1 R1.3 (desc field) + R1.6 (contract wording) |
| R-18 | Backend table API-neutral | flat shim table (`gpu-rhi.md:112-118`) keeps opaque handles + Ptah enums in signatures, no D3D12 / Vulkan structs, versioned `_v1`. Slang source + reflection lock stay in repo. `batches.c3` (R1.4) = pure data stage (scene → batches, no GPU calls) | E-RHI1 R1.3 / R1.4 review checklist |

### Concrete wording edits (lead applies with this doc)
- `engine-abi.md:119-121`, append:
  > `timeout_ms = 0` = non-blocking: dispatch all ready work, never wait.
  > `app_create` flag HOST_DRIVEN: no OS windows, `app_run` → INVALID_STATE.
  > `app_wait_source(app, PtahWaitSource*)` (minor append): `{struct_size, kind FD|HANDLE, value, deadline_ms
  > (UINT32_MAX none), flags NEEDS_MSG_WAIT}`. Linux = one epoll fd (wake eventfd + timerfd + platform fds). Windows =
  > wake HANDLE + NEEDS_MSG_WAIT.
  > `watch_add(app, PtahWatchDesc{struct_size, fd|handle, events, cb}, PtahWatch*)` / `watch_release`: foreign
  > sources dispatched on main inside pump.
  > Window desc `role` (0 NORMAL; LAYER/ANCHORED_POPUP/LOCK/INPUT_PANEL/EXTERNAL reserved → UNSUPPORTED) +
  > `role_desc`. Window events carry `scale_num/scale_den`. Reserved: `surface_input`, `surface_hit`,
  > `surface_frame` (os-shell.md R-15/R-16).
- `engine-abi.md:207` step 4 Check, append:
  > `host_loop.c`: host-owned MsgWaitForMultipleObjectsEx on `app_wait_source`; worker post wakes it (latency
  > recorded); idle 30 s = 0 wakes; event sequence equals `app_run`; reserved roles → UNSUPPORTED; scale den = 96.
- `gpu-rhi.md`:
  - :64 add kinds `Target`, `Fence`.
  - :70 Device line add "desc mode OWN (now) | ADOPT (reserved, os-shell.md R-17)".
  - :89-90 → `pass_begin(Target, clear)`, `frame_submit(signal: Fence?, wait: Fence?)`.
  - §2 :112-118 add "table signatures API-neutral (opaque handles, Ptah enums) → future host-implemented backend
    (os-shell.md 2c b')".
  - §6 add "adopted device: lost → LOST to host, no re-create".
  - R1.3 Check add "Target EXTERNAL / EXPORTABLE / ADOPT → UNSUPPORTED".
  - R1.5 Work add "present = Target SWAPCHAIN; frame-ready producer = waitable".
  - :402-405 replace "Scope set by os-shell.md (pending)" → "Scope: os-shell.md 2b/2c, L5, L7: exportable images
    (DMA_BUF + DRM modifier), SYNC_FD → host syncobj, device by DRM node, CPU-wait fallback".
- `engine-materials.md` §1 after :41 add:
  > Wayland (os-shell.md R-6): window-level = compositor blur via ext-background-effect-v1 region from BEHIND_WINDOW
  > records; client draws tint / rim / edge / shadow; saturation + strength = compositor policy (`verya_shell_v1`).
  > Embedded hosts: BEHIND_WINDOW samples nothing Ptah owns → host composites or the solid fallback applies.
  - M5 :238 add "Linux source: portal contrast / reduced-motion + VeryaOS reduce-transparency key; host-driven: host
    sets".
  - New `M6b [S] blur-region hook`: Check = 3 glass elements → 3 rounded rects; reduced → empty region.
- `src/platform/linux/README.md` at L1: point to this doc's L-steps.

## 4. Linux lane plan (cap 8; WSL2 / Docker headless + lavapipe for agents; HW = Qual)
Test bed: headless sway or tinywl on wlroots 0.20 (`WLR_BACKENDS=headless`), pixels via ext-image-copy-capture.

- L1 Wayland driver skeleton.
  - Work: registry, xdg_toplevel, wgpu Vulkan Wayland surface, poll loop (display fd + eventfd + timerfd), frame
    callbacks (R-4), fractional-scale + viewporter (R-7).
  - Check: hidden open → N frames → close; goldens at 120 / 150 / 180; idle 30 s 0 wakes; 1.5L LP64 suite green.
  - Deps: 1.5L, E-A2 hooks.
- L2 Input.
  - Work: wl_seat, xkbcommon (bounded keymap mmap), cursor-shape (wl_cursor fallback), data-device clipboard
    (bounded pipes), text-input-v3.
  - Check: virtual-keyboard client types → text equal; keymap-size fuzz; clipboard 1 MiB cap.
  - Covers LINUX-02.
- L3 Roles.
  - Work: layer-shell, xdg_popup + positioner + get_popup, decoration negotiation, input region, activation,
    serials.
  - Check: exclusive zone shrinks a test toplevel; outside click → popup_done; SSD request → server_side; shadow
    area not hit.
  - Covers LINUX-01.
- L4 Text.
  - Work: TXT S1-S8 + fontconfig + Linux raster.
  - Check: F15 goldens equal Windows shaping. Covers LINUX-03.
- L5 Vulkan RHI.
  - Work: R3 + dmabuf feedback + syncobj present (implicit fallback), device by DRM node.
  - Check: pixel matrix vs wgpu oracle on lavapipe 0 mismatch; syncobj on / off green.
  - Deps: R1 (R-5 kinds), R2.
- L6 Shell platform.
  - Work: `platform::shell` (foreign-toplevel, LOCK, INPUT_PANEL + input-method, blur region R-6, idle-notify),
    `watch_add` + D-Bus lib (OS4), portal prefs.
  - Check: Shelf demo lists / activates toplevels; lock → locked → unlock; kill lock client → stays locked;
    `dbus-run-session` fuzzed Notify / SNI / dbusmenu; security review.
- L7 Embed (compositor).
  - Work: HOST_DRIVEN app in `tools/linux/ptah-tinywl`: wait source, EXTERNAL surfaces, R-16 input, (a2) dmabuf
    target.
  - Check: chrome pixels via capture; 1000 resizes → fd count + memory stable; GPU-hang seam → LOST path, compositor
    lives; CPU-wait fallback green.
  - Deps: L5, R-3, R-15..R-17.
- L8 a11y + qual hooks.
  - Work: accesskit_unix.
  - Check: pyatspi probe on the Shelf fixture (password value absent). Covers LINUX-04. LINUX-05 = user-run Qual.

Timing (OS11):
- Now: §3 hooks inside E-A2 / E-RHI1 / E-M with Windows tests (no Linux code).
- Before G-W, non-gate, on a free lane after E-A2: 1.5L, L1-L3. They are the evidence for the "platform-boundary
  decision recorded" G-W item (ROADMAP.md:137). Never block G-F / G-W items.
- After G-W: L4-L8.
- The L7 host-driven pieces double as the E-EMB groundwork (Vortex). E-EMB itself = LATER.
- Framework order unchanged. VeryaOS shell bundles = FW-I Lumen proof candidates.

## 5. Compositor asks (VeryaOS, wlroots 0.20 baseline)
- Standard:
  - xdg-shell
  - wlr-layer-shell v5
  - ext-session-lock-v1
  - xdg-decoration (grant server_side)
  - fractional-scale-v1 + viewporter
  - cursor-shape-v1
  - linux-dmabuf v4+ feedback
  - linux-drm-syncobj-v1 (timeline-capable renderer)
  - xdg-activation-v1 (denied → urgent)
  - wlr-foreign-toplevel-management v3 + ext-foreign-toplevel-list-v1 (no ext management merged; MR !156 draft)
  - text-input-v3 ↔ input-method-v2 relay + virtual-keyboard-v1
  - ext-idle-notify-v1
  - ext-image-copy-capture + ext-image-capture-source
  - wlr-output-management
  - ext-workspace-v1 if workspaces [0.20 per secondary source]
  - security-context-v1
- Blur: ext-background-effect-v1 (staging; KWin 6.7, Mutter 51, niri 26.04 support).
  - Stock wlroots has no blur → SceneFX or own Vulkan pass.
  - Lumen params 24 px / sat 1.5 and 36 px / sat 1.8 (`tokens.css:88-89`, `Materials.md:16-28`).
  - Damage expanded by blur radius; reduce-transparency = no blur.
  - KDE blur = legacy, not chosen (OS5).
- Private `verya_shell_v1` (trusted only).
  - Compositor → shell: toggle_launcher / QS / notifications, osd, focus_shelf, toplevel_attention, focused_output.
  - Shell → compositor: material_hint(surface, FROST | CLEAR, radius), reduce_transparency.
- `verya_snap_v1`: `show_snap_chooser(xdg_toplevel, rect, serial)` for CSD clients.
- Privilege gating: spawn shell / lock / osk over a compositor socketpair (`WAYLAND_SOCKET`);
  `wl_display_set_global_filter` limits layer-shell, session-lock, foreign-toplevel-mgmt, input-method,
  virtual-keyboard, output-management, gamma, capture, `verya_*` to them. Sandboxed clients never see them.
- Settings key reduce-transparency; portal backend mirrors appearance keys.
- Embedded host: links `ptah.so`; HOST_DRIVEN app; wait source / pump / `surface_frame` / `surface_input`; wraps
  exported dmabufs as `wlr_buffer`; SYNC_FD → syncobj; native fallback chrome when Ptah init fails.
- GTK: prefers CSD, SSD only if the compositor insists (GTK4 [unverified], MR !6398) → OS15.

## 6. Security (review high at L2, L6, L7, E-EMB)
- Privileged surfaces: layer-shell overlay can spoof lock / polkit → global filter. Polkit dialog shows identity from
  polkit, not client text.
- Lock:
  - Crash → stays locked (spec) → lock bugs = DoS, not bypass. Unlock only on PAM success.
  - PAM on a worker → poster.
  - Password buffer 1 KiB cap, `explicit_bzero`, never in diag / inspector / a11y value / logs.
  - text-input password + sensitive hint.
  - Lock build: no hot reload / inspector / plugins / network. Notifications = count only.
  - Delay inhibitor released only after `locked`.
- D-Bus = untrusted (any session process; radio-sourced BlueZ names, SSIDs):
  - Notify: summary ≤ 256 B, body ≤ 4 KiB, actions ≤ 8, hints ≤ 32.
  - image-data w,h ≤ 1024, bps 8, channels 3|4, rowstride ≥ w·ch, rowstride·h == len (checked mul).
  - Markup b / i / u / a only; links on click via portal, http(s).
  - Per-sender rate + global cap; `replaces_id` same sender only.
  - Identity via `GetConnectionCredentials`, not app_name.
  - SNI pixmap caps; dbusmenu depth ≤ 8, items ≤ 256; LauncherEntry throttled.
  - SSID bytes escaped; bidi controls isolated; lengths capped.
  - MPRIS art file:// via bounded read (3B-2).
  - D-Bus parser = own review (OS4).
- Notification history on disk = file format → caps + fuzz.
- fds, route 2a: keymap mmap MAP_PRIVATE ≤ 1 MiB; dmabuf feedback table size % 16 == 0, capped, read-only;
  clipboard pipes non-blocking, bounded, MIME allowlist; close exactly once; fd-count tests.
- Embedded (both hosts):
  - Shared handles / dmabufs: planes ≤ 4, format / modifier in negotiated list, offset + stride·h ≤ object size,
    handles closed exactly once.
  - Fence / sync_file waits time-bounded on the host thread; GPU hang → LOST to host (RENDER-10 no-latch), never a
    host freeze.
  - Adopted device: Ptah never releases or recreates host objects (R-17).
  - Host-fed input = trusted-host data but still bounds-checked (counts, text ≤ cap, finite coords), fuzzed.
  - Ptah in host = host TCB; C3 fault = host abort (compositor → session loss; Vortex → game crash). Runtime checks
    on (AGENTS.md); no memory-safety claim.
  - Only verified bundles (FW-BI verifier); no plugins / hot reload / inspector in release.
- AT-SPI / UIA: same-user processes drive actions (`accessibility.md:141-142`); existing caps apply.

## 7. Open calls (defaults taken) + roadmap edits
- OS1 Processes: verya-shell + verya-lock + verya-osk [default] vs one per piece.
- OS2 Decorations: embedded [default] vs out-of-process chrome client vs CSD-only.
- OS3 Shell protocols in engine as `platform::shell` C3 values [default] vs raw `wl_display` escape hatch.
- OS4 D-Bus outside engine via `watch_add`, sd-bus / libsystemd (LGPL-2.1, dynamic) [default] vs own parser vs zbus.
- OS5 Blur: ext-background-effect-v1 + `verya_shell_v1` hint [default] vs KDE blur vs private only.
- OS6 Compositor GPU: own device + dmabuf (a2) [default] vs adopt `wlr_vk_renderer_get_device` (a1).
- OS7 Compositor buffers: Ptah-allocated exportable ring as `wlr_buffer` [default] vs host `wlr_swapchain` import.
- OS8 Audio: libwireplumber [default] vs libpulse via pipewire-pulse vs `wpctl`.
- OS9 SNI tray overflow [default] vs none.
- OS10 Badges: Unity LauncherEntry [default] vs none.
- OS11 Timing: hooks now; 1.5L + L1-L3 before G-W on a free lane; L4-L8 after G-W [default] vs all after FW-F.
- OS12 AccessKit bump to 0.25.x at L8 [default] vs older accesskit_unix.
- OS13 Lock auth PAM `verya-lock` = include login [default].
- OS14 Windows LAYER emulation (AppBar): reserve only [default].
- OS15 GTK: compositor insists SSD [default] vs respect CSD.
- OS16 Vortex render path: (a1) adopted device when Vortex = D3D12 / Vulkan, (a2) otherwise [default] vs (a2)
  always. Lead check 2026-11-13: ProjectVortex `.planning/codebase/STACK.md` = Vulkan 1.3 primary backend, VMA,
  SDL3 → (a1) needs E-RHI2 Vulkan backend with ADOPT; (a2) via `VK_KHR_external_memory_win32` works earlier.
- OS17 Hosts without a Ptah backend: (b') host RHI backend table [default] vs (b) high-level draw list.
- OS18 Host native anchor (`PtahNativeWindow{kind HWND|WL_SURFACE|NONE, value}`) for UIA / IME / clipboard on
  EXTERNAL surfaces [default, opaque input only] vs host-forwarded IME + no a11y.
- OS19 Embedded threading: logic + record on the one host-calling thread [default] vs split prepare (main) /
  record (host render thread). Split = later redesign with a doc, not now.
- OS20 Embedded tests on Windows: reserve only [default]; first real consumer builds the Windows (a1/a2) host
  fixture.

ROADMAP.md edits:
- :48 → `- [ ] E-A2 windows/run, provider seam, plugin registry, allowlist abi::*, C3 host; host-loop hooks (wait
  source, watch, pump(0), HOST_DRIVEN) + reserved role/scale/surface fields — engine-abi.md steps 4-6, os-shell.md §3`
- :57 → append `+ blur-region hook M6b (os-shell.md R-6)`
- :62-63 → append `; Target/Fence kinds, ADOPT desc reserved, API-neutral backend table (os-shell.md R-5, R-17,
  R-18)`
- E5 after :81:
  - `- [ ] E-OS1 Wayland driver L1-L3 (evidence for the G-W platform-boundary decision) — os-shell.md`
  - `- [ ] E-OS2 Linux text/RHI/shell/embed/a11y L4-L8 (after G-W) — os-shell.md`
  - Progress script count changes; the commit says why.
- :117 → `- Platform boundary (renderer owns window, input via renderer) [second OS; hooks reserved now + L1-L3 spike —
  os-shell.md §3/§4]`
- :118 → `- MAC-01..05, A11Y-04 [G-W + FW-F done]; LINUX-01..04 → os-shell.md L1-L8, LINUX-05 = user-run Qual`
- Backlog add: `- E-EMB embedded mode for Vortex: HOST_DRIVEN app + EXTERNAL surfaces on Windows, adopted device
  (a1) / shared-handle target (a2), host RHI backend table (b') — os-shell.md §2b/§2c [Vortex commits to embedding;
  Vortex GPU API known]`
- :99 FW-I → append `(Lumen proofs = VeryaOS shell bundles: Shelf, Launcher, QS)`

## Sources
- wlr-layer-shell v5: https://wayland.app/protocols/wlr-layer-shell-unstable-v1
- ext-session-lock-v1: https://wayland.app/protocols/ext-session-lock-v1
- ext-background-effect-v1: https://wayland.app/protocols/ext-background-effect-v1 ; KDE blur:
  https://wayland.app/protocols/kde-blur ; SceneFX: https://github.com/wlrfx/scenefx
- xdg-decoration: https://wayland.app/protocols/xdg-decoration-unstable-v1 ; fractional scale:
  https://wayland.app/protocols/fractional-scale-v1 ; viewporter: https://wayland.app/protocols/viewporter ;
  cursor-shape: https://wayland.app/protocols/cursor-shape-v1
- text-input-v3: https://wayland.app/protocols/text-input-unstable-v3 ; input-method-v2:
  https://wayland.app/protocols/input-method-unstable-v2 ; virtual keyboard:
  https://wayland.app/protocols/virtual-keyboard-unstable-v1
- xdg-activation: https://wayland.app/protocols/xdg-activation-v1 ; foreign toplevel:
  https://wayland.app/protocols/ext-foreign-toplevel-list-v1 ,
  https://wayland.app/protocols/wlr-foreign-toplevel-management-unstable-v1 ,
  https://gitlab.freedesktop.org/wayland/wayland-protocols/-/merge_requests/156
- security-context-v1: https://wayland.app/protocols/security-context-v1
- linux-dmabuf: https://wayland.app/protocols/linux-dmabuf-v1 ; linux-drm-syncobj:
  https://wayland.app/protocols/linux-drm-syncobj-v1
- wlroots docs: https://wlroots.pages.freedesktop.org/wlroots/wlr/types/wlr_linux_drm_syncobj_v1.h.html ,
  .../wlr/types/wlr_scene.h.html , .../wlr/types/wlr_buffer.h.html , .../wlr/render/dmabuf.h.html ,
  .../wlr/render/drm_syncobj.h.html , .../wlr/render/wlr_renderer.h.html , .../wlr/render/vulkan.h.html ;
  0.20 release (secondary): https://www.phoronix.com/news/wlroots-0.20-Sway-1.12-rc1
- wayland-server loop: https://wayland.freedesktop.org/docs/html/apc.html
- Vulkan: https://docs.vulkan.org/refpages/latest/refpages/source/VK_EXT_external_memory_dma_buf.html ,
  .../VK_EXT_image_drm_format_modifier.html , .../VK_KHR_external_semaphore_fd.html ; dma-buf:
  https://docs.kernel.org/driver-api/dma-buf.html
- AccessKit Unix: https://docs.rs/crate/accesskit_unix/latest ,
  https://docs.rs/accesskit_unix/latest/accesskit_unix/struct.Adapter.html
- Notifications 1.3: https://specifications.freedesktop.org/notification/latest/ ; SNI:
  https://specifications.freedesktop.org/status-notifier-item/latest-single ; LauncherEntry:
  https://wiki.ubuntu.com/Unity/LauncherAPI
- Portal appearance keys: https://flatpak.github.io/xdg-desktop-portal/docs/doc-org.freedesktop.impl.portal.Settings.html
- logind: https://www.freedesktop.org/software/systemd/man/latest/org.freedesktop.login1.html ; NM:
  https://networkmanager.dev/docs/api/latest/ ; UPower: https://upower.freedesktop.org/docs/UPower.html ; BlueZ:
  https://github.com/bluez/bluez/blob/master/doc/org.bluez.Adapter.rst ; WirePlumber:
  https://pipewire.pages.freedesktop.org/wireplumber/ ; MPRIS: https://specifications.freedesktop.org/mpris/latest/
- swaylock: https://github.com/swaywm/swaylock ; greetd: https://github.com/kennylevinsen/greetd
- GTK decorations: https://discourse.gnome.org/t/server-side-decorations-in-gtk-a-proposal/16029 ,
  https://gitlab.gnome.org/GNOME/gtk/-/merge_requests/6398
