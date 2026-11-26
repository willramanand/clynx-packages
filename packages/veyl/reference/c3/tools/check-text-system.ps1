# Focused native text-system/SDK probe; no window, surface or GPU device.
[CmdletBinding()]
param([switch]$Unchecked, [string]$Wave)
. "$PSScriptRoot/lib/quiet-gate.ps1"
if (Invoke-QuietGate $PSCommandPath $MyInvocation.PSCommandPath $PSBoundParameters) { return }
$VerbosePreference = 'SilentlyContinue'  # here -Verbose only means "show the full output"
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot -Parent
. "$PSScriptRoot/lib/verification-wave.ps1"
$waveState=Get-VerificationWave $root $Wave
$config=if ($waveState) { $waveState.Config } else { Get-Content "$root/config/targets.json" -Raw | ConvertFrom-Json }
$backend=Get-VerificationBackend $root $waveState $config.targets.'windows-x64'
. "$PSScriptRoot/lib/project.ps1"
. "$PSScriptRoot/build/windows.ps1"
$mode=if ($Unchecked) { 'unchecked' } else { 'checked' }
$output=Get-VerificationOutput $root $waveState 'text-system' $mode 'build/text-system'
New-Item -ItemType Directory -Path $output -Force | Out-Null
$native=if ($waveState) { Build-WindowsNative $root $output $backend $false $false $waveState.InputRoot } else { Build-WindowsNative $root $output $backend $false $false }
$cl=Get-ChildItem 'C:/Program Files/Microsoft Visual Studio' -Filter cl.exe -Recurse |
    Where-Object { $_.FullName -match '\\bin\\Hostx64\\x64\\cl.exe$' } |
    Sort-Object FullName -Descending | Select-Object -First 1
& $cl.FullName /nologo /c /std:c++17 /W4 /WX /O2 /MD "/Fo$output/dwrite.obj" (Resolve-VerificationInput $root $waveState 'tests/abi/dwrite.cpp')
if ($LASTEXITCODE) { throw 'Independent retained text ABI compilation failed.' }
$sources=if ($waveState) { @(Get-VerificationSources $root $waveState 'runtime' -Relative) } else { @(Get-ProjectSources $root $config $backend | ForEach-Object { Get-VerificationRelativePath $root $_ }) }
$focused=@(foreach ($path in @('tests/data/font_fixture.c3','tests/platform/windows/dwrite_abi.c3','tests/unit/font_fallbacks.c3','tests/unit/text_system.c3','tests/platform/windows/text_system.c3','tests/platform/windows/shaped_glyphs.c3','tests/unit/glyph_images.c3','tests/platform/windows/glyph_images.c3','tests/unit/glyph_raster.c3','tests/platform/windows/glyph_raster.c3','tests/renderer/text_system.c3')) { Resolve-VerificationInput $root $waveState $path -Relative })
$safety=if ($Unchecked) { '--safe=no' } else { '--safe=yes' }
# BEGIN SCOPED VERIFICATION COMPILE
$compileLocationPushed=$false
try {
    if ($waveState) { Push-Location -LiteralPath $waveState.InputRoot; $compileLocationPushed=$true }
    else { Push-Location -LiteralPath $root; $compileLocationPushed=$true }
    & "$root/$($backend.compiler)" compile @(Get-C3InputArguments $sources) @focused -O1 $safety @($native.CompilerOptions) -o "$output/text-system" @($native.Link) -z "$output/dwrite.obj"
} finally { if ($compileLocationPushed) { Pop-Location } }
# END SCOPED VERIFICATION COMPILE
if ($LASTEXITCODE) { throw 'Retained text check compilation failed.' }
foreach ($file in $native.RuntimeFiles) { Copy-Item -LiteralPath $file -Destination $output }
& "$output/text-system.exe"
if ($LASTEXITCODE) { throw 'Actual DirectWrite retained text checks failed.' }
