# M0 step 0.1 feasibility runner (rebuilt no-stdlib on the PAL in 0.2b): builds + runs probes (a) C ABI link, (b) D3D12 WARP, (c) Vulkan 1.3.
# Prints PASS/FAIL per probe; exits nonzero if any fails. Output goes to build/feasibility (gitignored).
$ErrorActionPreference = 'Stop'
$root = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$probe = $PSScriptRoot
$out = "$root/build/feasibility"
$c3c = "$root/tools/c3c.ps1"
. "$root/tools/lib/msvc.ps1"
. "$root/tools/lib/dumpbin.ps1"
$msvc = Get-Msvc
$vulkanSdk = if ($env:VULKAN_SDK) { $env:VULKAN_SDK } else {
    (Get-Content -LiteralPath "$root/dependencies.json" -Raw | ConvertFrom-Json).vulkan_sdk.root
}
. "$root/tools/lib/python.ps1"
$python = Get-Python
New-Item -ItemType Directory -Force -Path $out | Out-Null

function Invoke-Checked([string]$what, [scriptblock]$command) {
    $text = & $command 2>&1 | Out-String
    if ($LASTEXITCODE) { throw "$what failed (exit $LASTEXITCODE):`n$($text.Trim())" }
}
function Invoke-Bounded([string]$exe, [int]$seconds = 30) {
    $log = "$exe.log"; $err = "$exe.err.log"
    $p = Start-Process -FilePath $exe -WorkingDirectory (Split-Path $exe) -NoNewWindow -PassThru `
        -RedirectStandardOutput $log -RedirectStandardError $err
    if (!$p.WaitForExit($seconds * 1000)) { $p.Kill(); throw "$(Split-Path $exe -Leaf) exceeded ${seconds}s" }
    $text = "$(Get-Content -LiteralPath $log -Raw)$(Get-Content -LiteralPath $err -Raw)".Trim()
    if ($p.ExitCode) { throw "$(Split-Path $exe -Leaf) exit $($p.ExitCode):`n$text" }
    Write-Host "    $($text -replace "`n", "`n    ")"
}
function Build-Cl([string]$name, [string[]]$sources, [string[]]$clArgs, [string[]]$linkArgs) {
    $dir = "$out/$name"; New-Item -ItemType Directory -Force -Path $dir | Out-Null
    Invoke-Checked "cl $name" { & $msvc.Cl /nologo /std:c11 /W4 /WX @clArgs "/Fo$dir/" "/Fe$dir/$name.exe" @sources /link @($msvc.LibPaths) @linkArgs }
    "$dir/$name.exe"
}

$results = [ordered]@{}
function Probe([string]$name, [scriptblock]$body) {
    Write-Host "[$name]"
    try { & $body; $results[$name] = 'PASS' }
    catch { Write-Host "    $($_.Exception.Message -replace "`n", "`n    ")"; $results[$name] = 'FAIL' }
}

Probe 'generators' {
    Invoke-Checked 'vulkan.py --check' { & $python -I "$root/tools/bindings/vulkan.py" --check }
    Write-Host '    vulkan generated files byte-identical to committed'
}

# 0.2b: every C3 probe builds with --use-stdlib=no (as src/** does). (a) needs no PAL; (b)/(c) link the PAL sources
# and load their system DLLs at runtime through it (no import libs).
$nostd = @('--wincrt=static', '--no-headers', '--use-stdlib=no')
# Whole PAL + core (as rhift.lib builds them; @feat picks the OS module), so a new PAL file needs no edit here.
$pal = @(Get-ChildItem -LiteralPath "$root/src/pal", "$root/src/core" -Recurse -File -Filter '*.c3' |
    ForEach-Object { $_.FullName })
if ($pal.Count -lt 5) { throw "PAL glob found $($pal.Count) .c3 files under src/pal + src/core" }
$palExe = @('--no-entry', '--panicfn', 'rhift::pal::panic::panic_fn')

