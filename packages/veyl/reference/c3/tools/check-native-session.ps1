# Bounded real hidden HWND check using this process's synthetic session messages.
[CmdletBinding()]
param([string]$Wave)
. "$PSScriptRoot/lib/quiet-gate.ps1"
if (Invoke-QuietGate $PSCommandPath $MyInvocation.PSCommandPath $PSBoundParameters) { return }
$VerbosePreference = 'SilentlyContinue'  # here -Verbose only means "show the full output"
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot -Parent
. "$PSScriptRoot/lib/verification-wave.ps1"
$waveState=Get-VerificationWave $root $Wave
$inputRoot=if($waveState){$waveState.InputRoot}else{$root}
$output=Get-VerificationOutput $root $waveState 'native-session' 'checked' 'build/native-session'
New-Item -ItemType Directory -Force -Path $output|Out-Null
$cl=Get-ChildItem 'C:/Program Files/Microsoft Visual Studio/*/*/VC/Tools/MSVC/*/bin/Hostx64/x64/cl.exe' -File|Sort-Object FullName -Descending|Select-Object -First 1
if(!$cl){throw 'Visual Studio x64 C tools are required.'}
$msvc=Split-Path (Split-Path (Split-Path (Split-Path $cl.FullName -Parent) -Parent) -Parent) -Parent
$sdk='C:/Program Files (x86)/Windows Kits/10';$version='10.0.26100.0'
$source=Resolve-VerificationInput $root $waveState 'tests/platform/windows/window_session_probe.c'
$hashed=@($source,"$inputRoot/src/platform/windows/native/window.c")+@(Get-ChildItem "$inputRoot/src/platform/windows/native" -Filter '*.h'|ForEach-Object FullName)
$records=@(foreach($path in $hashed|Sort-Object -Unique){@{path=[IO.Path]::GetRelativePath($inputRoot,$path).Replace('\','/');sha256=(Get-FileHash $path -Algorithm SHA256).Hash.ToLowerInvariant()}})
$previousInclude=$env:INCLUDE;$previousPath=$env:PATH
try {
    $env:INCLUDE="$msvc/include;$sdk/Include/$version/ucrt;$sdk/Include/$version/shared;$sdk/Include/$version/um"
    & $cl.FullName /nologo /std:c11 /W4 /WX /O2 /MD "/Fo$output/native-session.obj" "/Fe$output/native-session.exe" $source /link "/LIBPATH:$msvc/lib/x64" "/LIBPATH:$sdk/Lib/$version/um/x64" "/LIBPATH:$sdk/Lib/$version/ucrt/x64" user32.lib gdi32.lib imm32.lib ole32.lib shell32.lib uuid.lib runtimeobject.lib windowscodecs.lib
    if($LASTEXITCODE){throw 'Native session compilation failed.'}
} finally {$env:INCLUDE=$previousInclude;$env:PATH=$previousPath}
foreach($record in $records){if((Get-FileHash "$inputRoot/$($record.path)" -Algorithm SHA256).Hash.ToLowerInvariant() -ne $record.sha256){throw "Native session input changed: $($record.path)"}}
$process=Start-Process -FilePath "$output/native-session.exe" -WindowStyle Hidden -PassThru -RedirectStandardOutput "$output/observation.log" -RedirectStandardError "$output/error.log"
try {
    if(!$process.WaitForExit(15000)){$process.Kill();$process.WaitForExit();throw 'Native session probe exceeded 15-second deadline.'}
    if($process.ExitCode){$errorText=Get-Content "$output/error.log" -Raw;throw "Native session probe failed: $($process.ExitCode); $errorText"}
} finally {$process.Dispose()}
$lines=Get-Content "$output/observation.log";$lines|Write-Output
$match=[regex]::Match(($lines -join "`n"),'(?m)^NATIVE_SESSION (.+)$')
if(!$match.Success){throw 'Missing native session observation.'}
$report=[ordered]@{scope='Real hidden NativeWindow/Win32 session messages and owner cleanup; no C3 Host/Runtime/GPU or actual OS session qualification';binary_sha256=(Get-FileHash "$output/native-session.exe" -Algorithm SHA256).Hash.ToLowerInvariant();result=($match.Groups[1].Value|ConvertFrom-Json);sources=$records}
[IO.File]::WriteAllText("$output/session-report.json",($report|ConvertTo-Json -Depth 6))
