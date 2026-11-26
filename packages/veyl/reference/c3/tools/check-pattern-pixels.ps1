# Explicit offscreen PatternSlash/Checkerboard and linear image-filtering GPU
# readback per backend (Auto, DX12, Vulkan); no window or presentation.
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
$output=Get-VerificationOutput $root $waveState 'pattern-pixels' $mode 'build/pattern-pixels'
New-Item -ItemType Directory -Path $output -Force | Out-Null
$inputRoot=if ($waveState) { $waveState.InputRoot } else { $root }
$native=Build-WindowsNative $root $output $backend $false $false $inputRoot
# Relative sources compiled from the input root keep the command line under
# the Windows limit, as in check-focused-runtime.ps1.
$sources=if ($waveState) { @(Get-VerificationSources $root $waveState 'runtime' -Relative) } else { @(Get-ProjectSources $root $config $backend | ForEach-Object { Get-VerificationRelativePath $root $_ }) }
$safety=if ($Unchecked) { '--safe=no' } else { '--safe=yes' }
# Each readback program owns its own main, so each compiles separately.
$programs=[ordered]@{ 'pattern-pixels'='tests/renderer/pattern_pixels.c3'; 'animated-image-pixels'='tests/renderer/animated_image_pixels.c3' }
foreach ($name in $programs.Keys) {
    $focused=@(Resolve-VerificationInput $root $waveState $programs[$name] -Relative)
    # BEGIN SCOPED VERIFICATION COMPILE
    Push-Location -LiteralPath $inputRoot
    try {
        & "$root/$($backend.compiler)" compile @(Get-C3InputArguments $sources) @focused -O1 $safety @($native.CompilerOptions) -o "$output/$name" @($native.Link)
    } finally { Pop-Location }
    # END SCOPED VERIFICATION COMPILE
    if ($LASTEXITCODE) { throw "Pattern pixel check compilation failed: $name." }
}
foreach ($file in $native.RuntimeFiles) { Copy-Item -LiteralPath $file -Destination $output }
foreach ($name in $programs.Keys) {
    foreach ($selected in @('Auto','DX12','Vulkan')) {
        & "$output/$name.exe" $selected
        if ($LASTEXITCODE) { throw "Actual pattern GPU pixel comparison failed: $name $selected." }
    }
}
