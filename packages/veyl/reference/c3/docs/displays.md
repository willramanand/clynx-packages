# Copied read-only display snapshots

`platform::displays.capture(&snapshot)` copies up to 64 monitors into resource-free
C3 values. Info contains bounds, work area, primary status, copied UTF8 name and
preferred monitor resource-scale percentage. Snapshot supplies count/id/primary/
info and bounded chunk copies; Info supplies bounded `copy_name` and
`preferred_scale`. Typed DisplayIds are 1-based and valid for that snapshot identity,
including ordinary value copies, rather than persistent native monitor handles.

Rectangles are signed caller screen coordinates tagged with captured DPI-awareness
mode. Preferred resource scale is explicitly distinct from authoritative Window
DPI. Capture preserves the caller's awareness, does not create a window and never
changes process/thread DPI settings. Native HMONITOR values stay private.

All enumeration, callback, conversion, geometry, scale and primary checks stage
before a fresh overflow-checked identity and output are published. Failed capture
leaves caller output unchanged. Empty captures are valid and primary returns
NO_PRIMARY; nonempty captures require exactly one primary. Invalid/stale/foreign
IDs and insufficient output capacity fail explicitly before writes.

Snapshots own no OS resources or leases. Copying them copies their values; no
thread ownership or automatic retention is implied. The Windows adapter uses
read-only monitor information, resource-scale and awareness queries. See
[T139 evidence](validation-history.md#validation-t139). Hotplug/topology transactions, authoritative
Window DPI, fullscreen/chrome and broad multi-monitor/platform qualification remain.
