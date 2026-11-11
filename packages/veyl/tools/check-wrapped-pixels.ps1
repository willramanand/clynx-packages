# Explicit offscreen wrapped-text GPU readback; no window or presentation.
param([switch]$Unchecked)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$config = Get-Content "$root/config/targets.json" -Raw | ConvertFrom-Json
$backend = $config.targets.'windows-x64'
. "$PSScriptRoot/lib/project.ps1"
. "$PSScriptRoot/build/windows.ps1"
$output = "$root/build/wrapped-pixels"
New-Item -ItemType Directory -Path $output -Force | Out-Null
$native = Build-WindowsNative $root $output $backend $false $false
$sources = @(Get-ProjectSources $root $config $backend)
$safety = if ($Unchecked) { '--safe=no' } else { '--safe=yes' }
& "$root/$($backend.compiler)" compile @sources "$root/tests/data/font_fixture.c3" "$root/tests/renderer/wrapped_pixels.c3" -O1 $safety @($native.CompilerOptions) -o "$output/wrapped-pixels" @($native.Link)
if ($LASTEXITCODE) { throw 'Wrapped pixel check compilation failed.' }
foreach ($file in $native.RuntimeFiles) { Copy-Item -LiteralPath $file -Destination $output }
& "$output/wrapped-pixels.exe"
if ($LASTEXITCODE) { throw 'Actual wrapped-text GPU pixel comparison failed.' }