Probe 'a-abi-link' {
    $lib = "$out/a/rhift_probe"; New-Item -ItemType Directory -Force -Path "$out/a" | Out-Null
    # c3c 0.8.5 quirk: library builds with an absolute -o fail creating headers/<abs path> even with --no-headers,
    # so build from inside the output dir with a relative name.
    Push-Location "$out/a"
    try { Invoke-Checked 'c3c static-lib' { & $c3c static-lib "$probe/export_lib.c3" -o rhift_probe @nostd } }
    finally { Pop-Location }
    $src = @("$probe/abi_link_test.c")
    # Static CRT (/MT), no extra libs: no-stdlib C3 has no dbghelp (0.1 needed dbghelp / delayimp for the stdlib).
    $exe = Build-Cl 'abi_link_mt' $src @('/MT') @("$lib.lib")
    Invoke-Bounded $exe; Assert-Dependents $msvc $exe @('kernel32.dll')
    # Host-shared CRT (/MD): the C3 lib carries no /DEFAULTLIB, so it takes the host's CRT; VC redist DLLs appear.
    $exe = Build-Cl 'abi_link_md' $src @('/MD') @("$lib.lib")
    Invoke-Bounded $exe
    $md = Get-Dependents $msvc $exe; Write-Host "    abi_link_md load (info, host CRT): $($md.Load -join ', ')"
}

Probe 'a-abi-link-dll' {
    $dir = "$out/abi_link_dll"; New-Item -ItemType Directory -Force -Path $dir | Out-Null
    Push-Location $dir  # see static-lib quirk above
    try { Invoke-Checked 'c3c dynamic-lib' { & $c3c dynamic-lib "$probe/export_lib.c3" -o rhift_probe @nostd } }
    finally { Pop-Location }
    $exports = (& $msvc.Dumpbin /nologo /exports "$dir/rhift_probe.dll") -match '^\s+\d+\s+[0-9A-F]+\s+[0-9A-F]{8}\s+(\S+)'
    $names = @($exports | ForEach-Object { ($_ -split '\s+')[4] })
    Write-Host "    rhift_probe.dll exports: $($names -join ', ')"
    if (($names -join ',') -ne 'rhift_get_api') { throw "unexpected DLL exports: $($names -join ', ')" }
    Assert-Dependents $msvc "$dir/rhift_probe.dll" @('kernel32.dll')
    $exe = Build-Cl 'abi_link_dll' @("$probe/abi_link_test.c") @('/MT', '/DRHIFT_PROBE_DLL') @("$dir/rhift_probe.lib")
    Invoke-Bounded $exe
}

Probe 'b-d3d12-warp' {
    # Production bindings (src/backend/d3d12/gen; cl-checked by the gate's layout step).
    $gen = @(Get-ChildItem -LiteralPath "$root/src/backend/d3d12/gen" -File -Filter '*.c3' | ForEach-Object { $_.FullName })
    if ($gen.Count -ne 3) { throw "expected 3 generated d3d12 binding files, found $($gen.Count)" }
    $dir = "$out/d3d12_warp"; New-Item -ItemType Directory -Force -Path $dir | Out-Null
    Invoke-Checked 'c3c compile d3d12_warp' { & $c3c compile "$probe/d3d12_warp.c3" @gen @pal -o "$dir/d3d12_warp" @nostd @palExe }
    Invoke-Bounded "$dir/d3d12_warp.exe"
    Assert-Dependents $msvc "$dir/d3d12_warp.exe" @('kernel32.dll')  # d3d12 / dxgi via pal::lib_open only
}

Probe 'c-vulkan-1.3' {
    $exe = Build-Cl 'vulkan_check' @("$probe/generated/vulkan_check.c") @('/MT', "/I$vulkanSdk/Include") @()
    Invoke-Bounded $exe
    $dir = "$out/vulkan_min"; New-Item -ItemType Directory -Force -Path $dir | Out-Null
    Invoke-Checked 'c3c compile vulkan_min' { & $c3c compile "$probe/vulkan_min.c3" "$probe/generated/vulkan.c3" @pal -o "$dir/vulkan_min" @nostd @palExe }
    Invoke-Bounded "$dir/vulkan_min.exe"
    Assert-Dependents $msvc "$dir/vulkan_min.exe" @('kernel32.dll')  # vulkan-1 via pal::lib_open only
}

Write-Host ''
$failed = 0
foreach ($k in $results.Keys) { Write-Host ("{0,-5} {1}" -f $results[$k], $k); if ($results[$k] -ne 'PASS') { $failed++ } }
exit [int]($failed -ne 0)
