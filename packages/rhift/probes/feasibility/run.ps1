# M0 step 0.1 feasibility runner: builds + runs probes (a) C ABI link, (b) D3D12 WARP, (c) Vulkan 1.3.
# Prints PASS/FAIL per probe; exits nonzero if any fails. Output goes to build/feasibility (gitignored).
$ErrorActionPreference = 'Stop'
$root = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$probe = $PSScriptRoot
$out = "$root/build/feasibility"
$c3c = "$root/tools/c3c.ps1"
. "$root/tools/lib/msvc.ps1"
$msvc = Get-Msvc
$vulkanSdk = if ($env:VULKAN_SDK) { $env:VULKAN_SDK } else { 'C:/VulkanSDK/1.4.341.1' }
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
    $text = ((Get-Content -LiteralPath $log -Raw) + (Get-Content -LiteralPath $err -Raw)).Trim()
    if ($p.ExitCode) { throw "$(Split-Path $exe -Leaf) exit $($p.ExitCode):`n$text" }
    Write-Host "    $($text -replace "`n", "`n    ")"
}
function Get-Dependents([string]$image) {
    $lines = & $msvc.Dumpbin /nologo /dependents $image
    $deps = @(); $delay = @(); $section = $null
    foreach ($line in $lines) {
        if ($line -match 'Image has the following dependencies') { $section = 'deps'; continue }
        if ($line -match 'Image has the following delay load dependencies') { $section = 'delay'; continue }
        if ($line -match 'Summary') { break }
        if ($line -match '^\s+(\S+\.dll)\s*$') { if ($section -eq 'delay') { $delay += $Matches[1] } else { $deps += $Matches[1] } }
    }
    [pscustomobject]@{ Load = $deps; Delay = $delay }
}
function Assert-Dependents([string]$image, [string[]]$allowed) {
    $d = Get-Dependents $image
    $bad = @($d.Load | Where-Object { $allowed -notcontains $_.ToLowerInvariant() })
    Write-Host "    $(Split-Path $image -Leaf) load: $($d.Load -join ', ')$(if ($d.Delay) { "; delay: $($d.Delay -join ', ')" })"
    if ($bad) { throw "$(Split-Path $image -Leaf) depends on non-allowlisted DLL(s): $($bad -join ', ')" }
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
    Invoke-Checked 'd3d12.py --check' { & $python -I "$root/tools/bindings/d3d12.py" --check }
    Invoke-Checked 'vulkan.py --check' { & $python -I "$root/tools/bindings/vulkan.py" --check }
    Write-Host '    d3d12 + vulkan generated files byte-identical to committed'
}

Probe 'a-abi-link' {
    $lib = "$out/a/rhift_probe"; New-Item -ItemType Directory -Force -Path "$out/a" | Out-Null
    # c3c 0.8.5 quirk: library builds with an absolute -o fail creating headers/<abs path> even with --no-headers,
    # so build from inside the output dir with a relative name.
    Push-Location "$out/a"
    try { Invoke-Checked 'c3c static-lib' { & $c3c static-lib "$probe/export_lib.c3" -o rhift_probe --wincrt=static --no-headers } }
    finally { Pop-Location }
    $src = @("$probe/abi_link_test.c")
    # Static CRT (/MT): only system DLLs allowed. dbghelp comes from the C3 stdlib backtrace/panic path.
    $exe = Build-Cl 'abi_link_mt' $src @('/MT') @("$lib.lib", 'dbghelp.lib')
    Invoke-Bounded $exe; Assert-Dependents $exe @('kernel32.dll', 'dbghelp.dll')
    # Same, dbghelp delay-loaded: load-time imports drop to kernel32 only (dbghelp loads only on panic).
    $exe = Build-Cl 'abi_link_mt_delay' $src @('/MT') @("$lib.lib", 'dbghelp.lib', 'delayimp.lib', '/DELAYLOAD:dbghelp.dll')
    Invoke-Bounded $exe; Assert-Dependents $exe @('kernel32.dll')
    # Host-shared CRT (/MD): the C3 lib carries no /DEFAULTLIB, so it takes the host's CRT; VC redist DLLs appear.
    $exe = Build-Cl 'abi_link_md' $src @('/MD') @("$lib.lib", 'dbghelp.lib')
    Invoke-Bounded $exe
    $md = Get-Dependents $exe; Write-Host "    abi_link_md load (info, host CRT): $($md.Load -join ', ')"
}

Probe 'a-abi-link-dll' {
    $dir = "$out/abi_link_dll"; New-Item -ItemType Directory -Force -Path $dir | Out-Null
    Push-Location $dir  # see static-lib quirk above
    try { Invoke-Checked 'c3c dynamic-lib' { & $c3c dynamic-lib "$probe/export_lib.c3" -o rhift_probe --wincrt=static --no-headers } }
    finally { Pop-Location }
    $exports = (& $msvc.Dumpbin /nologo /exports "$dir/rhift_probe.dll") -match '^\s+\d+\s+[0-9A-F]+\s+[0-9A-F]{8}\s+(\S+)'
    $names = @($exports | ForEach-Object { ($_ -split '\s+')[4] })
    Write-Host "    rhift_probe.dll exports: $($names -join ', ')"
    if (($names -join ',') -ne 'rhift_get_api') { throw "unexpected DLL exports: $($names -join ', ')" }
    Assert-Dependents "$dir/rhift_probe.dll" @('kernel32.dll', 'dbghelp.dll')
    $exe = Build-Cl 'abi_link_dll' @("$probe/abi_link_test.c") @('/MT', '/DRHIFT_PROBE_DLL') @("$dir/rhift_probe.lib")
    Invoke-Bounded $exe
}

Probe 'b-d3d12-warp' {
    $exe = Build-Cl 'd3d12_check' @("$probe/generated/d3d12_check.c") @('/MT') @('dxguid.lib')
    Invoke-Bounded $exe
    $dir = "$out/d3d12_warp"; New-Item -ItemType Directory -Force -Path $dir | Out-Null
    Invoke-Checked 'c3c compile d3d12_warp' { & $c3c compile "$probe/d3d12_warp.c3" "$probe/generated/d3d12.c3" -o "$dir/d3d12_warp" --wincrt=static --no-headers -l d3d12 -l dxgi }
    Invoke-Bounded "$dir/d3d12_warp.exe"
}

Probe 'c-vulkan-1.3' {
    $exe = Build-Cl 'vulkan_check' @("$probe/generated/vulkan_check.c") @('/MT', "/I$vulkanSdk/Include") @()
    Invoke-Bounded $exe
    $dir = "$out/vulkan_min"; New-Item -ItemType Directory -Force -Path $dir | Out-Null
    Invoke-Checked 'c3c compile vulkan_min' { & $c3c compile "$probe/vulkan_min.c3" "$probe/generated/vulkan.c3" -o "$dir/vulkan_min" --wincrt=static --no-headers -L "$vulkanSdk/Lib" -l vulkan-1 }
    Invoke-Bounded "$dir/vulkan_min.exe"
}

Write-Host ''
$failed = 0
foreach ($k in $results.Keys) { Write-Host ("{0,-5} {1}" -f $results[$k], $k); if ($results[$k] -ne 'PASS') { $failed++ } }
exit [int]($failed -ne 0)
