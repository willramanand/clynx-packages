# RQ-13 shader tool gate (standalone until lane S joins tools/check.ps1 after M0; rq13-shader-tool.md
# §Verification). Nonzero exit on any failure.
# 1. python unit tests (tests/shaders; no network; real-tool cases skip with reason when not fetched).
# 2. verify-tools when any pinned tool dir exists (fetched by: python -I tools/shaders/rhift-shaders.py fetch).
#    All or nothing: none fetched -> SKIP; any fetched -> all three must verify (a partial fetch is red).
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
. "$root/tools/lib/python.ps1"
$python = Get-Python

& $python -I -m unittest discover -s "$root/tests/shaders" -t "$root/tests/shaders"
if ($LASTEXITCODE) { Write-Host 'FAIL shader unit tests'; exit 1 }
Write-Host 'PASS shader unit tests'

$deps = Get-Content -LiteralPath "$root/dependencies.json" -Raw | ConvertFrom-Json
$fetched = @(foreach ($name in 'slang', 'dxc', 'spirv_tools') {
    $pin = $deps.$name
    if ($pin -and (Test-Path -LiteralPath "$root/.local/toolchain/$name-$($pin.version)")) { $name }
})
if ($fetched.Count -eq 0) {
    Write-Host 'SKIP verify-tools: shader tools not fetched'
    exit 0
}
& $python -I "$root/tools/shaders/rhift-shaders.py" verify-tools
if ($LASTEXITCODE) { Write-Host 'FAIL verify-tools'; exit 1 }
Write-Host 'PASS verify-tools'
# 3. Committed GPU test shaders (M1-OC9): outputs + lock beside the manifest must equal a fresh build.
& $python -I "$root/tools/shaders/rhift-shaders.py" compile --check "$root/tests/gpu/shaders/shaders.json"
if ($LASTEXITCODE) { Write-Host 'FAIL GPU test shaders --check (tests/gpu/shaders)'; exit 1 }
Write-Host 'PASS GPU test shaders --check'
exit 0
