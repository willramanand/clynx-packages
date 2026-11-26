# Explicit offscreen retained-styled-glyph GPU readback; no native window.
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
$output=Get-VerificationOutput $root $waveState 'styled-line-pixels' $mode 'build/styled-line-pixels'
New-Item -ItemType Directory -Path $output -Force | Out-Null
$native=if ($waveState) { Build-WindowsNative $root $output $backend $false $false $waveState.InputRoot } else { Build-WindowsNative $root $output $backend $false $false }
$sources=if ($waveState) { @(Get-VerificationSources $root $waveState 'runtime' -Relative) } else { @(Get-ProjectSources $root $config $backend | ForEach-Object { Get-VerificationRelativePath $root $_ }) }
$focused=@(foreach ($path in @('tests/data/font_fixture.c3','tests/renderer/styled_line_pixels.c3')) { Resolve-VerificationInput $root $waveState $path -Relative })
$safety=if ($Unchecked) { '--safe=no' } else { '--safe=yes' }
# BEGIN SCOPED VERIFICATION COMPILE
$compileLocationPushed=$false
try {
    if ($waveState) { Push-Location -LiteralPath $waveState.InputRoot; $compileLocationPushed=$true }
    else { Push-Location -LiteralPath $root; $compileLocationPushed=$true }
    & "$root/$($backend.compiler)" compile @(Get-C3InputArguments $sources) @focused -O1 $safety @($native.CompilerOptions) -o "$output/styled-line-pixels" @($native.Link)
} finally { if ($compileLocationPushed) { Pop-Location } }
# END SCOPED VERIFICATION COMPILE
if ($LASTEXITCODE) { throw 'Styled glyph-line pixel compilation failed.' }
foreach ($file in $native.RuntimeFiles) { Copy-Item -LiteralPath $file -Destination $output }
& "$output/styled-line-pixels.exe"
if ($LASTEXITCODE) { throw 'Actual styled glyph-line GPU comparison failed.' }
