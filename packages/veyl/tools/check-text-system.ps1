# Focused native text-system/SDK probe; no window, surface or GPU device.
param([switch]$Unchecked)
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot -Parent
$config=Get-Content "$root/config/targets.json" -Raw | ConvertFrom-Json
$backend=$config.targets.'windows-x64'
. "$PSScriptRoot/lib/project.ps1"
. "$PSScriptRoot/build/windows.ps1"
$output="$root/build/text-system"
New-Item -ItemType Directory -Path $output -Force | Out-Null
$native=Build-WindowsNative $root $output $backend $false $false
$cl=Get-ChildItem 'C:/Program Files/Microsoft Visual Studio' -Filter cl.exe -Recurse |
    Where-Object { $_.FullName -match '\\bin\\Hostx64\\x64\\cl.exe$' } |
    Sort-Object FullName -Descending | Select-Object -First 1
& $cl.FullName /nologo /c /std:c++17 /W4 /WX /O2 /MD "/Fo$output/dwrite.obj" "$root/tests/abi/dwrite.cpp"
if ($LASTEXITCODE) { throw 'Independent retained text ABI compilation failed.' }
$sources=@(Get-ProjectSources $root $config $backend)
$safety=if ($Unchecked) { '--safe=no' } else { '--safe=yes' }
& "$root/$($backend.compiler)" compile @sources "$root/tests/data/font_fixture.c3" "$root/tests/platform/windows/dwrite_abi.c3" "$root/tests/unit/font_fallbacks.c3" "$root/tests/unit/text_system.c3" "$root/tests/platform/windows/text_system.c3" "$root/tests/platform/windows/shaped_glyphs.c3" "$root/tests/renderer/text_system.c3" -O1 $safety @($native.CompilerOptions) -o "$output/text-system" @($native.Link) -z "$output/dwrite.obj"
if ($LASTEXITCODE) { throw 'Retained text check compilation failed.' }
foreach ($file in $native.RuntimeFiles) { Copy-Item -LiteralPath $file -Destination $output }
& "$output/text-system.exe"
if ($LASTEXITCODE) { throw 'Actual DirectWrite retained text checks failed.' }
