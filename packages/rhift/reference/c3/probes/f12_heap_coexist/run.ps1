# 2.4h F12 probe runner (throwaway, not a gate step): spec evidence (registry.py over the pinned vk.xml +
# validusage.json) + runtime evidence (heap_probe.c, cl /W4 /WX against the pinned SDK headers) on every Vulkan
# adapter of this box. Output under build/f12_probe (gitignored). Report: docs/architecture/h0-defaults-and-2.4-abi.md
# "2.4h P". Linux (lavapipe): gcc -I<sdk>/Include heap_probe.c -ldl, same source.
$ErrorActionPreference = 'Stop'
$root = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$out = "$root/build/f12_probe"
. "$root/tools/lib/msvc.ps1"
$msvc = Get-Msvc
. "$root/tools/lib/python.ps1"
$python = Get-Python
$deps = Get-Content -LiteralPath "$root/dependencies.json" -Raw | ConvertFrom-Json
$sdk = $deps.vulkan_sdk.root
New-Item -ItemType Directory -Force -Path $out | Out-Null

Write-Host '[spec] registry.py'
& $python -I "$PSScriptRoot/registry.py" "$sdk/share/vulkan/registry"
if ($LASTEXITCODE) { throw "registry.py exit $LASTEXITCODE" }

Write-Host '[runtime] heap_probe.c'
$text = & $msvc.Cl /nologo /std:c11 /W4 /WX "/I$sdk/Include" "/Fo$out/" "/Fe$out/heap_probe.exe" "$PSScriptRoot/heap_probe.c" /link @($msvc.LibPaths) 2>&1 | Out-String
if ($LASTEXITCODE) { throw "cl failed:`n$text" }
& "$out/heap_probe.exe"
if ($LASTEXITCODE) { throw "heap_probe exit $LASTEXITCODE" }
