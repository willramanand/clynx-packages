# Floating-point codegen guard. c3c -O4/-O5 silently switch to relaxed/fast
# maths, which lets LLVM fuse a*b+c into fmuladd and reassociate sums, so
# geometry and pixel results drift with the optimisation level and CPU target.
# Every compile line pins --fp-math=strict; this script proves (1) each c3c
# compile line in tools/ carries the pin and (2) probe IR built with the pin
# has no fast-math flags or fused multiply-adds, even at -O5.
# -Options compiles the probe with exactly those options and fails on any flag:
#   pwsh -Command "& tools/check-fp-math.ps1 -Options '-O2','--fp-math=relaxed','--x86cpu=native'"  # fails
[CmdletBinding()]
param([string[]]$Options)
. "$PSScriptRoot/lib/quiet-gate.ps1"
if (Invoke-QuietGate $PSCommandPath $MyInvocation.PSCommandPath $PSBoundParameters) { return }
$VerbosePreference = 'SilentlyContinue'  # here -Verbose only means "show the full output"
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$compiler = Join-Path $root '.local/toolchain/c3/c3c.exe'
$probe = Join-Path $root 'tests/tools/fp_probe.c3'
$output = Join-Path $root 'build/fp-math-probe'
# Instruction-level fast-math flags and fused intrinsics; metadata lines (!...)
# are skipped so paths in debug info cannot match.
$pattern = '\b(fmuladd|contract|reassoc|nnan|ninf|nsz|arcp|afn|fast)\b'

function Get-FpMathHits([string]$Name, [string[]]$Flags) {
    $directory = Join-Path $output $Name
    if (Test-Path -LiteralPath $directory) { Remove-Item -LiteralPath $directory -Recurse -Force }
    New-Item -ItemType Directory -Path $directory -Force | Out-Null
    $log = & $compiler compile-only $probe --no-obj --emit-llvm --llvm-out $directory --build-dir (Join-Path $directory 'build') @Flags 2>&1
    if ($LASTEXITCODE) { throw "fp probe compilation failed ($($Flags -join ' ')): $log" }
    $ir = @(Get-ChildItem -LiteralPath $directory -Filter 'fp_probe*.ll' -File -Recurse)
    if ($ir.Count -ne 1) { throw "fp probe emitted $($ir.Count) IR files for $($Flags -join ' ')" }
    $text = Get-Content -LiteralPath $ir[0].FullName
    if (!($text -match '@fp_probe_mul_add\(')) { throw 'fp probe IR is missing its exports' }
    return @($text | Where-Object { $_ -notmatch '^\s*!' -and $_ -match $pattern })
}

if ($Options) {
    $hits = @(Get-FpMathHits 'custom' $Options)
    if ($hits.Count) { $hits | Select-Object -First 5 | ForEach-Object { Write-Host "  $($_.Trim())" }; throw "fp-math guard: $($hits.Count) relaxed/fast IR lines with $($Options -join ' ')" }
    Write-Host "fp-math guard: probe IR strict with $($Options -join ' ')"
    return
}

# (1) Every c3c compile line in tools/ pins strict maths, directly or through
# the Windows builder's CompilerOptions.
$builder = Get-Content -LiteralPath (Join-Path $root 'tools/build/windows.ps1') -Raw
if ($builder -notmatch "CompilerOptions\s*=\s*@\([^)]*'--fp-math=strict'") { throw 'tools/build/windows.ps1 CompilerOptions must pin --fp-math=strict' }
$lines = 0
foreach ($script in Get-ChildItem -LiteralPath (Join-Path $root 'tools') -Filter *.ps1 -File -Recurse) {
    if ($script.FullName -eq $PSCommandPath) { continue } # probes relaxed maths on purpose
    $text = Get-Content -LiteralPath $script.FullName
    $optionsFromBuilder = [bool]($text -match '\$options\s*=\s*\$native\.CompilerOptions')
    for ($index = 0; $index -lt $text.Count; $index++) {
        $line = $text[$index]
        if ($line -notmatch '&\s.*\s(compile|compile-only|compile-run|compile-test|static-lib|dynamic-lib)\s') { continue }
        $lines++
        $pinned = $line.Contains('--fp-math=strict') -or $line.Contains('.CompilerOptions') -or ($optionsFromBuilder -and $line -match '@options\b')
        if (!$pinned) { throw "c3c compile line without --fp-math=strict: $($script.Name):$($index + 1)" }
    }
}
if ($lines -lt 25) { throw "fp-math guard found only $lines compile lines; scan pattern is stale" }

# (2) Probe IR under every project optimisation level stays strict; -O5 shows
# the pin overrides the level's implicit fast maths.
foreach ($configuration in @(@('-O0', '--safe=yes'), @('-O1', '--safe=yes'), @('-O1', '--safe=no'), @('-O5'))) {
    $flags = $configuration + @('--fp-math=strict')
    $hits = @(Get-FpMathHits ('strict' + ($configuration -join '') -replace '[^A-Za-z0-9]', '') $flags)
    if ($hits.Count) { $hits | Select-Object -First 5 | ForEach-Object { Write-Host "  $($_.Trim())" }; throw "fp-math guard: relaxed/fast IR with $($flags -join ' ')" }
}
# Negative control: the detector must see relaxed maths, or it proves nothing.
if (!@(Get-FpMathHits 'relaxed-control' @('-O2', '--fp-math=relaxed')).Count) { throw 'fp-math guard negative control found no relaxed IR; detector is stale' }
Write-Host "fp-math guard passed: $lines compile lines pinned; probe IR strict at -O0/-O1/-O5."
