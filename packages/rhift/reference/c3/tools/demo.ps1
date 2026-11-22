# M1 1.10 P manual demo: builds the Rhift static lib + tests/c/demo/triangle_window.c, runs it (window until closed).
#   pwsh -NoProfile -File tools/demo.ps1 [-Adapter warp|hw] [-Backend d3d12|vulkan] [-Frames N]
#     [-Present fifo|mailbox|immediate] [-Waitable] [-DComp]
# H0d: -Present picks the present mode (create = query: UNSUPPORTED prints its INFO reason); -Waitable = WAITABLE
# max_latency 1 (acquire waits, wait stats printed); -DComp = DirectComposition + premultiplied alpha (D3D12 only).
# -Frames 0 (default) = until the window is closed (or Esc). Output lands in build/demo/.
param([ValidateSet('warp', 'hw')][string]$Adapter = 'hw', [ValidateSet('d3d12', 'vulkan')][string]$Backend = 'd3d12',
      [int]$Frames = 0, [ValidateSet('fifo', 'mailbox', 'immediate')][string]$Present = 'fifo', [switch]$Waitable,
      [switch]$DComp)
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path "$PSScriptRoot/..").Path
. "$root/tools/lib/msvc.ps1"
$msvc = Get-Msvc
$dir = "$root/build/demo"
New-Item -ItemType Directory -Force -Path $dir | Out-Null
& pwsh -NoProfile -File "$root/tools/c3c.ps1" build rhift *> "$dir/c3c.txt"
if ($LASTEXITCODE) { Get-Content "$dir/c3c.txt" | Select-Object -Last 20; throw 'c3c build rhift failed' }
& $msvc.Cl /nologo /std:c11 /W4 /WX "/I$root/include" /MT "/Fo$dir/" "/Fe$dir/triangle_window.exe" `
    "$root/tests/c/demo/triangle_window.c" /link @($msvc.LibPaths) "$root/build/rhift/rhift.lib" user32.lib
if ($LASTEXITCODE) { throw 'cl failed' }
$env:RHIFT_TEST_BACKEND = $Backend; $env:RHIFT_TEST_ADAPTER = $Adapter
$env:RHIFT_DEMO_PRESENT = $Present
$env:RHIFT_DEMO_WAITABLE = if ($Waitable) { '1' } else { '0' }
$env:RHIFT_DEMO_DCOMP = if ($DComp) { '1' } else { '0' }
& "$dir/triangle_window.exe" $Frames
exit $LASTEXITCODE
