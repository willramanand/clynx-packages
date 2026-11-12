param([switch]$Unchecked, [string]$Wave)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
. "$PSScriptRoot/lib/verification-wave.ps1"
$waveState=Get-VerificationWave $root $Wave
$compiler = "$root/.local/toolchain/c3/c3c.exe"
. "$PSScriptRoot/build/layout.ps1"
$layout = if ($waveState) { Build-LayoutNative $root -ProjectSourceRoot $waveState.InputRoot } else { Build-LayoutNative $root }
. "$PSScriptRoot/build/path.ps1"
$pathKernel = if ($waveState) { Build-PathNative $root -ProjectSourceRoot $waveState.InputRoot } else { Build-PathNative $root }
. "$PSScriptRoot/build/svg.ps1"
$svgKernel = Build-SvgNative $root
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
$output = Get-VerificationOutput $root $waveState 'portable' $mode 'build/portable-checks'
New-Item -ItemType Directory -Path $output -Force | Out-Null
$link = $layout.Link + $pathKernel.Link + $svgKernel.Link + $textKernel.Link
# BEGIN SCOPED VERIFICATION COMPILE
$compileLocationPushed=$false
try {
    if ($waveState) { Push-Location -LiteralPath $waveState.InputRoot; $compileLocationPushed=$true }
    else { Push-Location -LiteralPath $root; $compileLocationPushed=$true }
    & $compiler compile @sources -O1 $safety --wincrt=dynamic -o "$output/core-ui-checks" @link
} finally { if ($compileLocationPushed) { Pop-Location } }
# END SCOPED VERIFICATION COMPILE
if ($LASTEXITCODE) { throw 'Portable core/UI compilation failed.' }
foreach ($file in ($layout.RuntimeFiles + $pathKernel.RuntimeFiles + $svgKernel.RuntimeFiles + $textKernel.RuntimeFiles)) { Copy-Item -LiteralPath $file -Destination $output }
& "$output/core-ui-checks.exe"
if ($LASTEXITCODE) { throw 'Portable core/UI checks failed.' }
