[CmdletBinding()]
param([switch]$Unchecked, [string]$Wave, [string]$Entry, [switch]$Fast)
. "$PSScriptRoot/lib/quiet-gate.ps1"
if (Invoke-QuietGate $PSCommandPath $MyInvocation.PSCommandPath $PSBoundParameters) { return }
$VerbosePreference = 'SilentlyContinue'  # here -Verbose only means "show the full output"
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
. "$PSScriptRoot/lib/verification-wave.ps1"
. "$PSScriptRoot/lib/project.ps1"
$waveState=Get-VerificationWave $root $Wave
if ($Entry -and $Entry -notmatch '^tests/focused/[A-Za-z0-9_-]+\.c3$') { throw 'Focused entry must be a C3 file directly inside tests/focused.' }
# Frozen waves were layer-gated at freeze (manifest stamp checked above).
if (!$waveState) { Invoke-LayerBoundaryCheck $root }
$compiler = "$root/.local/toolchain/c3/c3c.exe"
& "$PSScriptRoot/check-fp-math.ps1"
. "$PSScriptRoot/build/layout.ps1"
$layout = if ($waveState) { Build-LayoutNative $root -ProjectSourceRoot $waveState.InputRoot } else { Build-LayoutNative $root }
. "$PSScriptRoot/build/path.ps1"
$pathKernel = if ($waveState) { Build-PathNative $root -ProjectSourceRoot $waveState.InputRoot } else { Build-PathNative $root }
. "$PSScriptRoot/build/svg.ps1"
$svgKernel = if($waveState){Build-SvgNative $root -ProjectSourceRoot $waveState.InputRoot}else{Build-SvgNative $root}
. "$PSScriptRoot/build/image.ps1"
$imageKernel = if($waveState){Build-ImageNative $root -ProjectSourceRoot $waveState.InputRoot}else{Build-ImageNative $root}
. "$root/tools/build/text.ps1"
$textKernel = Build-TextNative $root
$config = if ($waveState) { $waveState.Config } else { Get-Content "$root/config/targets.json" -Raw | ConvertFrom-Json }
$sources = @()
if ($waveState) { $sources=@(Get-VerificationSources $root $waveState 'portable' -Relative) }
else {
    foreach ($directory in $config.portableCheckDirectories) { $sources += Get-ChildItem "$root/$directory" -Filter *.c3 -Recurse | Sort-Object FullName | ForEach-Object FullName }
    foreach ($file in $config.portableCheckFiles) { $sources += "$root/$file" }
    $sources += Get-ChildItem "$root/tests/unit" -Filter *.c3 | Where-Object Name -ne runner.c3 | Sort-Object FullName | ForEach-Object FullName
    # Match frozen-wave path shape; absolute paths exceed Windows' command-line
    # limit as the portable facade grows. Compile from the explicit source root.
    $sources = @($sources | ForEach-Object { Get-VerificationRelativePath $root $_ })
}
$safety = if ($Unchecked) { '--safe=no' } else { '--safe=yes' }
$mode = if ($Unchecked) { 'unchecked' } else { 'checked' }
$case='portable'; $liveOutput='build/portable-checks'
if ($Fast -and !$Entry) { $case='portable-fast'; $liveOutput='build/portable-fast-checks' }
if ($Entry) {
    $sources=@($sources | Where-Object { ($_ -replace '\\','/') -ne 'tests/support/main.c3' })
    $sources+=Resolve-VerificationInput $root $waveState $Entry -Relative
    $case='portable-focused-'+[IO.Path]::GetFileNameWithoutExtension($Entry)
    if ($Fast) { $case+='-fast' }
    $liveOutput='build/'+$case+'-'+$mode
}
$output = Get-VerificationOutput $root $waveState $case $mode $liveOutput
New-Item -ItemType Directory -Path $output -Force | Out-Null
$link = $layout.Link + $pathKernel.Link + $svgKernel.Link + $textKernel.Link + $imageKernel.Link
# BEGIN SCOPED VERIFICATION COMPILE
$compileLocationPushed=$false
try {
    if ($waveState) { Push-Location -LiteralPath $waveState.InputRoot; $compileLocationPushed=$true }
    else { Push-Location -LiteralPath $root; $compileLocationPushed=$true }
    $optimization=if ($Fast) { '-O0' } else { '-O1' }
    & $compiler compile @(Get-C3InputArguments $sources) $optimization $safety --wincrt=dynamic --fp-math=strict -o "$output/core-ui-checks" @link
} finally { if ($compileLocationPushed) { Pop-Location } }
# END SCOPED VERIFICATION COMPILE
if ($LASTEXITCODE) { throw 'Portable core/UI compilation failed.' }
foreach ($file in ($layout.RuntimeFiles + $pathKernel.RuntimeFiles + $svgKernel.RuntimeFiles + $textKernel.RuntimeFiles + $imageKernel.RuntimeFiles)) { Copy-Item -LiteralPath $file -Destination $output }
& "$output/core-ui-checks.exe"
if ($LASTEXITCODE) { throw 'Portable core/UI checks failed.' }
# Framework layer (separate target, R9): runs with the full live suite, not for focused entries or frozen waves.
if (!$Entry -and !$waveState) {
    & "$PSScriptRoot/check-framework.ps1" -Fast:$Fast -Unchecked:$Unchecked
    if ($LASTEXITCODE) { throw 'Framework compiler checks failed.' }
    & "$PSScriptRoot/check-framework-bundle.ps1" -Fast:$Fast -Unchecked:$Unchecked
    if ($LASTEXITCODE) { throw 'fw::bundle checks failed.' }
}
if ($Entry) { Write-Host "Focused portable entry passed: $Entry ($optimization $safety); full-suite qualification is separate." }
elseif ($Fast) { Write-Host 'Fast full portable development preflight passed; optimized milestone verification remains required.' }
