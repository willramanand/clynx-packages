# E-RHI R1.1 shader toolchain gate (docs/architecture/gpu-rhi.md step R1.1). Needs the pinned tools
# (python -I tools/fetch-shader-tools.py), Visual Studio x64 C tools and a D3D12 + Vulkan adapter.
# 1. build-shaders --check on the fixture manifest (rebuild + byte compare + lock).
# 2. off-layout fixtures (global slot, entry-point uniform, array/MS resource shape) must fail the build.
# 3. wgpu-native (naga spv-in) must accept the committed SPIR-V on DX12 and Vulkan, and must reject the same
#    shaders built without the Index-0 patch (fix b) -> proves the patch stays load-bearing.
[CmdletBinding()]
param()
. "$PSScriptRoot/lib/quiet-gate.ps1"
if (Invoke-QuietGate $PSCommandPath $MyInvocation.PSCommandPath $PSBoundParameters) { return }
$VerbosePreference = 'SilentlyContinue'  # here -Verbose only means "show the full output"
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
. "$PSScriptRoot/lib/python.ps1"
$python = Get-ProjectPython
$fixtures = "$root/tests/tools/shaders"
$output = "$root/build/shader-check"
if (Test-Path -LiteralPath $output) { Remove-Item -LiteralPath $output -Recurse -Force }
New-Item -ItemType Directory -Force -Path $output | Out-Null

& $python -I "$root/tools/build-shaders.py" --manifest "$fixtures/shaders.json" --check
if ($LASTEXITCODE) { throw 'build-shaders --check failed on the fixture manifest.' }

$negatives = [ordered]@{
    'shaders' = 'off the shared layout'
    'entry_uniform' = 'off the shared layout'
    'resource_shape' = "resource type flags \['array'\] do not fit"
}
foreach ($negative in $negatives.Keys) {
    $offLog = & $python -I "$root/tools/build-shaders.py" --manifest "$fixtures/off_layout/$negative.json" --out "$output/off-$negative" 2>&1
    if (!$LASTEXITCODE -or ($offLog -join "`n") -notmatch $negatives[$negative]) {
        throw "Off-layout fixture $negative did not fail the build as expected: $offLog"
    }
    Write-Host "off-layout fixture $negative -> build red (expected)"
}

& $python -I "$root/tools/build-shaders.py" --manifest "$fixtures/shaders.json" --out "$output/unpatched" --no-index0-patch
if ($LASTEXITCODE) { throw 'Unpatched fixture build failed.' }

$cl = Get-ChildItem 'C:/Program Files/Microsoft Visual Studio/*/*/VC/Tools/MSVC/*/bin/Hostx64/x64/cl.exe' -File |
    Sort-Object FullName -Descending | Select-Object -First 1
if (!$cl) { throw 'Visual Studio x64 C tools are required.' }
$msvc = Split-Path (Split-Path (Split-Path (Split-Path $cl.FullName -Parent) -Parent) -Parent) -Parent
$sdk = 'C:/Program Files (x86)/Windows Kits/10'; $version = '10.0.26100.0'
$env:INCLUDE = "$msvc/include;$sdk/Include/$version/ucrt;$sdk/Include/$version/shared;$sdk/Include/$version/um;$root/.local/wgpu/include"
$libs = @("/LIBPATH:$msvc/lib/x64", "/LIBPATH:$sdk/Lib/$version/um/x64", "/LIBPATH:$sdk/Lib/$version/ucrt/x64")
& $cl.FullName /nologo /std:c11 /W4 /WX /O2 /MD "/Fo$output/wgpu-spv-check.obj" "/Fe$output/wgpu-spv-check.exe" "$fixtures/wgpu_spv_check.c" /link @libs "$root/.local/wgpu/lib/wgpu_native.dll.lib" | Out-Null
if ($LASTEXITCODE) { throw 'wgpu SPIR-V check compilation failed.' }
Copy-Item -LiteralPath "$root/.local/wgpu/lib/wgpu_native.dll" -Destination $output -Force

$layout = Get-Content -LiteralPath "$fixtures/generated/shader_layout.c3" -Raw
$count = [regex]::Match($layout, 'INSTANCE_ATTRIBUTE_COUNT = (\d+);').Groups[1].Value
$stride = [regex]::Match($layout, 'INSTANCE_STRIDE = (\d+);').Groups[1].Value
if (!$count -or !$stride) { throw 'Generated fixture layout lacks stride/count.' }
$pipelines = @('vs_main.spv:vs_main:ps_main.spv:ps_main:0', 'vs_main.spv:vs_main:dual_fs.spv:dual_fs:1')
foreach ($backend in @('dx12', 'vk')) {
    $patched = & "$output/wgpu-spv-check.exe" $backend "$fixtures/generated" $count $stride @pipelines
    $rc = $LASTEXITCODE
    Write-Host "patched $backend -> $($patched[-1])"
    if ($rc) { throw "wgpu rejected patched SPIR-V on ${backend}: $($patched -join "`n")" }
    $unpatched = & "$output/wgpu-spv-check.exe" $backend "$output/unpatched/generated" $count $stride @pipelines
    $rc = $LASTEXITCODE
    Write-Host "unpatched $backend -> $($unpatched[-1])"
    if ($rc -ne 1 -or ($unpatched -join "`n") -notmatch 'blend_src') {
        throw "Unpatched SPIR-V was not rejected on $backend (Index-0 patch no longer load-bearing?): $($unpatched -join "`n")"
    }
}
Write-Host 'Shader toolchain check passed.'
