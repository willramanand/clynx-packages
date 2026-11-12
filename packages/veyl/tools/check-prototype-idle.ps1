# Observe bounded hidden native idle behavior and explicit process memory counters.
param([switch]$Unchecked,[switch]$ReuseBuild,[ValidateSet('Auto','DX12','Vulkan','DX12Only','VulkanOnly','AllEmptyFlags')][string]$BackendSelection='Auto')
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot -Parent
. "$root/tools/lib/project.ps1"
. "$root/tools/lib/python.ps1"
. "$root/tools/build/windows.ps1"
$config=Get-Content "$root/config/targets.json" -Raw | ConvertFrom-Json
$backend=$config.targets.'windows-x64'
$backend.nativeSources+=@('tests/platform/windows/process_memory.c')
$output=Join-Path $root 'build/prototype-idle'
New-Item -ItemType Directory -Path $output -Force | Out-Null

$sources=@(Get-ProjectSources $root $config $backend | ForEach-Object {[IO.Path]::GetRelativePath($root,$_).Replace('\','/')} | Where-Object {!$_.StartsWith('src/kit/')})
$examples=@('examples/windows-prototype/model.c3','examples/windows-prototype/motion.c3','examples/windows-prototype/native_modal.c3','examples/windows-prototype/screens.c3','examples/windows-prototype/app.c3','examples/windows-prototype/services.c3','tests/renderer/prototype_idle.c3')
$safety=if($Unchecked){'--safe=no'}else{'--safe=yes'}
$hashed=@($sources)+$examples+@($backend.nativeSources)+@('config/targets.json','tools/check-prototype-idle.ps1','src/render/wgpu/shaders/quad.wgsl','examples/windows-prototype/assets/sample-pack.txt')
$hashed+=@(Get-ChildItem "$root/src/platform/windows/native" -Filter '*.h' -Recurse | ForEach-Object {[IO.Path]::GetRelativePath($root,$_.FullName).Replace('\','/')})
$hashed+=@('examples/windows-prototype/prototype.manifest','.local/wgpu/include/webgpu/wgpu.h','.local/wgpu/include/webgpu/webgpu.h')
$records=@(foreach($path in $hashed | Sort-Object -Unique){@{path=$path;sha256=(Get-FileHash "$root/$path" -Algorithm SHA256).Hash.ToLowerInvariant()}})
if(!$ReuseBuild) {
$nativeResult=Build-WindowsNative $root $output $backend $false $false
$manifestTool='C:/Program Files (x86)/Windows Kits/10/bin/10.0.26100.0/x64/mt.exe'
if(!(Test-Path -LiteralPath $manifestTool)){throw 'Pinned manifest tool is required.'}
$priorPath=$env:PATH
$env:PATH=(Split-Path $manifestTool -Parent)+[IO.Path]::PathSeparator+$env:PATH
Push-Location -LiteralPath $root
try {
    & "$root/$($backend.compiler)" compile @sources @examples -O1 $safety @($nativeResult.CompilerOptions) -z '/MANIFEST:EMBED' -z "/MANIFESTINPUT:$root/examples/windows-prototype/prototype.manifest" -o "$output/prototype-idle" @($nativeResult.Link)
    if($LASTEXITCODE){throw 'Idle observation compilation failed.'}
    & $manifestTool '-nologo' "-inputresource:$output/prototype-idle.exe;#1" "-out:$output/embedded.manifest"
    if($LASTEXITCODE){throw 'Idle manifest extraction failed.'}
    $embedded=Get-Content -LiteralPath "$output/embedded.manifest" -Raw
    if($embedded -notmatch 'PerMonitorV2' -or $embedded -notmatch 'Microsoft.Windows.Common-Controls'){throw 'Idle observation requires prototype manifest.'}
    foreach($record in $records){if((Get-FileHash "$root/$($record.path)" -Algorithm SHA256).Hash.ToLowerInvariant() -ne $record.sha256){throw "Idle observation input changed during compilation: $($record.path)"}}
    foreach($file in $nativeResult.RuntimeFiles){Copy-Item -LiteralPath $file -Destination $output}
    [IO.File]::WriteAllText("$output/build-inputs.json",([ordered]@{sources=$records;optimization='-O1';safety=$safety;binary_sha256=(Get-FileHash "$output/prototype-idle.exe" -Algorithm SHA256).Hash.ToLowerInvariant()}|ConvertTo-Json -Depth 6))
} finally {Pop-Location;$env:PATH=$priorPath}
} else {
    $prior=Get-Content -LiteralPath "$output/build-inputs.json" -Raw|ConvertFrom-Json
    if($prior.safety -ne $safety -or $prior.optimization -ne '-O1'){throw 'Reused build mode differs from requested mode.'}
    if((Get-FileHash "$output/prototype-idle.exe" -Algorithm SHA256).Hash.ToLowerInvariant() -ne $prior.binary_sha256){throw 'Reused binary changed.'}
    foreach($record in $prior.sources) {
        # Runner fixes may reuse an unchanged compiled artifact. Preserve the
        # original build manifest; record the current measuring script below.
        if($record.path -eq 'tools/check-prototype-idle.ps1'){continue}
        if((Get-FileHash "$root/$($record.path)" -Algorithm SHA256).Hash.ToLowerInvariant() -ne $record.sha256){throw "Reused input changed: $($record.path)"}
    }
}
function Read-IdleLog([string]$Path) {
    if(!(Test-Path -LiteralPath $Path)){return ''}
    $stream=[IO.FileStream]::new($Path,[IO.FileMode]::Open,[IO.FileAccess]::Read,[IO.FileShare]::ReadWrite)
    $reader=[IO.StreamReader]::new($stream)
    try {return $reader.ReadToEnd()}finally{$reader.Dispose()}
}

$tag=$BackendSelection.ToLowerInvariant()
$stdout="$output/observation-$tag.log";$stderr="$output/observation-$tag-errors.log"
$arguments=switch($BackendSelection){'Auto'{@()};'DX12Only'{@('--dx12-only')};'VulkanOnly'{@('--vulkan-only')};'AllEmptyFlags'{@('--all-empty-flags')};default{@('--'+$tag)}}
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
    $stages=@([regex]::Matches($content,'(?m)^MEMORY_STAGE (.+)$')|ForEach-Object{$_.Groups[1].Value|ConvertFrom-Json})
    $adapter=[regex]::Match($content,'(?m)^ADAPTER (.+)$').Groups[1].Value|ConvertFrom-Json
    if($stages.Count -ne 15 -or !$adapter){throw 'Missing memory stage or adapter observations.'}
    $observed=[regex]::Match($content,'(?m)^IDLE_RESULT (.+)$').Groups[1].Value|ConvertFrom-Json
    if(!$observed -or $samples.Count -lt 2){throw 'Missing idle observation or process samples.'}
    $first=$samples[0];$last=$samples[$samples.Count-1];$seconds=$last.elapsed_s-$first.elapsed_s;$cpu=$last.cpu_s-$first.cpu_s
    if($seconds -le 0 -or $cpu -lt 0){throw 'Invalid process CPU sample interval.'}
    [long]$peakWorking=0;[long]$peakPrivate=0
    foreach($sample in $samples){$peakWorking=[Math]::Max($peakWorking,[long]$sample['working_set_bytes']);$peakPrivate=[Math]::Max($peakPrivate,[long]$sample['private_bytes'])}
    if($peakWorking -le 0 -or $peakPrivate -le 0){throw 'Missing process memory counters.'}
    $report=[ordered]@{requested_backend=$BackendSelection;measurement_script_sha256=(Get-FileHash $PSCommandPath -Algorithm SHA256).Hash.ToLowerInvariant();scope='Hidden owned window; one initial GPU presentation, no visible/active window; not visible-compositor qualification';binary_sha256=(Get-FileHash "$output/prototype-idle.exe" -Algorithm SHA256).Hash.ToLowerInvariant();logical_processors=[Environment]::ProcessorCount;sample_seconds=$seconds;cpu_seconds=$cpu;cpu_percent_one_core=100*$cpu/$seconds;cpu_percent_normalized=100*$cpu/$seconds/[Environment]::ProcessorCount;peak_sampled_working_set_bytes=$peakWorking;peak_sampled_private_bytes=$peakPrivate;components=$components;adapter=$adapter;memory_stages=$stages;observed=$observed;samples=$samples}
    [IO.File]::WriteAllText("$output/idle-report-$tag.json",($report|ConvertTo-Json -Depth 8))
    if($BackendSelection -eq 'Auto'){Copy-Item -LiteralPath "$output/idle-report-$tag.json" -Destination "$output/idle-report.json" -Force}
    $report.Remove('samples');$report|ConvertTo-Json -Depth 5
} finally {
    if(!$child.HasExited){$child.Kill();$child.WaitForExit()}
    $child.Dispose()
}
