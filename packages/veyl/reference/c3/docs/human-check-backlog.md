# Human check backlog

Deferred by user 2026-11-13: agents keep implementing; these need a person at a
visible desktop / real device. Nothing here is reported as passed until run.
Add rows as waves land; tick with date + evidence path when run.

| ID | Check | Needs | Feeds | Added by | Status |
|---|---|---|---|---|---|
| Q1 | Visible two-window resize, DPI change, monitor move | 2 monitors, mixed DPI | WINDOW-05, CORE-09 | gate plan | open |
| Q2 | Real IME (MS Japanese, Chinese), emoji panel, clipboard ↔ Notepad/Word | IME installed | INPUT-10 | gate plan | open |
| Q3 | Narrator + NVDA: focus, invoke, value, text selection, scroll | NVDA | A11Y-02/05 | gate plan | open |
| Q4 | Touch + pen gestures (tap, pan, pinch, long press) | touch hardware | INPUT-07 | gate plan | open |
| Q5 | Bidi caret, Devanagari, CJK, emoji at 100/150/200% | — | TEXT-10, INPUT-09 | gate plan | open |
| Q6 | Folder dialog cancel, prompts, open_url, jump list/menus | — | WINDOW-04 | gate plan | open |
| Q7 | Package launch on clean VM | clean Windows VM | TOOLS-04 | gate plan | open |
| Q8 | Visible GPU driver loss recovery (optional) | — | RENDER-10 | gate plan | open |
| Q9 | Visible workbench review of takeover checkpoint (typing, search, maximize, About) | — | WINDOW-05 | takeover | open |
| Q10 | RTL layout + vertical writing modes (vertical-rl/lr) visible review: mirroring, caret, selection, mixed scripts | — | LAYOUT-09 | W2.5 | postponed (K10) |
| Q10a | RTL at 100/150/200%: Arabic/Hebrew + Latin/digits in label, paragraph, editor; arrows, Ctrl+arrows, Home/End, drag select, Arabic IME; RTL list starts right; mirrored back icon; Narrator | Arabic keyboard | LAYOUT-09 | `layout-direction.md` | postponed (K10) |
| Q11 | Blend modes at 100/150/200%: all 17 modes over photo + gradient vs browser reference screenshots; group opacity on overlapping cards; text in multiply group | browser | RENDER-09 | `blend-layers.md` | open |
| Q12 | Image panel at 100/150/200%: slow file → loading ~200 ms, corrupt → fallback; 5 fits on landscape/portrait/tiny; GIF reduce-motion; svg path/data/external + rotation; small LRU no flicker | — | RENDER-10 | `image-cache.md` | open |
| Q13 | App facade: toast shows + click/button response reaches app; jump list tasks appear and launch; restart relaunches (from callback + menu); system bell audible; battery-saver toggle fires power event | laptop/battery saver | CORE-10, WINDOW-04 | `app-facade.md` | open |
| Q10b | Vertical at 100/150/200%: JP vertical-rl paragraph w/ Latin, digits, 「」、。ー; upright vs sideways; caret/selection/arrows; MS-IME candidate beside column; scroll starts right; vertical-lr; Narrator | MS-IME | LAYOUT-09 | `writing-modes.md` | postponed (K10) |
| Q14 | Narrator on FW-F slice: counter, typing/caret/selection reading, "item n of 10000", popover, theme switch silent | Narrator | A11Y-05 | `accessibility.md` | open |
| Q14a | NVDA on FW-F slice, same checks incl. browse/focus mode | NVDA | A11Y-05 | `accessibility.md` | open |
| Q14b | Narrator + MS Japanese IME composition in `text-input` | MS-IME, Narrator | A11Y-05, INPUT-10 | `accessibility.md` | open |
| Q15 | Magnifier/Narrator caret tracking at 100/150/200% | — | A11Y-05 | `accessibility.md` | open |
| Q16 | Windows Voice Access invoke-by-name | Voice Access | A11Y-05 | `accessibility.md` | open |
| Q17 | Visible + cold (post-reboot) start and settled idle on a second machine with integrated GPU, via `tools/measure-startup-idle.ps1` | iGPU machine, PresentMon optional | E-SB | `engine-startup-idle-budgets.md` | open |
| Q18 | No-GPU VM: workbench in a Windows VM (Hyper-V/VirtualBox default display, no GPU passthrough) and over RDP starts on WARP, draws, materials show solid fallback, diag logs `software_adapter`; after E-RHI2 same on a Linux VM (lavapipe) | VM host | E-RHI | `gpu-rhi.md` §9 | open |
