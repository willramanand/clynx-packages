# RQ-13 shader tool gate (rq13-shader-tool.md §Verification); tools/check.ps1 runs it as a step (H.1 D1). Nonzero
# exit on any failure.
# 1. python unit tests (tests/shaders; no network). Summary parsed (H.1 D2): >= tools/floors.json shader_tests_run
#    tests ran, OK, at most shader_tests_skipped_max skipped (the opt-in RHIFT_SHADERS_NET real-fetch test).
# 2. verify-tools: all three pinned tools (fetched by: python -I tools/shaders/rhift-shaders.py fetch) must verify.
#    Unfetched tools are red (H.1 D2): the real-tool tests would skip and the --check below could not run.
#    -AllowUnfetched (a box without the tools, never the gate) = loud SKIP of 2 + 3, no skip ceiling, run floor
#    shader_tests_run_unfetched (real-tool test classes skip whole).
# 3. Committed GPU test shaders (M1-OC9): outputs + lock beside the manifest must equal a fresh build.
param([switch]$AllowUnfetched)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
. "$root/tools/lib/python.ps1"
$python = Get-Python

# Same rule as tools/check.ps1 Floor (H.1 D5): a missing key or non-positive value is red, never a disabled floor.
$floors = Get-Content -LiteralPath "$root/tools/floors.json" -Raw | ConvertFrom-Json -AsHashtable
function Floor([string]$key) {
    $v = $floors[$key]
    if ($v -is [System.Collections.IDictionary]) { $v = $v['windows'] }
    if ($v -isnot [long] -and $v -isnot [int]) { throw "tools/floors.json: '$key' has no windows integer floor" }
    if ($v -le 0) { throw "tools/floors.json: '$key' floor $v not positive" }
    [int]$v
}

$deps = Get-Content -LiteralPath "$root/dependencies.json" -Raw | ConvertFrom-Json
$names = @('slang', 'dxc', 'spirv_tools')
$fetched = @(foreach ($name in $names) {
    $pin = $deps.$name
    if ($pin -and (Test-Path -LiteralPath "$root/.local/toolchain/$name-$($pin.version)")) { $name }
})

# unittest prints its summary on stderr; capture both streams, echo them, then parse.
$text = (& $python -I -m unittest discover -s "$root/tests/shaders" -t "$root/tests/shaders" 2>&1 | ForEach-Object { "$_" }) -join "`n"
$code = $LASTEXITCODE
Write-Host $text
$ran = if ($text -match '(?m)^Ran (\d+) tests? in ') { [int]$Matches[1] } else { -1 }
$ok = $text -match '(?m)^OK(?: \((?:skipped=(\d+))?\))?\s*$'
$skipped = if ($ok -and $Matches[1]) { [int]$Matches[1] } else { 0 }
$wantRun = if ($AllowUnfetched -and $fetched.Count -eq 0) { Floor 'shader_tests_run_unfetched' } else { Floor 'shader_tests_run' }
$maxSkip = Floor 'shader_tests_skipped_max'
if ($code -or !$ok -or $ran -lt $wantRun) {
    Write-Host "FAIL shader unit tests: exit $code, ran $ran (floor $wantRun), OK line $(if ($ok) { 'present' } else { 'missing' })"
    exit 1
}
if ($skipped -gt $maxSkip -and !($AllowUnfetched -and $fetched.Count -eq 0)) {
    Write-Host "FAIL shader unit tests: $skipped skipped, at most $maxSkip allowed (tools unfetched? real-tool tests skip)"
    exit 1
}
Write-Host "PASS shader unit tests ($ran ran, $skipped skipped)"

# 1b. H.2e: RQ-13 S1 mutation walk (tools/shaders/s1_mutations.py; temp copy, never the checkout, no tools needed):
#     every S1 mitigation's named test green unmutated + red mutated, >= floors.json s1_mutation_rows rows.
$text = (& $python -I "$root/tools/shaders/s1_mutations.py" 2>&1 | ForEach-Object { "$_" }) -join "`n"
$code = $LASTEXITCODE
$rows = if ($text -match '(?m)^PASS S1 walk: (\d+) rows, each test green unmutated and red mutated') { [int]$Matches[1] } else { -1 }
if ($code -or $rows -lt (Floor 's1_mutation_rows')) {
    Write-Host $text
    Write-Host "FAIL S1 mutation walk: exit $code, $rows rows (floor $(Floor 's1_mutation_rows'))"
    exit 1
}
Write-Host "PASS S1 mutation walk ($rows rows red under mutation)"

if ($fetched.Count -eq 0 -and $AllowUnfetched) {
    Write-Host '*** SKIP verify-tools + GPU test shaders --check: shader tools not fetched (-AllowUnfetched; NOT a gate pass) ***'
    exit 0
}
if ($fetched.Count -ne $names.Count) {
    Write-Host "FAIL shader tools fetched: [$($fetched -join ', ')] of [$($names -join ', ')] (python -I tools/shaders/rhift-shaders.py fetch)"
    exit 1
}
& $python -I "$root/tools/shaders/rhift-shaders.py" verify-tools
if ($LASTEXITCODE) { Write-Host 'FAIL verify-tools'; exit 1 }
Write-Host 'PASS verify-tools'
& $python -I "$root/tools/shaders/rhift-shaders.py" compile --check "$root/tests/gpu/shaders/shaders.json"
if ($LASTEXITCODE) { Write-Host 'FAIL GPU test shaders --check (tests/gpu/shaders)'; exit 1 }
Write-Host 'PASS GPU test shaders --check'
exit 0
