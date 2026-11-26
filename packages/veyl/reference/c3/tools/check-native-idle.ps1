# Opt-in bounded hidden owned-thread observation; no user input or visible UI.
param([switch]$Observe,[string]$Wave)
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot -Parent
. "$PSScriptRoot/lib/verification-wave.ps1"
$waveState=Get-VerificationWave $root $Wave
$inputRoot=if($waveState){$waveState.InputRoot}else{$root}
$output=Get-VerificationOutput $root $waveState 'native-idle' 'checked' 'build/native-idle'
New-Item -ItemType Directory -Force -Path $output|Out-Null
$cl=Get-ChildItem 'C:/Program Files/Microsoft Visual Studio' -Filter cl.exe -Recurse|Where-Object{$_.FullName -match '\\bin\\Hostx64\\x64\\cl.exe$'}|Sort-Object FullName -Descending|Select-Object -First 1
if(!$cl){throw 'Visual Studio x64 C tools are required.'}
$msvc=Split-Path (Split-Path (Split-Path (Split-Path $cl.FullName -Parent) -Parent) -Parent) -Parent
$sdk='C:/Program Files (x86)/Windows Kits/10';$version='10.0.26100.0'
$env:INCLUDE="$msvc/include;$sdk/Include/$version/ucrt;$sdk/Include/$version/shared;$sdk/Include/$version/um"
$source=Resolve-VerificationInput $root $waveState 'tests/platform/windows/window_idle_probe.c'
$hashed=@($source,"$inputRoot/src/platform/windows/native/window.c")+@(Get-ChildItem "$inputRoot/src/platform/windows/native" -Filter '*.h'|ForEach-Object FullName)
$records=@(foreach($path in $hashed|Sort-Object -Unique){@{path=[IO.Path]::GetRelativePath($inputRoot,$path).Replace('\','/');sha256=(Get-FileHash $path -Algorithm SHA256).Hash.ToLowerInvariant()}})
& $cl.FullName /nologo /std:c11 /W4 /WX /O2 /MD "/Fo$output/native-idle.obj" "/Fe$output/native-idle.exe" $source /link "/LIBPATH:$msvc/lib/x64" "/LIBPATH:$sdk/Lib/$version/um/x64" "/LIBPATH:$sdk/Lib/$version/ucrt/x64" user32.lib gdi32.lib imm32.lib ole32.lib shell32.lib uuid.lib runtimeobject.lib windowscodecs.lib
if($LASTEXITCODE){throw 'Native idle observation compilation failed.'}
foreach($record in $records){if((Get-FileHash "$inputRoot/$($record.path)" -Algorithm SHA256).Hash.ToLowerInvariant() -ne $record.sha256){throw "Native idle input changed: $($record.path)"}}
$arguments=if($Observe){@('--observe')}else{@()}
$lines=@(& "$output/native-idle.exe" @arguments)
if($LASTEXITCODE){throw "Native idle assertion failed: $LASTEXITCODE"}
$lines|Set-Content "$output/observation.log";$lines|Write-Output
$match=[regex]::Match(($lines -join "`n"),'(?m)^NATIVE_IDLE (.+)$')
if(!$match.Success){throw 'Missing native idle observation.'}
$result=$match.Groups[1].Value|ConvertFrom-Json
$report=[ordered]@{scope='Real hidden native window, own non-input thread message, no GPU/presentation/visible qualification';observe_only=[bool]$Observe;logical_processors=[Environment]::ProcessorCount;binary_sha256=(Get-FileHash "$output/native-idle.exe" -Algorithm SHA256).Hash.ToLowerInvariant();result=$result;sources=$records}
[IO.File]::WriteAllText("$output/idle-report.json",($report|ConvertTo-Json -Depth 6))
