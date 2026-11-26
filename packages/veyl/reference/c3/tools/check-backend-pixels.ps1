# Four independent GPU pixel suites, explicit per-suite backend, no native window.
[CmdletBinding()]
param([switch]$Unchecked,[string]$Wave,[switch]$Fast)
. "$PSScriptRoot/lib/quiet-gate.ps1"
if (Invoke-QuietGate $PSCommandPath $MyInvocation.PSCommandPath $PSBoundParameters) { return }
$VerbosePreference = 'SilentlyContinue'  # here -Verbose only means "show the full output"
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot -Parent
. "$PSScriptRoot/lib/verification-wave.ps1"
. "$PSScriptRoot/lib/project.ps1"
. "$PSScriptRoot/build/windows.ps1"
$waveState=Get-VerificationWave $root $Wave
$config=if($waveState){$waveState.Config}else{Get-Content "$root/config/targets.json" -Raw|ConvertFrom-Json}
$backend=Get-VerificationBackend $root $waveState $config.targets.'windows-x64'
$inputRoot=if($waveState){$waveState.InputRoot}else{$root}
$helper='tests/platform/windows/process_memory.c'
$backend.nativeSources+=@(Get-VerificationRelativePath $root (Resolve-VerificationInput $root $waveState $helper))
$mode=if($Unchecked){'unchecked'}else{'checked'}
$output=Get-VerificationOutput $root $waveState 'backend-pixels' $mode "build/backend-pixels/$mode"
New-Item -ItemType Directory -Force -Path $output|Out-Null
$sources=if($waveState){@(Get-VerificationSources $root $waveState 'runtime' -Relative)}else{@(Get-ProjectSources $root $config $backend|ForEach-Object{[IO.Path]::GetRelativePath($root,$_).Replace('\','/')})}
$sources=@($sources|Where-Object{!$_.StartsWith('src/kit/')})
$focused=@('tests/data/font_fixture.c3','tests/renderer/pixels.c3','tests/renderer/background_pixels.c3','tests/renderer/color_pixels.c3','tests/renderer/styled_line_pixels.c3','tests/renderer/backend_pixels.c3')
foreach($path in $focused){[void](Resolve-VerificationInput $root $waveState $path)}
$records=@(foreach($path in (@($sources)+$focused+@($helper,'src/render/wgpu/shaders/quad.wgsl','config/targets.json','.local/wgpu/include/webgpu/wgpu.h','.local/wgpu/include/webgpu/webgpu.h')|Sort-Object -Unique)){
    $snapshot=Resolve-VerificationInput $root $waveState $path
    @{path=$path;sha256=(Get-FileHash $snapshot -Algorithm SHA256).Hash.ToLowerInvariant()}
})
$native=if($waveState){Build-WindowsNative $root $output $backend $false $false $inputRoot}else{Build-WindowsNative $root $output $backend $false $false}
$safety=if($Unchecked){'--safe=no'}else{'--safe=yes'}
$optimization=if($Fast){'-O0'}else{'-O1'}
Push-Location -LiteralPath $inputRoot
try {
    & "$root/$($backend.compiler)" compile @(Get-C3InputArguments $sources) @focused $optimization $safety @($native.CompilerOptions) -o "$output/backend-pixels" @($native.Link)
    if($LASTEXITCODE){throw 'Backend pixel matrix compilation failed.'}
    foreach($record in $records){if((Get-FileHash "$inputRoot/$($record.path)" -Algorithm SHA256).Hash.ToLowerInvariant() -ne $record.sha256){throw "Backend pixel input changed: $($record.path)"}}
    foreach($file in $native.RuntimeFiles){Copy-Item -LiteralPath $file -Destination $output -Force}
    & "$output/backend-pixels.exe"|Tee-Object -FilePath "$output/pixels.log"
    if($LASTEXITCODE){throw 'Independent backend pixel matrix failed.'}
    $report=[ordered]@{optimization=$optimization;safety=$safety;scope='Offscreen readback only; no window/surface/compositor qualification';binary_sha256=(Get-FileHash "$output/backend-pixels.exe" -Algorithm SHA256).Hash.ToLowerInvariant();sources=$records}
    [IO.File]::WriteAllText("$output/build-inputs.json",($report|ConvertTo-Json -Depth 6))
} finally {Pop-Location}
