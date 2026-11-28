param(
    [switch]$Release,
    [switch]$SkipLinux,
    [string]$CruxBin = ""
)
$ErrorActionPreference = 'Stop'

$repoRoot = Split-Path -Parent $PSScriptRoot
if (-not $CruxBin) {
    if ($env:CRUX_BIN) {
        $CruxBin = $env:CRUX_BIN
    } else {
        $CruxBin = 'C:/repos/cairn/.claude/worktrees/rhift-cc/build-release/crux.exe'
    }
}
if (-not (Test-Path -LiteralPath $CruxBin)) {
    throw "crux binary not found: $CruxBin (set CRUX_BIN or pass -CruxBin)"
}

$manifest = Join-Path $repoRoot 'crux.toml'
$extra = @()
if ($Release) { $extra += '--release' }

Write-Host "[check] crux version:" (& $CruxBin --version)

Write-Host "[check] test bindings generator trust boundaries"
& python -I (Join-Path $repoRoot 'tests\test_gen_bindings.py')
if ($LASTEXITCODE -ne 0) { throw "test_gen_bindings.py failed ($LASTEXITCODE)" }

Write-Host "[check] test shader compiler trust boundaries + lock + regen"
& python -I (Join-Path $repoRoot 'tests\test_compile_shaders.py')
if ($LASTEXITCODE -ne 0) { throw "test_compile_shaders.py failed ($LASTEXITCODE)" }
& python -I (Join-Path $repoRoot 'tools\compile-shaders.py') --check
if ($LASTEXITCODE -ne 0) { throw "compile-shaders.py --check failed ($LASTEXITCODE)" }

Write-Host "[check] verify bindings lock + clang layout parity + D-C363"
& python -I (Join-Path $repoRoot 'tools\gen-bindings.py') --verify-layout --crux $CruxBin --cruxc (Join-Path (Split-Path -Parent $CruxBin) 'cruxc.exe')
if ($LASTEXITCODE -ne 0) { throw "bindings layout verification failed ($LASTEXITCODE)" }

Write-Host "[check] crux check --offline --locked"
& $CruxBin check --offline --locked --manifest-path $manifest
if ($LASTEXITCODE -ne 0) { throw "crux check failed ($LASTEXITCODE)" }

Write-Host "[check] crux build --offline --locked $($extra -join ' ')"
& $CruxBin build --offline --locked --manifest-path $manifest @extra
if ($LASTEXITCODE -ne 0) { throw "crux build failed ($LASTEXITCODE)" }

Write-Host "[check] crux test --offline --locked $($extra -join ' ')"
& $CruxBin test --offline --locked --manifest-path $manifest @extra
if ($LASTEXITCODE -ne 0) { throw "crux test failed ($LASTEXITCODE)" }

Write-Host "[check] compile-fail reject fixtures (tests/reject/*.cx)"
& python -I (Join-Path $repoRoot 'tools\check-reject.py') --cruxc (Join-Path (Split-Path -Parent $CruxBin) 'cruxc.exe')
if ($LASTEXITCODE -ne 0) { throw "check-reject.py failed ($LASTEXITCODE)" }

$commonManifest = Join-Path $repoRoot 'samples\common\crux.toml'
Write-Host "[check] sample_common check + test $($extra -join ' ')"
& $CruxBin check --offline --locked --manifest-path $commonManifest
if ($LASTEXITCODE -ne 0) { throw "sample_common check failed ($LASTEXITCODE)" }
& $CruxBin test --offline --locked --manifest-path $commonManifest @extra
if ($LASTEXITCODE -ne 0) { throw "sample_common test failed ($LASTEXITCODE)" }

$shadersManifest = Join-Path $repoRoot 'shaders\crux.toml'
Write-Host "[check] rhift_shaders check + test $($extra -join ' ')"
& $CruxBin check --offline --locked --manifest-path $shadersManifest
if ($LASTEXITCODE -ne 0) { throw "rhift_shaders check failed ($LASTEXITCODE)" }
& $CruxBin test --offline --locked --manifest-path $shadersManifest @extra
if ($LASTEXITCODE -ne 0) { throw "rhift_shaders test failed ($LASTEXITCODE)" }

$triManifest = Join-Path $repoRoot 'samples\triangle\crux.toml'
Write-Host "[check] rhift_triangle build + test $($extra -join ' ')"
& $CruxBin build --offline --locked --manifest-path $triManifest @extra
if ($LASTEXITCODE -ne 0) { throw "rhift_triangle build failed ($LASTEXITCODE)" }
& $CruxBin test --offline --locked --manifest-path $triManifest @extra
if ($LASTEXITCODE -ne 0) { throw "rhift_triangle test failed ($LASTEXITCODE)" }

