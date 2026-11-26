# Upstream drift audit (2026-11-13)

Research lane, read-only. Pin `f0d896f2c18a543335eb155f729d36b624695591` (2026-11-09) confirmed in
`config/upstream-{api,windows}-sources.json`, `docs/port-map.md:55`, `native/{layout,path,svg,text}/pin.json`.
121 cached pinned files (96 gpui + 25 gpui_windows) re-hashed → all match index.

## Findings

- Manifest mostly exists: `config/api-parity-map.json` 1854 rows; 327 `src/` paths → 59 upstream gpui files, 0 stale.
- Hole: no gpui_windows mappings → Windows provenance only in comments.
- Upstream `crates/gpui_wgpu` (wgpu_renderer.rs, shaders.wgsl) never referenced; closer source for our wgpu backend
  than `gpui_windows/directx_renderer.rs` + `shaders.hlsl`. Add to Windows source index.
- Parity map lists 9 tooltip ids `missing` → stale after 1.5A merge; update rows.

### Missing attribution (derived from upstream; confirm, then stamp full `crates/…/src/` paths)
- `src/platform/windows/native/window.c` (no header; :265 = gw/events.rs:1451), `input_wheel.h:31-32` (gw/system_settings.rs, events.rs).
- `src/ui/container_query/lifecycle.c3` (g/elements/container_query.rs).
- `src/ui/views/cache_{key,nodes,paint,layout,dependencies,piece_values,transaction}.c3` (g/view.rs).
- `src/ui/style/{grid,cursor,opacity}.c3` (g/style.rs, styled.rs); `src/ui/animation/timeline.c3` (elements/animation.rs).
- `src/platform/windows/{clipboard,clipboard_raw,clipboard_images*,keyboard_raw,preferences*,cursor_visibility*}.c3` (30 of 57 files in dir unattributed).
- `src/core/action.c3`, `src/input/{keystroke_names,logical_bindings}.c3`, `src/ui/window/file_drop.c3`, `src/layout/taffy/backend.c3`.

### Path quality
- Shorthand `gpui_windows/<file>.rs` (no `crates/…/src/`) in clipboard_items/values.c3, windows/{clipboard_items,credentials,display_refresh,font_alias,font_fallbacks,font_runs}.c3, platform/window_chrome.c3, text/runs.c3.
- `src/platform/displays.c3:1` malformed ("PlatformDisplay/app.rs").
- 18 bare `window.rs:N` / `platform.rs:N` / `dispatcher.rs:N` refs ambiguous between crates.
- All 68 `file.rs:N` refs in range at pin; spot checks match.

### Doc drift
- `port-inventory.md:83,86,87` still say Animation / desktop services / Accessibility "Missing".
- `text-stack.md` promises a port-map F15 entry; absent.

### Undocumented divergences
1. Renderer adapts gw/directx_renderer.rs, not gpui_wgpu.
2. Path AA: CPU A8 masks vs upstream 4x MSAA at pin (`paths.md` describes ours, not the divergence).
3. `window.c:250-251` defers WM_DISPLAYCHANGE/WM_MOVE (matches post-pin fix #66855).
4. `window.c:474` `CW_USEDEFAULT` placement (cf. #61459).

## Upstream since pin

Main `83df5df6` (2026-11-13): 60 commits, 274 files. g/window.rs 8 commits, scene.rs 5, platform.rs 4, geometry.rs 3,
app.rs 2, path_builder.rs 1 (+ new path_winding.rs 842 lines), line.rs 1, svg 1; element.rs / div.rs / line_wrapper.rs 0;
gpui_windows 8 (shaders.hlsl 6). [compare](https://github.com/zed-industries/zed/compare/f0d896f2c18a543335eb155f729d36b624695591...83df5df635ed97ca6425d16659ad0307865ed93b)

Worth porting (order):
1. [#66809](https://github.com/zed-industries/zed/pull/66809) path renderer: lyon tessellation + MSAA → winding-number
   coverage, CPU-binned monotone quadratics. Stales native/path Lyon pin; closes path edge-AA gap
   (`port-inventory.md:81`). Needs design doc.
2. [#66812](https://github.com/zed-industries/zed/pull/66812) Levien closed-form blurred rounded-rect shadow → quad.wgsl. Small.
3. [#61459](https://github.com/zed-industries/zed/pull/61459) new windows open on active window's display. Small.
4. Renderer perf: [#66806](https://github.com/zed-industries/zed/pull/66806), [#66807](https://github.com/zed-industries/zed/pull/66807),
   [#66810](https://github.com/zed-industries/zed/pull/66810) (drops `paint_layer` bounds param), [#66811](https://github.com/zed-industries/zed/pull/66811),
   [#66898](https://github.com/zed-industries/zed/pull/66898). Measure our renderer first (W4B).
5. [#66896](https://github.com/zed-industries/zed/pull/66896) SVG `TimedTransformation` (new API).
6. [#66855](https://github.com/zed-industries/zed/pull/66855) already matched. Skip #66852, #66772, #65671.

## Proposed drift check (not built)

Manifest `config/upstream-drift-map.json`:
```json
{"schema":1,"repository":"zed-industries/zed","pin":"f0d896f2…","kit_pin":"0a2a6433…",
 "source_indexes":["config/upstream-api-sources.json","config/upstream-windows-sources.json"],
 "modules":[{"id":"text/wrapper","src":["src/text/wrapper/*.c3"],
   "upstream":[{"path":"crates/gpui/src/text_system/line_wrapper.rs","ranges":["546-560"]}],
   "status":"ported|partial|divergent|no-upstream","divergence_doc":"docs/architecture/text-stack.md#problem"}],
 "watch":["crates/gpui_wgpu/src/","crates/gpui/src/path_winding.rs"]}
```
Seed: parity-map inversion + attribution scan + hand gpui_windows section.

`tools/upstream-drift.py`: load manifest → `sync-api-sources.py --check` → blobless sparse mirror `.local/zed-mirror`
(`--filter=blob:none`, `crates/gpui*`) → `git diff --name-status -M <pin> <new>` over mapped + watched paths →
per-file `git log` → `-U0` hunks vs `ranges` / `file.rs:N` refs ("anchored ref touched") → report per module →
lint (unmapped src files, ambiguous/shorthand refs) → advisory non-zero exit; `--offline` via GitHub compare API.
