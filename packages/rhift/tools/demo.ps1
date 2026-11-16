# M1 1.10 P manual demo: builds the Rhift static lib + tests/c/demo/triangle_window.c, runs it (window until closed).
#   pwsh -NoProfile -File tools/demo.ps1 [-Adapter warp|hw] [-Backend d3d12|vulkan] [-Frames N]
# -Frames 0 (default) = until the window is closed (or Esc). Output lands in build/demo/.
param([ValidateSet('warp', 'hw')][string]$Adapter = 'hw', [ValidateSet('d3d12', 'vulkan')][string]$Backend = 'd3d12',
      [int]$Frames = 0)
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
& "$dir/triangle_window.exe" $Frames
exit $LASTEXITCODE
