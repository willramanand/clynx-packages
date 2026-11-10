$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
python "$PSScriptRoot/generate-wgpu.py" --check
if ($LASTEXITCODE) { throw 'Generated wgpu bindings drifted from pinned headers.' }
python "$PSScriptRoot/generate-dwrite.py" --check
if ($LASTEXITCODE) { throw 'DirectWrite declarations drifted from pinned SDK.' }
python -m unittest discover -s "$root/tests" -p test_generator.py
if ($LASTEXITCODE) { throw 'Backend capability regression failed.' }
& "$PSScriptRoot/build.ps1" -CheckWindow
& "$root/build/gpui-c3.exe" --check
if ($LASTEXITCODE) { throw 'Ownership/scene check failed.' }
$compileOutput = & "$root/.local/toolchain/c3/c3c.exe" compile-only "$root/src/ownership.c3" "$root/tests/resource-copy-invalid.c3" --obj-out "$root/build" 2>&1
if (!$LASTEXITCODE -or ($compileOutput -join "`n") -notmatch 'Owned resources require their typed resource API') {
    throw 'Disposable payload copy was not rejected by the intended constraint.'
}
Write-Host 'Disposable resource copy rejected at compile time.'
$entityOutput = & "$root/.local/toolchain/c3/c3c.exe" compile-only "$root/src/ownership.c3" "$root/src/input.c3" "$root/src/platform.c3" "$root/src/app.c3" "$root/src/entity.c3" "$root/tests/entity-resource-invalid.c3" --obj-out "$root/build" 2>&1
if (!$LASTEXITCODE -or ($entityOutput -join "`n") -notmatch 'Entity value state cannot own disposable resources yet') {
    throw 'Disposable entity state was not rejected by the intended constraint.'
}
Write-Host 'Disposable entity value state rejected at compile time.'
$handleOutput = & "$root/.local/toolchain/c3/c3c.exe" compile-only "$root/src/generated/wgpu_raw.c3" "$root/tests/raw-handle-invalid.c3" --obj-out "$root/build" 2>&1
if (!$LASTEXITCODE -or ($handleOutput -join "`n") -notmatch "Implicitly casting 'WGPUDevice' to 'WGPUBuffer'") {
    throw 'GPU resource families were not rejected by the intended type check.'
}
Write-Host 'Cross-family GPU handle misuse rejected at compile time.'
& "$root/build/gpui-c3.exe" --smoke
if ($LASTEXITCODE) { throw 'Native smoke failed.' }
# Ownership validity must not depend on compiler-inserted assertions/contracts.
& "$PSScriptRoot/build.ps1" -Unchecked
& "$root/build/gpui-c3.exe" --check
if ($LASTEXITCODE) { throw 'Unchecked-build ownership check failed.' }
& "$PSScriptRoot/build.ps1"
