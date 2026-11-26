# Observe bounded hidden native idle behavior and explicit process memory counters.
param([switch]$Unchecked,[switch]$ReuseBuild,[switch]$IsolatedDevices,[string]$Wave,[ValidateSet('Auto','DX12','Vulkan','DX12Only','VulkanOnly','AllEmptyFlags','D3D12First','D3D12Fallback')][string]$BackendSelection='Auto')
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot -Parent
. "$root/tools/lib/project.ps1"
. "$root/tools/lib/python.ps1"
. "$root/tools/lib/verification-wave.ps1"
. "$root/tools/build/windows.ps1"
$waveState=Get-VerificationWave $root $Wave
$inputRoot=if($waveState){$waveState.InputRoot}else{$root}
$config=if($waveState){$waveState.Config}else{Get-Content "$root/config/targets.json" -Raw | ConvertFrom-Json}
$backend=$config.targets.'windows-x64'
$backend.nativeSources+=@('tests/platform/windows/process_memory.c')
$nativePaths=@($backend.nativeSources)
$backend=Get-VerificationBackend $root $waveState $backend
$mode=if($Unchecked){'unchecked'}else{'checked'}
$output=Get-VerificationOutput $root $waveState 'prototype-idle' $mode 'build/prototype-idle'
New-Item -ItemType Directory -Path $output -Force | Out-Null

