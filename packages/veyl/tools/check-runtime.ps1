# Complete manifest test-entry runtime only; no project window or GPU smoke.
# Tooling and intentional compiler-rejection checks remain in check.ps1.
param([switch]$Unchecked, [string]$Target='windows-x64')
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot -Parent
$config=Get-Content "$root/config/targets.json" -Raw | ConvertFrom-Json
$property=$config.targets.PSObject.Properties[$Target]
if (!$property) { throw "Unknown target '$Target'. See config/targets.json." }
$backend=$property.Value
if (!$backend.implemented) { throw "Target '$Target' is not implemented: $($backend.reason)" }
. "$PSScriptRoot/lib/project.ps1"
. (Join-Path $root $backend.builder)
$mode=if ($Unchecked) { 'unchecked' } else { 'checked' }
$output=Join-Path $root "build/runtime-$Target-$mode"
New-Item -ItemType Directory -Path $output -Force | Out-Null
$native=& $backend.buildFunction $root $output $backend $true $false
$sources=@(Get-ProjectSources $root $config $backend)
$tests=@()
foreach ($directory in @($config.testDirectories)+@($backend.testDirectories)) {
    $tests+=Get-ChildItem "$root/$directory" -Filter *.c3 -Recurse | Sort-Object FullName | ForEach-Object FullName
}
$safety=if ($Unchecked) { '--safe=no' } else { '--safe=yes' }
& (Join-Path $root $backend.compiler) compile @sources @tests (Join-Path $root $config.testEntry) -O1 $safety @($native.CompilerOptions) -o "$output/gpui-c3-checks" @($native.Link) @($native.Verification)
if ($LASTEXITCODE) { throw 'Headless runtime compilation failed.' }
foreach ($file in $native.RuntimeFiles) { Copy-Item -LiteralPath $file -Destination $output }
& "$output/gpui-c3-checks.exe"
if ($LASTEXITCODE) { throw 'Headless runtime checks failed.' }
Write-Host "Complete $mode runtime entry passed; tooling, compile-fail, native window and GPU smoke are separate."
