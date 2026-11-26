# Actual WM_CLOSE only to two own hidden inactive Host HWNDs; child runtime capped at 15s.
[CmdletBinding()]
param([switch]$Fast,[string]$Wave,[switch]$LiveFixtures)
. "$PSScriptRoot/lib/quiet-gate.ps1"
if (Invoke-QuietGate $PSCommandPath $MyInvocation.PSCommandPath $PSBoundParameters) { return }
$VerbosePreference = 'SilentlyContinue'  # here -Verbose only means "show the full output"
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot -Parent
. "$PSScriptRoot/lib/verification-wave.ps1"
. "$PSScriptRoot/lib/project.ps1"
$waveState=Get-VerificationWave $root $Wave
if($LiveFixtures -and !$waveState){throw '-LiveFixtures requires -Wave and explicitly overlays only the two private probe fixtures.'}
$config=if($waveState){$waveState.Config}else{Get-Content "$root/config/targets.json" -Raw|ConvertFrom-Json}
$backend=Get-VerificationBackend $root $waveState $config.targets.'windows-x64'
$inputRoot=if($waveState){$waveState.InputRoot}else{$root}
$optimization=if($Fast){'-O0'}else{'-O1'}
$output=Get-VerificationOutput $root $waveState "native-close-callback-$($optimization.TrimStart('-').ToLowerInvariant())" 'checked' "build/native-close-callback/checked-$($optimization.TrimStart('-'))"
New-Item -ItemType Directory -Force -Path $output|Out-Null
$fixtureWave=if($LiveFixtures){$null}else{$waveState}
$helper=Resolve-VerificationInput $root $fixtureWave 'tests/native-smoke/host_close_callback.c'
$entrySource=Resolve-VerificationInput $root $fixtureWave 'tests/focused/native_close_callback.c3'
$entry=if($LiveFixtures){$entrySource}else{[IO.Path]::GetRelativePath($inputRoot,$entrySource)}
$sources=if($waveState){@(Get-VerificationSources $root $waveState 'runtime' -Relative)}else{@(Get-ProjectSources $root $config $backend|ForEach-Object{Get-VerificationRelativePath $root $_})}
$recordPaths=@($helper,$entrySource,$PSCommandPath)
if(!$waveState){$recordPaths+=@($sources|ForEach-Object{Join-Path $root $_});$recordPaths+=@($backend.nativeSources|ForEach-Object{Join-Path $root $_})}
$records=@(foreach($path in @($recordPaths|Sort-Object -Unique)){@{path=(Get-VerificationRelativePath $root $path);sha256=(Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash.ToLowerInvariant()}})
. "$PSScriptRoot/build/windows.ps1"
$previousInclude=$env:INCLUDE
try {
    $native=Build-WindowsNative $root $output $backend $false $false $inputRoot
    $cl=Get-ChildItem 'C:/Program Files/Microsoft Visual Studio/*/*/VC/Tools/MSVC/*/bin/Hostx64/x64/cl.exe' -File|Sort-Object FullName -Descending|Select-Object -First 1
    if(!$cl){throw 'Visual Studio x64 SDK C tools required.'}
    & $cl.FullName /nologo /c /std:c11 /W4 /WX /O2 /MD "/Fo$output/host-close-callback.obj" $helper
    if($LASTEXITCODE){throw 'SDK owned-HWND close helper compilation failed.'}
    Push-Location -LiteralPath $inputRoot
    try {
        & "$root/$($backend.compiler)" compile @(Get-C3InputArguments $sources) $entry $optimization --safe=yes @($native.CompilerOptions) -o "$output/focused" @($native.Link) -z "$output/host-close-callback.obj"
    } finally {Pop-Location}
    if($LASTEXITCODE){throw 'Native Host should-close callback compilation failed.'}
} finally {$env:INCLUDE=$previousInclude}
foreach($file in $native.RuntimeFiles){Copy-Item -LiteralPath $file -Destination $output}
$child=Start-Process -FilePath "$output/focused.exe" -WorkingDirectory $output -WindowStyle Hidden -PassThru -RedirectStandardOutput "$output/observation.log" -RedirectStandardError "$output/error.log"
$timedOut=$false
try {
    if(!$child.WaitForExit(15000)){$timedOut=$true;$child.Kill();$child.WaitForExit()}
    $exitCode=$child.ExitCode
} finally {if(!$child.HasExited){$child.Kill();$child.WaitForExit()};$child.Dispose()}
Get-Content "$output/observation.log"|Write-Output
Get-Content "$output/error.log"|Write-Output
if($timedOut){throw 'Own hidden Host should-close callback child exceeded 15-second deadline; captured output retained.'}
if($exitCode){throw "Own hidden Host should-close callback probe failed: $exitCode"}
if(!(Select-String -LiteralPath "$output/observation.log" -Pattern '^NATIVE_HOST_CLOSE_CALLBACK passed:')){throw 'Missing Host should-close callback completion observation.'}
foreach($record in $records){if((Get-FileHash -LiteralPath "$root/$($record.path)" -Algorithm SHA256).Hash.ToLowerInvariant() -ne $record.sha256){throw "Probe input changed: $($record.path)"}}
if($waveState){$null=Get-VerificationWave $root $Wave}
$report=[ordered]@{pass=$true;scope='Two own hidden inactive Host HWNDs in both close orders; actual WM_CLOSE through ordinary Host.next and typed should-close callback outside WndProc; refusal/acceptance, duplicate coalescing, exact native request identity, peer survival, expired callback scopes and live capture/Host/GPU cleanup; no foreign-window actions, user input, foreground activation, actual OS shutdown or broad platform qualification';optimization=$optimization;wave=$Wave;fixture_mode=$(if($LiveFixtures){'explicit-live-fixtures-over-frozen-runtime'}elseif($waveState){'frozen'}else{'live'});binary_sha256=(Get-FileHash "$output/focused.exe" -Algorithm SHA256).Hash.ToLowerInvariant();sources=$records}
[IO.File]::WriteAllText("$output/close-callback-report.json",($report|ConvertTo-Json -Depth 6))
