# Observe bounded hidden Session/Host startup and CPU-side elapsed frame/input timings.
param([switch]$Unchecked,[switch]$ReuseBuild,[string]$Wave,[ValidateSet('Auto','DX12','Vulkan','DX12Only','VulkanOnly','D3D12First')][string]$BackendSelection='D3D12First',[switch]$Profile)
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
$output=Get-VerificationOutput $root $waveState 'prototype-timing' $mode ('build/prototype-timing/'+$mode)
New-Item -ItemType Directory -Path $output -Force | Out-Null

$sources=if($waveState){@(Get-VerificationSources $root $waveState 'runtime' -Relative)}else{@(Get-ProjectSources $root $config $backend | ForEach-Object {[IO.Path]::GetRelativePath($root,$_).Replace('\','/')})}
$sources=@($sources | Where-Object {!$_.StartsWith('src/kit/')})
$examples=@('examples/windows-prototype/notes.c3','examples/windows-prototype/model.c3','examples/windows-prototype/motion.c3','examples/windows-prototype/native_modal.c3','examples/windows-prototype/screens.c3','examples/windows-prototype/app.c3','examples/windows-prototype/services.c3','tests/renderer/prototype_timing.c3')
$safety=if($Unchecked){'--safe=no'}else{'--safe=yes'}
# -Profile enables stdx::time::profile @zone timing (feature STDX_PROFILE).
$profileFlags=if($Profile){@('-D','STDX_PROFILE')}else{@()}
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
    & "$root/$($backend.compiler)" compile @(Get-C3InputArguments $sources) @examples -O1 $safety @profileFlags @($nativeResult.CompilerOptions) -z '/MANIFEST:EMBED' -z "/MANIFESTINPUT:$inputRoot/examples/windows-prototype/prototype.manifest" -o "$output/prototype-timing" @($nativeResult.Link)
    if($LASTEXITCODE){throw 'Timing observation compilation failed.'}
    & $manifestTool '-nologo' "-inputresource:$output/prototype-timing.exe;#1" "-out:$output/embedded.manifest"
    if($LASTEXITCODE){throw 'Timing manifest extraction failed.'}
    $embedded=Get-Content -LiteralPath "$output/embedded.manifest" -Raw
    if($embedded -notmatch 'PerMonitorV2' -or $embedded -notmatch 'Microsoft.Windows.Common-Controls'){throw 'Timing observation requires prototype manifest.'}
    foreach($record in $records){if((Get-FileHash "$inputRoot/$($record.path)" -Algorithm SHA256).Hash.ToLowerInvariant() -ne $record.sha256){throw "Timing observation input changed during compilation: $($record.path)"}}
    foreach($file in $nativeResult.RuntimeFiles){Copy-Item -LiteralPath $file -Destination $output}
    [IO.File]::WriteAllText("$output/build-inputs.json",([ordered]@{sources=$records;wave_manifest_sha256=$manifestHash;build_script_sha256=(Get-FileHash $PSCommandPath -Algorithm SHA256).Hash.ToLowerInvariant();optimization='-O1';safety=$safety;profile=[bool]$Profile;binary_sha256=(Get-FileHash "$output/prototype-timing.exe" -Algorithm SHA256).Hash.ToLowerInvariant()}|ConvertTo-Json -Depth 6))
} finally {Pop-Location;$env:PATH=$priorPath}
} else {
    $prior=Get-Content -LiteralPath "$output/build-inputs.json" -Raw|ConvertFrom-Json
    if($prior.safety -ne $safety -or $prior.optimization -ne '-O1' -or [bool]$prior.profile -ne [bool]$Profile){throw 'Reused build mode differs from requested mode.'}
    if($prior.wave_manifest_sha256 -ne $manifestHash){throw 'Reused build wave differs from requested wave.'}
    if((Get-FileHash "$output/prototype-timing.exe" -Algorithm SHA256).Hash.ToLowerInvariant() -ne $prior.binary_sha256){throw 'Reused binary changed.'}
    $priorMembership=@($prior.sources.path|Sort-Object -Unique) -join "`n"
    $currentMembership=@($records.path|Sort-Object -Unique) -join "`n"
    if($priorMembership -cne $currentMembership){throw 'Reused build source membership differs from current inputs.'}
    foreach($record in $prior.sources) {
        # Runner fixes may reuse an unchanged compiled artifact. Preserve the
        # original build manifest; record the current measuring script below.
        if($record.path -eq 'tools/check-prototype-timing.ps1'){continue}
        if((Get-FileHash "$inputRoot/$($record.path)" -Algorithm SHA256).Hash.ToLowerInvariant() -ne $record.sha256){throw "Reused input changed: $($record.path)"}
    }
}
function Read-TimingLog([string]$Path) {
    if(!(Test-Path -LiteralPath $Path)){return ''}
    $stream=[IO.FileStream]::new($Path,[IO.FileMode]::Open,[IO.FileAccess]::Read,[IO.FileShare]::ReadWrite)
    $reader=[IO.StreamReader]::new($stream)
    try {return $reader.ReadToEnd()}finally{$reader.Dispose()}
}
function Read-TimingRecords([string]$Content,[string]$Prefix) {
    @([regex]::Matches($Content,('(?m)^'+[regex]::Escape($Prefix)+' (.+)$'))|ForEach-Object{$_.Groups[1].Value|ConvertFrom-Json})
}
function Get-TimingSummary($Values,[int]$Warmup) {
    $ordered=@($Values|ForEach-Object{[double]$_}|Sort-Object)
    if(!$ordered.Count){throw 'Timing summary requires samples.'}
    foreach($value in $ordered){if([double]::IsNaN($value) -or [double]::IsInfinity($value) -or $value -lt 0){throw 'Timing value must be finite and nonnegative.'}}
    $middle=[int][Math]::Floor($ordered.Count/2)
    $median=if($ordered.Count%2){$ordered[$middle]}else{($ordered[$middle-1]+$ordered[$middle])/2}
    [ordered]@{unit='ns';warmup=$Warmup;samples=$ordered.Count;min=$ordered[0];median=$median;p95=$ordered[[int][Math]::Ceiling(0.95*$ordered.Count)-1];max=$ordered[-1]}
}
$tag=$BackendSelection.ToLowerInvariant()
$stdout="$output/observation-$tag.log";$stderr="$output/observation-$tag-errors.log"
$arguments=switch($BackendSelection){'Auto'{@('--auto')};'DX12Only'{@('--dx12-only')};'VulkanOnly'{@('--vulkan-only')};'D3D12First'{@('--d3d12-first')};default{@('--'+$BackendSelection.ToLowerInvariant())}}
$launch=@{FilePath="$output/prototype-timing.exe";WorkingDirectory=$output;PassThru=$true;WindowStyle='Hidden';RedirectStandardOutput=$stdout;RedirectStandardError=$stderr;ArgumentList=$arguments}
$child=Start-Process @launch
$clock=[Diagnostics.Stopwatch]::StartNew()
try {
    while(!$child.HasExited) {
        if($clock.Elapsed.TotalSeconds -gt 60){throw 'Timing observation exceeded bounded duration.'}
        Start-Sleep -Milliseconds 100
    }
    $child.WaitForExit()
    if($child.ExitCode){throw "Hidden timing observation failed: $($child.ExitCode). See $stderr"}
    $content=Read-TimingLog $stdout
    $startup=@(Read-TimingRecords $content 'TIMING_STARTUP')
    $adapters=@(Read-TimingRecords $content 'ADAPTER')
    $samples=@(Read-TimingRecords $content 'TIMING_SAMPLE')
    $idle=@(Read-TimingRecords $content 'TIMING_IDLE')
    $result=@(Read-TimingRecords $content 'TIMING_RESULT')
    if($startup.Count -ne 1 -or $result.Count -ne 1 -or $idle.Count -ne 1 -or $adapters.Count -ne 2){throw 'Missing timing, adapter, idle or teardown observations.'}
    $startup=$startup[0];$idle=$idle[0];$result=$result[0]
    if($startup.accepted_presentations -ne 2 -or $result.window_count -ne 2 -or $result.closed_windows -ne 2 -or $result.visible -or $result.active -or $result.warmup_per_phase -ne 8 -or $result.samples_per_phase -ne 32){throw 'Hidden workbench ownership/workload invariants failed.'}
    if($idle.polls -ne 4 -or $idle.redraws -or $idle.accepted_presentations){throw 'Timing workload did not stop redrawing at settled idle.'}
    if($adapters[0].window -ne 1 -or $adapters[1].window -ne 2 -or $adapters[0].context_identity -ne $adapters[1].context_identity){throw 'Expected two ordered Host windows sharing one GPU context.'}
    $expectedBackend=switch($BackendSelection){'DX12'{4};'DX12Only'{4};'Vulkan'{6};'VulkanOnly'{6};default{0}}
    if($expectedBackend -and @($adapters|Where-Object{$_.backend -ne $expectedBackend}).Count){throw 'Observed backend differs from explicit request.'}
    $adapterText=@([regex]::Matches($content,'(?m)^ADAPTER_TEXT ([12])\t([^\t\r\n]*)\t([^\r\n]*)\r?$')|ForEach-Object{[ordered]@{window=[int]$_.Groups[1].Value;device=$_.Groups[2].Value;description=$_.Groups[3].Value}})
    if($adapterText.Count -ne 2){throw 'Missing adapter names.'}
    $summary=[ordered]@{}
    foreach($phase in @('forced_frame','synthetic_theme_toggle')) {
        $rows=@($samples|Where-Object{$_.phase -ceq $phase})
        if($rows.Count -ne $result.samples_per_phase -or ($rows.index -join ',') -cne ((0..($result.samples_per_phase-1)) -join ',')){throw "Missing or misordered samples: $phase"}
        foreach($row in $rows) {
            if($row.accepted_presentations -ne 2 -or $row.total_ns -ne $row.cpu_build_layout_ns+$row.cpu_host_submit_accept_ns){throw "Invalid accepted presentation/timing boundaries: $phase"}
        }
        $summary[$phase]=[ordered]@{
            cpu_build_layout=Get-TimingSummary $rows.cpu_build_layout_ns $result.warmup_per_phase
            cpu_host_submit_accept=Get-TimingSummary $rows.cpu_host_submit_accept_ns $result.warmup_per_phase
            total_to_both_accepted=Get-TimingSummary $rows.total_ns $result.warmup_per_phase
        }
    }
    if($samples.Count -ne 2*$result.samples_per_phase){throw 'Unexpected timing sample phase.'}
    if($startup.session_start_to_first_accepted_ns -le 0 -or $startup.session_start_to_first_accepted_ns -gt $startup.session_start_to_both_accepted_ns){throw 'Invalid first accepted presentation timestamp.'}
    if($startup.session_start_to_both_accepted_ns -ne $startup.session_init_ns+$startup.first_cpu_build_layout_ns+$startup.first_cpu_host_submit_accept_ns){throw 'Invalid startup timing boundary.'}
    foreach($record in $records){if((Get-FileHash "$inputRoot/$($record.path)" -Algorithm SHA256).Hash.ToLowerInvariant() -ne $record.sha256){throw "Timing observation input changed during measurement: $($record.path)"}}
    $build=Get-Content -LiteralPath "$output/build-inputs.json" -Raw|ConvertFrom-Json
    if((Get-FileHash "$output/prototype-timing.exe" -Algorithm SHA256).Hash.ToLowerInvariant() -ne $build.binary_sha256){throw 'Timing binary changed during measurement.'}
    $report=[ordered]@{
        requested_backend=$BackendSelection;optimization=$build.optimization;safety=$build.safety
        wave_manifest_sha256=$manifestHash;binary_sha256=$build.binary_sha256
        measurement_script_sha256=(Get-FileHash $PSCommandPath -Algorithm SHA256).Hash.ToLowerInvariant()
        build_script_sha256=$build.build_script_sha256;source_hashes=$build.sources
        clock='C3 std::time::clock monotonic QueryPerformanceCounter clock on Windows; nanosecond units do not imply nanosecond resolution.'
        scope='Two hidden nonactive production Session/Host workbench windows, one shared GPU context. CPU-side elapsed durations include any blocking in the measured calls. Accepted presentation means the backend draw reported accepted; neither physical display latency nor GPU-completion latency. No performance budget or broad qualification is asserted.'
        workload='Eight warmups then 32 forced Session.refresh(true)+Host.draw samples, followed by eight warmups then 32 copied F6 theme-toggle commands through Session.handle+Host.draw; production reduced-motion preference enabled after first presentation. Both windows must be accepted per sample. The nonprintable F6 shortcut requires no fabricated native key ticket or text preview. No OS input injection.'
        boundaries=[ordered]@{
            startup='Immediately before Session.init(false) to the first production backend draw returning accepted, observed by a test driver wrapper. A separate total records Host.draw return after both windows. Excludes process creation, executable load and pre-main initialization. One session observation, no startup warmups; OS/driver/file caches are uncontrolled.'
            cpu_build_layout='Forced frame: Session.refresh(true), including app flush, root rebuild, retained layout/paint and validation. Synthetic theme toggle: Session.handle copied key dispatch including its production refresh. Build and layout are combined, not independently instrumented.'
            cpu_host_submit_accept='Host.draw entry to return: Host synchronization/properties, renderer CPU-side upload/encode/submit/present calls and frame callback delivery for both windows.'
            total_to_both_accepted='Start of measured refresh or own copied input dispatch to Host.draw return accepting both windows; no OS event queue interval.'
            percentile='Median is the middle value or mean of the two middle values. p95 uses nearest rank ceil(0.95*N). Startup/teardown each have N=1, so their distribution fields repeat a single observation.'
        }
        startup=Get-TimingSummary @($startup.session_start_to_first_accepted_ns) 0
        startup_components=$startup;phases=$summary;adapters=$adapters;adapter_text=$adapterText
        idle=$idle;teardown=Get-TimingSummary @($result.teardown_ns) 0;observed=$result;samples=$samples
    }
    $reportPath="$output/timing-report-$tag.json"
    [IO.File]::WriteAllText($reportPath,($report|ConvertTo-Json -Depth 12))
    [ordered]@{report=$reportPath;requested_backend=$BackendSelection;safety=$build.safety;binary_sha256=$build.binary_sha256;startup=$report.startup;phases=$summary;adapters=$adapters;idle=$idle;observed=$result}|ConvertTo-Json -Depth 8
} finally {
    if(!$child.HasExited){$child.Kill();$child.WaitForExit()}
    $child.Dispose()
}
