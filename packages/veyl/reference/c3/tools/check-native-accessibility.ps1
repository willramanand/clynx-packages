# Two own hidden Host HWNDs + SDK MTA UIA reads/actions. Child runtime capped at 15s.
[CmdletBinding()]
param([switch]$Fast,[string]$Wave)
. "$PSScriptRoot/lib/quiet-gate.ps1"
if (Invoke-QuietGate $PSCommandPath $MyInvocation.PSCommandPath $PSBoundParameters) { return }
$VerbosePreference = 'SilentlyContinue'  # here -Verbose only means "show the full output"
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot -Parent
. "$PSScriptRoot/lib/verification-wave.ps1"
. "$PSScriptRoot/lib/project.ps1"
$waveState=Get-VerificationWave $root $Wave
$config=if($waveState){$waveState.Config}else{Get-Content "$root/config/targets.json" -Raw|ConvertFrom-Json}
$backend=Get-VerificationBackend $root $waveState $config.targets.'windows-x64'
$inputRoot=if($waveState){$waveState.InputRoot}else{$root}
$optimization=if($Fast){'-O0'}else{'-O1'}
$output=Get-VerificationOutput $root $waveState "native-accessibility-$($optimization.TrimStart('-').ToLowerInvariant())" 'checked' "build/native-accessibility/checked-$($optimization.TrimStart('-'))"
New-Item -ItemType Directory -Force -Path $output|Out-Null
. "$PSScriptRoot/build/windows.ps1"
$previousInclude=$env:INCLUDE
try {
    $native=Build-WindowsNative $root $output $backend $false $false $inputRoot
    $cl=Get-ChildItem 'C:/Program Files/Microsoft Visual Studio/*/*/VC/Tools/MSVC/*/bin/Hostx64/x64/cl.exe' -File|Sort-Object FullName -Descending|Select-Object -First 1
    if(!$cl){throw 'Visual Studio x64 SDK C++ tools required.'}
    $helper=Resolve-VerificationInput $root $waveState 'tests/native-smoke/host_accessibility.cpp'
    $entrySource=Resolve-VerificationInput $root $waveState 'tests/focused/native_accessibility.c3'
    $entry=[IO.Path]::GetRelativePath($inputRoot,$entrySource)
    $records=@(foreach($path in @($helper,$entrySource,$PSCommandPath)){@{path=[IO.Path]::GetRelativePath($root,$path).Replace('\','/');sha256=(Get-FileHash $path -Algorithm SHA256).Hash.ToLowerInvariant()}})
    & $cl.FullName /nologo /c /std:c++17 /EHsc /permissive- /W4 /WX /O2 /MD "/Fo$output/host-accessibility.obj" $helper
    if($LASTEXITCODE){throw 'SDK UIA helper compilation failed.'}
    $sources=if($waveState){@(Get-VerificationSources $root $waveState 'runtime' -Relative)}else{@(Get-ProjectSources $root $config $backend|ForEach-Object{Get-VerificationRelativePath $root $_})}
    Push-Location -LiteralPath $inputRoot
    try {
        & "$root/$($backend.compiler)" compile @(Get-C3InputArguments $sources) $entry $optimization --safe=yes @($native.CompilerOptions) -o "$output/focused" @($native.Link) -z "$output/host-accessibility.obj" -l oleaut32 -l uiautomationcore
    } finally {Pop-Location}
    if($LASTEXITCODE){throw 'Native Host accessibility compilation failed.'}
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
if($timedOut){throw 'Own hidden Host accessibility child exceeded 15-second deadline; captured output retained.'}
if($exitCode){throw "Own hidden Host accessibility probe failed: $exitCode"}
if(!(Select-String -LiteralPath "$output/observation.log" -Pattern '^NATIVE_HOST_ACCESSIBILITY passed:')){throw 'Missing Host accessibility completion observation.'}
foreach($record in $records){if((Get-FileHash "$root/$($record.path)" -Algorithm SHA256).Hash.ToLowerInvariant() -ne $record.sha256){throw "Probe input changed: $($record.path)"}}
if($waveState){$null=Get-VerificationWave $root $Wave}
$report=[ordered]@{pass=$true;scope='Two own hidden inactive Host HWNDs; SDK MTA UIA role/name/value/selection and SetValue/Select/Invoke through checked owner handlers, Unicode model/history publication, stale/read-only/unsupported/retired failures, peer isolation and capture/COM/Host/GPU cleanup; no screen-reader or broad AT qualification';binary_sha256=(Get-FileHash "$output/focused.exe" -Algorithm SHA256).Hash.ToLowerInvariant();sources=$records}
[IO.File]::WriteAllText("$output/accessibility-report.json",($report|ConvertTo-Json -Depth 6))