$vortexManifest = Join-Path $repoRoot 'samples\vortex_demo\crux.toml'
Write-Host "[check] vortex_demo build + test $($extra -join ' ')"
& $CruxBin build --offline --locked --manifest-path $vortexManifest @extra
if ($LASTEXITCODE -ne 0) { throw "vortex_demo build failed ($LASTEXITCODE)" }
& $CruxBin test --offline --locked --manifest-path $vortexManifest @extra
if ($LASTEXITCODE -ne 0) { throw "vortex_demo test failed ($LASTEXITCODE)" }

$profileDir = if ($Release) { 'release' } else { 'dev' }
$litShadowManifest = Join-Path $repoRoot 'samples\lit_shadow_3d\crux.toml'
Write-Host "[check] lit_shadow_3d build + test $($extra -join ' ')"
& $CruxBin build --offline --locked --manifest-path $litShadowManifest @extra
if ($LASTEXITCODE -ne 0) { throw "lit_shadow_3d build failed ($LASTEXITCODE)" }
& $CruxBin test --offline --locked --manifest-path $litShadowManifest @extra
if ($LASTEXITCODE -ne 0) { throw "lit_shadow_3d test failed ($LASTEXITCODE)" }
& (Join-Path $repoRoot "samples\lit_shadow_3d\.crux\build\$profileDir\lit_shadow_3d.exe") --offscreen --frames 2
if ($LASTEXITCODE -ne 0) { throw "lit_shadow_3d offscreen run failed ($LASTEXITCODE)" }
$consumerManifest = Join-Path $repoRoot 'samples\consumer_smoke\crux.toml'
Write-Host "[check] consumer_smoke build + run $($extra -join ' ')"
& $CruxBin build --offline --locked --manifest-path $consumerManifest @extra
if ($LASTEXITCODE -ne 0) { throw "consumer_smoke build failed ($LASTEXITCODE)" }
& (Join-Path $repoRoot "samples\consumer_smoke\.crux\build\$profileDir\consumer_smoke.exe")
if ($LASTEXITCODE -ne 0) { throw "consumer_smoke run failed ($LASTEXITCODE)" }

$tutorialsManifest = Join-Path $repoRoot 'samples\tutorials\crux.toml'
Write-Host "[check] rhift_tutorials build + run + test $($extra -join ' ')"
& $CruxBin build --offline --locked --manifest-path $tutorialsManifest @extra
if ($LASTEXITCODE -ne 0) { throw "rhift_tutorials build failed ($LASTEXITCODE)" }
& (Join-Path $repoRoot "samples\tutorials\.crux\build\$profileDir\rhift_tutorials.exe")
if ($LASTEXITCODE -ne 0) { throw "rhift_tutorials run failed ($LASTEXITCODE)" }
& $CruxBin test --offline --locked --manifest-path $tutorialsManifest @extra
if ($LASTEXITCODE -ne 0) { throw "rhift_tutorials test failed ($LASTEXITCODE)" }

