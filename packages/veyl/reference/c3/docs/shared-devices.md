
## Foreground device-loss recovery

A separate atomic device-loss flag distinguishes recovery from fatal generic
validation errors. At the next nonzero-size draw, the renderer stages a healthy
context and per-window GPU resources while retaining the native window, checked
renderer address, input identity and frame preferences. DXGI requires the old
surface to retire before replacement. Failed admission preserves a closable
owner/context with no surface; the error propagates, leaving caller retry policy
explicit. The production loop does not automatically retry initialization faults.

Successful recovery skips one draw. Host retains pending presentation and refreshes
text capability before uploading the retained CPU scene. Peers on the old device
recover independently and may join the new healthy shared context; buffers,
textures, lazy image pages and surfaces remain per-window. No idle polling timer
is added. Tests destroy an actual wgpu device and explicitly inject its loss
notification, because the pinned intentional-destroy call does not emit that
notification itself. Vulkan/D3D12 close-either/failure tests do not qualify an
actual driver reset or every native wgpu abort path.
