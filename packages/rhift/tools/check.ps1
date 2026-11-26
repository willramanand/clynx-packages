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