$capiManifest = Join-Path $repoRoot 'capi\crux.toml'
Write-Host "[check] rhift_capi build (rhift.dll + rhift.h) $($extra -join ' ')"
& $CruxBin build --offline --locked --manifest-path $capiManifest @extra
if ($LASTEXITCODE -ne 0) { throw "rhift_capi build failed ($LASTEXITCODE)" }
$rhiftH = Join-Path $repoRoot 'capi\include\rhift.h'
if (-not (Test-Path -LiteralPath $rhiftH)) { throw "rhift.h was not generated" }
if ((Select-String -Path $rhiftH -Pattern 'Vk[A-Z]|PFN_vk|ID3D12|DXGI_').Count -ne 0) {
    throw "internal Vulkan/D3D12/DXGI types leaked into capi/include/rhift.h"
}
Write-Host "[check] rhift_capi --deny-panic-from reachability gate"
& python -I (Join-Path $repoRoot 'tools\check-capi-panic.py') --cruxc (Join-Path (Split-Path -Parent $CruxBin) 'cruxc.exe') --unsafe-checks-off
if ($LASTEXITCODE -ne 0) { throw "rhift_capi --deny-panic-from gate failed ($LASTEXITCODE)" }
$vswhere = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
$clangExe = 'C:\Program Files\LLVM\bin\clang.exe'
$clangppExe = 'C:\Program Files\LLVM\bin\clang++.exe'
if (-not (Test-Path -LiteralPath $clangExe)) {
    $c = Get-Command clang.exe -ErrorAction SilentlyContinue
    if ($c) { $clangExe = $c.Source }
}
if (-not (Test-Path -LiteralPath $clangppExe)) {
    $cpp = Get-Command clang++.exe -ErrorAction SilentlyContinue
    if ($cpp) { $clangppExe = $cpp.Source }
}
if ((Test-Path -LiteralPath $vswhere) -and (Test-Path -LiteralPath $clangExe) -and (Test-Path -LiteralPath $clangppExe)) {
    Write-Host "[check] rhift_capi C11 + C++20 + C++23 host tests + 1e6 C ABI fuzzer ($profileDir)"
    $vsPath = (& $vswhere -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath).Trim()
    $vcvars = Join-Path $vsPath 'VC\Auxiliary\Build\vcvars64.bat'
    $capiOut = Join-Path $repoRoot "capi\.crux\build\$profileDir"
    $capiInc = Join-Path $repoRoot 'capi\include'
    $c11Src = Join-Path $repoRoot 'capi\tests\test_c11.c'
    $cppSrc = Join-Path $repoRoot 'capi\tests\test_cpp.cpp'
    $fuzzSrc = Join-Path $repoRoot 'capi\tests\fuzz_capi.c'
    $buildHostCmd = "call `"$vcvars`" >nul && `"$clangExe`" -std=c11 -Wall -Wextra -Werror -pedantic -D_CRT_SECURE_NO_WARNINGS -I`"$capiInc`" `"$c11Src`" `"$capiOut\rhift.lib`" -o `"$capiOut\test_c11.exe`" && `"$clangExe`" -O2 -std=c11 -Wall -Wextra -Werror -pedantic -D_CRT_SECURE_NO_WARNINGS -I`"$capiInc`" `"$fuzzSrc`" `"$capiOut\rhift.lib`" -o `"$capiOut\fuzz_capi.exe`" && `"$clangppExe`" -std=c++20 -fno-exceptions -Wall -Wextra -Werror -D_CRT_SECURE_NO_WARNINGS -I`"$capiInc`" `"$cppSrc`" `"$capiOut\rhift.lib`" -o `"$capiOut\test_cpp20.exe`" && `"$clangppExe`" -std=c++23 -fno-exceptions -Wall -Wextra -Werror -D_CRT_SECURE_NO_WARNINGS -I`"$capiInc`" `"$cppSrc`" `"$capiOut\rhift.lib`" -o `"$capiOut\test_cpp23.exe`""
    & cmd.exe /c $buildHostCmd
    if ($LASTEXITCODE -ne 0) { throw "rhift_capi host test compile failed ($LASTEXITCODE)" }
    & (Join-Path $capiOut 'test_c11.exe') $repoRoot
    if ($LASTEXITCODE -ne 0) { throw "test_c11.exe failed ($LASTEXITCODE)" }
    & (Join-Path $capiOut 'fuzz_capi.exe')
    if ($LASTEXITCODE -ne 0) { throw "fuzz_capi.exe failed ($LASTEXITCODE)" }
    & (Join-Path $capiOut 'test_cpp20.exe') $repoRoot
    if ($LASTEXITCODE -ne 0) { throw "test_cpp20.exe failed ($LASTEXITCODE)" }
    & (Join-Path $capiOut 'test_cpp23.exe') $repoRoot
    if ($LASTEXITCODE -ne 0) { throw "test_cpp23.exe failed ($LASTEXITCODE)" }
} else {
    throw "clang/clang++/vswhere required for G4 C11/C++20/C++23 host tests"
}

if (-not $SkipLinux) {
    $wsl = Get-Command wsl.exe -ErrorAction SilentlyContinue
    if ($wsl) {
        $linuxRoot = (& wsl.exe -- wslpath -a ($repoRoot -replace '\\', '/')).Trim()
        if ($LASTEXITCODE -ne 0 -or -not $linuxRoot) {
            throw "wslpath failed for $repoRoot"
        }
        $linuxArgs = @()
        if ($Release) { $linuxArgs += '--release' }
        Write-Host "[check] WSL Linux gate: $linuxRoot/tools/check-linux.sh"
        & wsl.exe -- bash "$linuxRoot/tools/check-linux.sh" @linuxArgs
        if ($LASTEXITCODE -ne 0) { throw "Linux gate failed ($LASTEXITCODE)" }
    } else {
        Write-Host "[check] SKIP Linux gate (wsl.exe not found)"
    }
}

Write-Host "[check] ALL PASS"
