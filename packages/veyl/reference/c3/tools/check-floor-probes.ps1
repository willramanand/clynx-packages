# SB4 floor probes (docs/architecture/engine-startup-idle-budgets.md M11): builds the raw D3D12
# (P-dx) and minimal wgpu (P-wg) probes, runs each hidden (first present, then idle), validates
# stage order / presents / idle wakes via tools/floor_probe_log.py. Test-only; no visible UI or input.
param([ValidateRange(1,16)][int]$Windows=1,[ValidateScript({if($_ -notmatch '^(\d{1,4})x(\d{1,4})$'){throw 'Size must be WxH.'};foreach($n in @([int]$Matches[1],[int]$Matches[2])){if($n -lt 1 -or $n -gt 8192){throw 'Size extents must be 1..8192.'}};$true})][string]$Size='960x640',[ValidateRange(0,120)][int]$IdleSeconds=5)
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot -Parent
. "$PSScriptRoot/lib/python.ps1"
$output="$root/build/floor-probes"
New-Item -ItemType Directory -Force -Path $output|Out-Null
$cl=Get-ChildItem 'C:/Program Files/Microsoft Visual Studio' -Filter cl.exe -Recurse|Where-Object{$_.FullName -match '\\bin\\Hostx64\\x64\\cl.exe$'}|Sort-Object FullName -Descending|Select-Object -First 1
if(!$cl){throw 'Visual Studio x64 C tools are required.'}
$msvc=Split-Path (Split-Path (Split-Path (Split-Path $cl.FullName -Parent) -Parent) -Parent) -Parent
$sdk='C:/Program Files (x86)/Windows Kits/10';$version='10.0.26100.0'
$fxc="$sdk/bin/$version/x64/fxc.exe"
if(!(Test-Path -LiteralPath $fxc)){throw 'Pinned SDK fxc.exe is required.'}
$env:INCLUDE="$msvc/include;$sdk/Include/$version/ucrt;$sdk/Include/$version/shared;$sdk/Include/$version/um"
$libs=@("/LIBPATH:$msvc/lib/x64","/LIBPATH:$sdk/Lib/$version/um/x64","/LIBPATH:$sdk/Lib/$version/ucrt/x64")
$probeDir="$root/tests/platform/windows"
$hlsl="$probeDir/floor_quad.hlsl"
foreach($stage in @(@{profile='vs_5_0';entry='vs_main';name='floor_quad_vs'},@{profile='ps_5_0';entry='ps_main';name='floor_quad_ps'})) {
    & $fxc /nologo /T $stage.profile /E $stage.entry /O3 /WX /Vn $stage.name "/Fh$output/$($stage.name).h" $hlsl|Out-Null
    if($LASTEXITCODE){throw "fxc failed for $($stage.entry)."}
}
$common=@('/nologo','/std:c11','/W4','/WX','/O2','/MD',"/I$output")
& $cl.FullName @common "/Fo$output/d3d12-floor-probe.obj" "/Fe$output/d3d12-floor-probe.exe" "$probeDir/d3d12_floor_probe.c" /link @libs d3d12.lib dxgi.lib dxguid.lib user32.lib|Out-Null
if($LASTEXITCODE){throw 'D3D12 floor probe compilation failed.'}
& $cl.FullName @common "/Fo$output/wgpu-floor-probe.obj" "/Fe$output/wgpu-floor-probe.exe" "$probeDir/wgpu_floor_probe.c" /link @libs "$root/.local/wgpu/lib/wgpu_native.dll.lib" dxgi.lib dxguid.lib user32.lib|Out-Null
if($LASTEXITCODE){throw 'wgpu floor probe compilation failed.'}
Copy-Item -LiteralPath "$root/.local/wgpu/lib/wgpu_native.dll" -Destination $output -Force
$python=Get-ProjectPython
$modes=@(@{tag='first';args=@('--exit-after-first-present');idle=$false})
if($IdleSeconds){$modes+=@{tag='idle';args=@('--idle-seconds',"$IdleSeconds");idle=$true}}
$report=[ordered]@{scope='Test-only floor probes, hidden windows, one machine, N=1 per mode; no visible/cold/iGPU qualification';windows=$Windows;size=$Size;idle_seconds=$IdleSeconds;runs=@()}
foreach($probe in @('dx12','wgpu')) {
    $exe=if($probe -eq 'dx12'){'d3d12-floor-probe.exe'}else{'wgpu-floor-probe.exe'}
    foreach($mode in $modes) {
        $stdout="$output/$probe-$($mode.tag).log";$stderr="$output/$probe-$($mode.tag)-errors.log"
        $arguments=@('--windows',"$Windows",'--size',$Size)+$mode.args
        $child=Start-Process -FilePath "$output/$exe" -ArgumentList $arguments -WorkingDirectory $output -WindowStyle Hidden -PassThru -RedirectStandardOutput $stdout -RedirectStandardError $stderr
        if(!$child.WaitForExit(1000*($IdleSeconds+60))){$child.Kill();throw "$probe $($mode.tag) exceeded bounded duration."}
        if($child.ExitCode){throw "$probe $($mode.tag) failed: $($child.ExitCode). See $stderr"}
        $validate=@('--probe',$probe,'--windows',"$Windows")+$(if($mode.idle){@('--idle')}else{@()})
        $lines=@(& $python -I "$root/tools/floor_probe_log.py" @validate $stdout)
        if($LASTEXITCODE){throw "$probe $($mode.tag) log validation failed (see stderr above)."}
        $summary=([regex]::Match(($lines -join "`n"),'(?m)^FLOOR_SUMMARY (.+)$')).Groups[1].Value|ConvertFrom-Json
        $report.runs+=[ordered]@{probe=$probe;mode=$mode.tag;binary_sha256=(Get-FileHash "$output/$exe" -Algorithm SHA256).Hash.ToLowerInvariant();summary=$summary}
        $occluded=@($summary.presents|Where-Object{$_.occluded}).Count
        $idleText=if($summary.idle){" idle_wakes=$($summary.idle.wakes)"}else{''}
        $gpu=$summary.gpu_local_bytes
        "FLOOR $probe $($mode.tag): first_present_ms=$($summary.first_present_ms) pre_main_ms=$($summary.pre_main_ms) occluded=$occluded/$Windows$idleText gpu_local_first_present=$($gpu.first_presented) gpu_local_released=$($gpu.renderer_released) adapter=$($summary.adapter.vendor_id):$($summary.adapter.device_id)"
        "  stage_delta_ms: "+(($summary.stage_delta_ms.PSObject.Properties|ForEach-Object{"$($_.Name)=$($_.Value)"}) -join ' ')
    }
}
# Floors are comparable only on the same GPU: P-dx mirrors wgpu's adapter order; prove it per run.
$identities=@($report.runs|ForEach-Object{"$($_.summary.adapter.vendor_id):$($_.summary.adapter.device_id)"}|Sort-Object -Unique)
if($identities.Count -ne 1){throw "Probes selected different adapters (vendor:device): $($identities -join ', ')"}
[IO.File]::WriteAllText("$output/floor-report.json",($report|ConvertTo-Json -Depth 8))
"Floor probes passed; report $output/floor-report.json"
