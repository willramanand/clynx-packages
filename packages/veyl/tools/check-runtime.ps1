# Complete manifest test-entry runtime only; no project window or GPU smoke.
# Tooling and intentional compiler-rejection checks remain in check.ps1.
[CmdletBinding()]
param([switch]$Unchecked, [string]$Target='windows-x64', [string]$Wave)
. "$PSScriptRoot/lib/quiet-gate.ps1"
if (Invoke-QuietGate $PSCommandPath $MyInvocation.PSCommandPath $PSBoundParameters) { return }
$VerbosePreference = 'SilentlyContinue'  # here -Verbose only means "show the full output"
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot -Parent
. "$PSScriptRoot/lib/verification-wave.ps1"
$waveState=Get-VerificationWave $root $Wave
$config=if ($waveState) { $waveState.Config } else { Get-Content "$root/config/targets.json" -Raw | ConvertFrom-Json }
$property=$config.targets.PSObject.Properties[$Target]
if (!$property) { throw "Unknown target '$Target'. See config/targets.json." }
$backend=Get-VerificationBackend $root $waveState $property.Value
if (!$backend.implemented) { throw "Target '$Target' is not implemented: $($backend.reason)" }
. "$PSScriptRoot/lib/project.ps1"
. (Join-Path $root $backend.builder)
$mode=if ($Unchecked) { 'unchecked' } else { 'checked' }
$output=Get-VerificationOutput $root $waveState "runtime-$Target" $mode "build/runtime-$Target-$mode"
New-Item -ItemType Directory -Path $output -Force | Out-Null
$native=if ($waveState) { & $backend.buildFunction $root $output $backend $true $false $waveState.InputRoot } else { & $backend.buildFunction $root $output $backend $true $false }
# Root-relative source paths, collapsed to complete directories by
# Get-C3InputArguments, keep the runtime compile below the Windows command-line
# limit as files are added; the compile runs from the input root.
$sources=@(if ($waveState) { Get-VerificationSources $root $waveState 'runtime' $Target -Relative } else { Get-ProjectSources $root $config $backend | ForEach-Object { Get-VerificationRelativePath $root $_ } })
$tests=@()
if ($waveState) { $tests=@(Get-VerificationSources $root $waveState 'runtime-tests' $Target -Relative) }
else {
    foreach ($directory in @($config.testDirectories)+@($backend.testDirectories)) {
        $tests+=Get-ChildItem "$root/$directory" -Filter *.c3 -Recurse | Sort-Object FullName | ForEach-Object { Get-VerificationRelativePath $root $_.FullName }
    }
}
$safety=if ($Unchecked) { '--safe=no' } else { '--safe=yes' }
# BEGIN SCOPED VERIFICATION COMPILE
$compileLocationPushed=$false
try {
    if ($waveState) { Push-Location -LiteralPath $waveState.InputRoot; $compileLocationPushed=$true }
    else { Push-Location -LiteralPath $root; $compileLocationPushed=$true }
    & (Join-Path $root $backend.compiler) compile @(Get-C3InputArguments (@($sources)+@($tests))) $(if ($waveState) { Resolve-VerificationInput $root $waveState $config.testEntry -Relative } else { $config.testEntry }) -O1 $safety @($native.CompilerOptions) -o "$output/ptah-checks" @($native.Link) @($native.Verification)
} finally { if ($compileLocationPushed) { Pop-Location } }
# END SCOPED VERIFICATION COMPILE
if ($LASTEXITCODE) { throw 'Headless runtime compilation failed.' }
foreach ($file in $native.RuntimeFiles) { Copy-Item -LiteralPath $file -Destination $output }
& "$output/ptah-checks.exe"
if ($LASTEXITCODE) { throw 'Headless runtime checks failed.' }
Write-Host "Complete $mode runtime entry passed; tooling, compile-fail, native window and GPU smoke are separate."
