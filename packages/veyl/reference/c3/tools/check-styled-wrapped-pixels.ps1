# Explicit offscreen retained styled-wrapped GPU readback; no native window.
[CmdletBinding()]
param([switch]$Unchecked, [string]$Wave)
. "$PSScriptRoot/lib/quiet-gate.ps1"
if (Invoke-QuietGate $PSCommandPath $MyInvocation.PSCommandPath $PSBoundParameters) { return }
$VerbosePreference = 'SilentlyContinue'  # here -Verbose only means "show the full output"
$ErrorActionPreference='Stop'
$root=[IO.Path]::GetFullPath((Split-Path $PSScriptRoot -Parent))
. "$PSScriptRoot/lib/verification-wave.ps1"
$waveState=Get-VerificationWave $root $Wave
$config=if ($waveState) { $waveState.Config } else { Get-Content "$root/config/targets.json" -Raw | ConvertFrom-Json }
$backend=Get-VerificationBackend $root $waveState $config.targets.'windows-x64'
. "$PSScriptRoot/lib/project.ps1"
. "$PSScriptRoot/build/windows.ps1"
$mode=if ($Unchecked) { 'unchecked' } else { 'checked' }
$output=[IO.Path]::GetFullPath((Get-VerificationOutput $root $waveState 'styled-wrapped-pixels' $mode 'build/styled-wrapped-pixels'))
New-Item -ItemType Directory -Path $output -Force | Out-Null
$compileRoot=if ($waveState) { [IO.Path]::GetFullPath($waveState.InputRoot) } else { $root }
# Native helpers receive absolute workspace/output/input paths. C3 inputs stay
# relative to their scoped compile root (including font $embed paths).
$native=Build-WindowsNative $root $output $backend $false $false $compileRoot
$sources=if ($waveState) {
    @(Get-VerificationSources $root $waveState 'runtime' -Relative)
} else {
    @(Get-ProjectSources $root $config $backend | ForEach-Object { [IO.Path]::GetRelativePath($compileRoot,$_).Replace('\','/') })
}
$focused=@(foreach ($path in @('tests/data/font_fixture.c3','tests/renderer/styled_wrapped_pixels.c3')) {
    $inputPath=Resolve-VerificationInput $root $waveState $path
    [IO.Path]::GetRelativePath($compileRoot,[IO.Path]::GetFullPath($inputPath)).Replace('\','/')
})
$safety=if ($Unchecked) { '--safe=no' } else { '--safe=yes' }
$compileLocationPushed=$false
try {
    Push-Location -LiteralPath $compileRoot; $compileLocationPushed=$true
    & "$root/$($backend.compiler)" compile @(Get-C3InputArguments $sources) @focused -O1 $safety @($native.CompilerOptions) -o "$output/styled-wrapped-pixels" @($native.Link)
} finally { if ($compileLocationPushed) { Pop-Location } }
if ($LASTEXITCODE) { throw 'Styled-wrapped pixel compilation failed.' }
foreach ($file in $native.RuntimeFiles) { Copy-Item -LiteralPath $file -Destination $output }
& "$output/styled-wrapped-pixels.exe"
if ($LASTEXITCODE) { throw 'Actual retained styled-wrapped GPU comparison failed.' }
