$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
& "$PSScriptRoot/build.ps1"
& "$root/build/gpui-c3.exe" --check
if ($LASTEXITCODE) { throw 'Ownership/scene check failed.' }
$compileOutput = & "$root/.local/toolchain/c3/c3c.exe" compile-only "$root/src/ownership.c3" "$root/tests/resource-copy-invalid.c3" --obj-out "$root/build" 2>&1
if (!$LASTEXITCODE -or ($compileOutput -join "`n") -notmatch 'Owned resources require their typed resource API') {
    throw 'Disposable payload copy was not rejected by the intended constraint.'
}
Write-Host 'Disposable resource copy rejected at compile time.'
& "$root/build/gpui-c3.exe" --smoke
if ($LASTEXITCODE) { throw 'Native smoke failed.' }
# Ownership validity must not depend on compiler-inserted assertions/contracts.
& "$PSScriptRoot/build.ps1" -Unchecked
& "$root/build/gpui-c3.exe" --check
if ($LASTEXITCODE) { throw 'Unchecked-build ownership check failed.' }
& "$PSScriptRoot/build.ps1"