$sources=if($waveState){@(Get-VerificationSources $root $waveState 'runtime' -Relative)}else{@(Get-ProjectSources $root $config $backend | ForEach-Object {[IO.Path]::GetRelativePath($root,$_).Replace('\','/')})}
$sources=@($sources | Where-Object {!$_.StartsWith('src/kit/')})
$examples=@('examples/windows-prototype/notes.c3','examples/windows-prototype/model.c3','examples/windows-prototype/motion.c3','examples/windows-prototype/native_modal.c3','examples/windows-prototype/screens.c3','examples/windows-prototype/app.c3','examples/windows-prototype/services.c3','tests/renderer/prototype_idle.c3')
$safety=if($Unchecked){'--safe=no'}else{'--safe=yes'}
$hashed=@($sources)+$examples+$nativePaths+@('config/targets.json','src/render/wgpu/shaders/quad.wgsl','examples/windows-prototype/assets/sample-pack.txt')
$hashed+=@('examples/windows-prototype/assets/preview.gif','native/image/Cargo.toml','native/image/Cargo.lock','native/image/pin.json')
$hashed+=@(Get-ChildItem "$inputRoot/native/image/src","$inputRoot/native/image/tests" -File -Recurse | ForEach-Object {[IO.Path]::GetRelativePath($inputRoot,$_.FullName).Replace('\','/')})
$hashed+=@(Get-ChildItem "$inputRoot/src/platform/windows/native" -Filter '*.h' -Recurse | ForEach-Object {[IO.Path]::GetRelativePath($inputRoot,$_.FullName).Replace('\','/')})
$hashed+=@('examples/windows-prototype/prototype.manifest','.local/wgpu/include/webgpu/wgpu.h','.local/wgpu/include/webgpu/webgpu.h')
if($waveState){$hashed+=@($waveState.Data.files.path)}
$records=@(foreach($path in $hashed | Sort-Object -Unique){@{path=$path;sha256=(Get-FileHash (Resolve-VerificationInput $root $waveState $path) -Algorithm SHA256).Hash.ToLowerInvariant()}})
$manifestHash=if($waveState){(Get-FileHash (Join-Path $waveState.Root 'manifest.json') -Algorithm SHA256).Hash.ToLowerInvariant()}else{$null}
if(!$ReuseBuild) {
$nativeResult=Build-WindowsNative $root $output $backend $false $false $inputRoot
$manifestTool='C:/Program Files (x86)/Windows Kits/10/bin/10.0.26100.0/x64/mt.exe'
if(!(Test-Path -LiteralPath $manifestTool)){throw 'Pinned manifest tool is required.'}
$priorPath=$env:PATH
$env:PATH=(Split-Path $manifestTool -Parent)+[IO.Path]::PathSeparator+$env:PATH
Push-Location -LiteralPath $inputRoot
try {
    & "$root/$($backend.compiler)" compile @(Get-C3InputArguments $sources) @examples -O1 $safety @($nativeResult.CompilerOptions) -z '/MANIFEST:EMBED' -z "/MANIFESTINPUT:$inputRoot/examples/windows-prototype/prototype.manifest" -o "$output/prototype-idle" @($nativeResult.Link)
    if($LASTEXITCODE){throw 'Idle observation compilation failed.'}
    & $manifestTool '-nologo' "-inputresource:$output/prototype-idle.exe;#1" "-out:$output/embedded.manifest"
    if($LASTEXITCODE){throw 'Idle manifest extraction failed.'}
    $embedded=Get-Content -LiteralPath "$output/embedded.manifest" -Raw
    if($embedded -notmatch 'PerMonitorV2' -or $embedded -notmatch 'Microsoft.Windows.Common-Controls'){throw 'Idle observation requires prototype manifest.'}
    foreach($record in $records){if((Get-FileHash "$inputRoot/$($record.path)" -Algorithm SHA256).Hash.ToLowerInvariant() -ne $record.sha256){throw "Idle observation input changed during compilation: $($record.path)"}}
    foreach($file in $nativeResult.RuntimeFiles){Copy-Item -LiteralPath $file -Destination $output}
    [IO.File]::WriteAllText("$output/build-inputs.json",([ordered]@{sources=$records;wave_manifest_sha256=$manifestHash;build_script_sha256=(Get-FileHash $PSCommandPath -Algorithm SHA256).Hash.ToLowerInvariant();optimization='-O1';safety=$safety;binary_sha256=(Get-FileHash "$output/prototype-idle.exe" -Algorithm SHA256).Hash.ToLowerInvariant()}|ConvertTo-Json -Depth 6))
} finally {Pop-Location;$env:PATH=$priorPath}
} else {
    $prior=Get-Content -LiteralPath "$output/build-inputs.json" -Raw|ConvertFrom-Json
    if($prior.safety -ne $safety -or $prior.optimization -ne '-O1'){throw 'Reused build mode differs from requested mode.'}
    if($prior.wave_manifest_sha256 -ne $manifestHash){throw 'Reused build wave differs from requested wave.'}
    if((Get-FileHash "$output/prototype-idle.exe" -Algorithm SHA256).Hash.ToLowerInvariant() -ne $prior.binary_sha256){throw 'Reused binary changed.'}
    foreach($record in $prior.sources) {
        # Runner fixes may reuse an unchanged compiled artifact. Preserve the
        # original build manifest; record the current measuring script below.
        if($record.path -eq 'tools/check-prototype-idle.ps1'){continue}
        if((Get-FileHash "$inputRoot/$($record.path)" -Algorithm SHA256).Hash.ToLowerInvariant() -ne $record.sha256){throw "Reused input changed: $($record.path)"}
    }
}
function Read-IdleLog([string]$Path) {
    if(!(Test-Path -LiteralPath $Path)){return ''}
    $stream=[IO.FileStream]::new($Path,[IO.FileMode]::Open,[IO.FileAccess]::Read,[IO.FileShare]::ReadWrite)
    $reader=[IO.StreamReader]::new($stream)
    try {return $reader.ReadToEnd()}finally{$reader.Dispose()}
}

$tag=$BackendSelection.ToLowerInvariant()
if($IsolatedDevices){$tag+='-isolated'}
$stdout="$output/observation-$tag.log";$stderr="$output/observation-$tag-errors.log"
$arguments=switch($BackendSelection){'Auto'{@()};'DX12Only'{@('--dx12-only')};'VulkanOnly'{@('--vulkan-only')};'AllEmptyFlags'{@('--all-empty-flags')};'D3D12First'{@('--d3d12-first')};'D3D12Fallback'{@('--d3d12-fallback')};default{@('--'+$BackendSelection.ToLowerInvariant())}}
$arguments=@($arguments)
if($IsolatedDevices){$arguments+='--isolated'}
$launch=@{FilePath="$output/prototype-idle.exe";WorkingDirectory=$output;PassThru=$true;WindowStyle='Hidden';RedirectStandardOutput=$stdout;RedirectStandardError=$stderr}
if($arguments.Count){$launch.ArgumentList=$arguments}
$child=Start-Process @launch
$clock=[Diagnostics.Stopwatch]::StartNew();$samples=[Collections.Generic.List[object]]::new();$ready=$false
try {
    while(!$child.HasExited) {
        if($clock.Elapsed.TotalSeconds -gt 45){throw 'Idle observation exceeded bounded duration.'}
        $content=Read-IdleLog $stdout
        if($content -match '(?m)^IDLE_READY\r?$'){$ready=$true}
        if($ready -and $content -notmatch '(?m)^IDLE_RESULT ') {
            $child.Refresh()
            if(!$child.HasExited){$samples.Add([ordered]@{elapsed_s=$clock.Elapsed.TotalSeconds;cpu_s=$child.TotalProcessorTime.TotalSeconds;working_set_bytes=$child.WorkingSet64;private_bytes=$child.PrivateMemorySize64})}
        }
        Start-Sleep -Milliseconds 100
    }
    $child.WaitForExit()
    if($child.ExitCode){throw "Hidden idle observation failed: $($child.ExitCode). See $stderr"}
    $content=Read-IdleLog $stdout
    $components=[regex]::Match($content,'(?m)^MEMORY_COMPONENTS (.+)$').Groups[1].Value|ConvertFrom-Json
    $rendererStaging=@([regex]::Matches($content,'(?m)^RENDERER_STAGING (.+)$')|ForEach-Object{$_.Groups[1].Value|ConvertFrom-Json})
    if($components.PSObject.Properties.Name -contains 'renderer_quad_bytes') {
        if($rendererStaging.Count -ne $components.window_count){throw 'Missing per-window renderer staging metrics.'}
        foreach($entry in $rendererStaging) {
            if($entry.capacity -lt 0 -or $entry.bytes -ne $entry.capacity*$components.renderer_quad_bytes){throw 'Invalid renderer staging allocation metric.'}
        }
    }
    $stages=@([regex]::Matches($content,'(?m)^MEMORY_STAGE (.+)$')|ForEach-Object{$_.Groups[1].Value|ConvertFrom-Json})
    $adapters=@([regex]::Matches($content,'(?m)^ADAPTER (.+)$')|ForEach-Object{$_.Groups[1].Value|ConvertFrom-Json})
    $adapter=if($adapters.Count){$adapters[0]}else{$null}
    $stageNames=@('before_session','session_initialized','native_window_created','instance_created','surface_created','adapter_selected','device_created','surface_configured','pipeline_created','gpu_opened','first_composed','first_presented','settled_idle','renderer_released','session_released')
    if($BackendSelection -eq 'D3D12Fallback'){$stageNames=@('before_session','session_initialized','native_window_created','instance_created','surface_created','adapter_selected','device_created','preferred_attempt_released')+$stageNames[2..14]}
    $hostWorkbench=$components.window_count -eq 2
    $identified=$adapters.Count -eq 2 -and $adapters[0].PSObject.Properties.Name -contains 'context_identity'
    $sharing=$identified -and !$IsolatedDevices
    $expectedDevices=if($sharing){1}else{2}
    if($hostWorkbench) {
        $firstStages=@('native_window_created','instance_created','surface_created','adapter_selected','device_created','surface_configured','pipeline_created')
        $nextStages=if($sharing){@('native_window_created','shared_device_attached','surface_configured','pipeline_created')}else{$firstStages}
        if($BackendSelection -eq 'D3D12Fallback'){
            $failed=@('native_window_created','instance_created','surface_created','adapter_selected','device_created','preferred_attempt_released')
            $firstStages=$failed+$firstStages;$nextStages=$failed+$nextStages
        }
        $gpuStages=@($firstStages+$nextStages|Select-Object -Unique)
        $stageNames=@('before_session','session_initialized')+$firstStages+$nextStages+@('gpu_opened','first_composed','first_presented','settled_idle','host_released','session_released')
        if($adapters.Count -ne 2 -or $adapters[0].window -ne 1 -or $adapters[1].window -ne 2 -or $components.live_gpu_devices -ne $expectedDevices){throw 'Workbench window/device count differs from selected sharing policy.'}
        if($identified -and @($adapters.context_identity|Sort-Object -Unique).Count -ne $expectedDevices){throw 'Observed unique context identities differ from live-device count.'}
        $gpuRecords=@($stages|Where-Object {$_.stage -in $gpuStages})
        if(($gpuRecords.window -join ',') -cne ((@(1)*$firstStages.Count+@(2)*$nextStages.Count) -join ',')){throw 'GPU memory stages must stay grouped by their owning Host window.'}
    }
    if(!$adapter -or (($stages.stage -join ',') -cne ($stageNames -join ','))){throw 'Missing or out-of-order memory stage/adapter observations.'}
    if($BackendSelection -eq 'D3D12First' -and @($adapters|Where-Object {$_.backend -ne 4}).Count){throw 'Preferred backend did not initialize on every adapter; no D3D12 reduction case.'}
    $observed=[regex]::Match($content,'(?m)^IDLE_RESULT (.+)$').Groups[1].Value|ConvertFrom-Json
    if(!$observed -or $samples.Count -lt 2){throw 'Missing idle observation or process samples.'}
    if($hostWorkbench) {
        $attempts=if($BackendSelection -eq 'D3D12Fallback'){if($sharing){3}else{4}}else{$expectedDevices}
        if($observed.window_count -ne 2 -or $observed.live_gpu_devices -ne $expectedDevices -or $observed.device_creation_attempts -ne $attempts){throw 'Workbench window/device ownership or creation attempts differ from the selected policy.'}
    }
    if($observed.visible -or $observed.active -or $observed.rapid_polls_under_5ms -or $observed.input_batches -or $observed.events -or $observed.redraws -or $observed.frames -or $observed.zero_waits){throw 'Hidden settled-idle invariants failed.'}
    $first=$samples[0];$last=$samples[$samples.Count-1];$seconds=$last.elapsed_s-$first.elapsed_s;$cpu=$last.cpu_s-$first.cpu_s
    if($seconds -le 0 -or $cpu -lt 0){throw 'Invalid process CPU sample interval.'}
    [long]$peakWorking=0;[long]$peakPrivate=0
    foreach($sample in $samples){$peakWorking=[Math]::Max($peakWorking,[long]$sample['working_set_bytes']);$peakPrivate=[Math]::Max($peakPrivate,[long]$sample['private_bytes'])}
    if($peakWorking -le 0 -or $peakPrivate -le 0){throw 'Missing process memory counters.'}
    foreach($record in $records){if((Get-FileHash "$inputRoot/$($record.path)" -Algorithm SHA256).Hash.ToLowerInvariant() -ne $record.sha256){throw "Idle observation input changed during measurement: $($record.path)"}}
    $scope=if($hostWorkbench){'Two hidden Host-owned workbench windows, shared model/root ownership, observed unique device identities and initial presentations; shared and isolated runs use the same binary. Sampled idle interval only; no visible-compositor or final performance-budget qualification.'}else{'Historical hidden owned window; one initial GPU presentation, no visible/active window; not visible-compositor qualification'}
    $report=[ordered]@{requested_backend=$BackendSelection;device_sharing=$sharing;isolated_devices_requested=$IsolatedDevices.IsPresent;wave_manifest_sha256=$manifestHash;measurement_script_sha256=(Get-FileHash $PSCommandPath -Algorithm SHA256).Hash.ToLowerInvariant();scope=$scope;binary_sha256=(Get-FileHash "$output/prototype-idle.exe" -Algorithm SHA256).Hash.ToLowerInvariant();logical_processors=[Environment]::ProcessorCount;sample_seconds=$seconds;cpu_seconds=$cpu;cpu_percent_one_core=100*$cpu/$seconds;cpu_percent_normalized=100*$cpu/$seconds/[Environment]::ProcessorCount;peak_sampled_working_set_bytes=$peakWorking;peak_sampled_private_bytes=$peakPrivate;components=$components;renderer_staging=$rendererStaging;adapter=$adapter;adapters=$adapters;memory_stages=$stages;observed=$observed;samples=$samples}
    [IO.File]::WriteAllText("$output/idle-report-$tag.json",($report|ConvertTo-Json -Depth 8))
    if($BackendSelection -eq 'Auto'){Copy-Item -LiteralPath "$output/idle-report-$tag.json" -Destination "$output/idle-report.json" -Force}
    $report.Remove('samples');$report|ConvertTo-Json -Depth 5
} finally {
    if(!$child.HasExited){$child.Kill();$child.WaitForExit()}
    $child.Dispose()
}
