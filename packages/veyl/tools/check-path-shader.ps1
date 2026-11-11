# Explicit headless GPU-device check; no native window or surface is created.
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$config = Get-Content "$root/config/targets.json" -Raw | ConvertFrom-Json
$backend = $config.targets.'windows-x64'
. "$PSScriptRoot/lib/project.ps1"
. "$PSScriptRoot/build/windows.ps1"
$output = "$root/build/path-shader"
New-Item -ItemType Directory -Path $output -Force | Out-Null
$native = Build-WindowsNative $root $output $backend $false $false
$sources = @(Get-ProjectSources $root $config $backend)
$link = $native.Link
$options = $native.CompilerOptions
& "$root/$($backend.compiler)" compile @sources "$root/tests/renderer/path_shader.c3" -O1 --safe=yes @options -o "$output/path-shader" @link
if ($LASTEXITCODE) { throw 'Headless shader check compilation failed.' }
foreach ($file in $native.RuntimeFiles) { Copy-Item -LiteralPath $file -Destination $output }
& "$output/path-shader.exe"
if ($LASTEXITCODE) { throw 'Actual headless wgpu shader/pipeline validation failed.' }
