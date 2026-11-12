# Opt-in only. Creates one unshown project-owned HWND in a bounded own child.
param([string]$Manifest='', [string]$Output='build/native-provider-smoke')
$ErrorActionPreference='Stop'
$root=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../..'))
. "$root/tools/lib/verification-wave.ps1"
if (!$Manifest) {
    $waveName='provider-smoke-'+(Get-Date -Format 'yyyyMMdd-HHmmss')+'-'+[guid]::NewGuid().ToString('N').Substring(0,8)
    & "$root/tools/freeze-check-wave.ps1" -Name $waveName -WorkspaceRoot $root
    $Manifest="build/verification-waves/$waveName/manifest.json"
}
$wave=Get-VerificationWave $root $Manifest
$out=Resolve-VerificationWorkspacePath $root $Output
New-Item -ItemType Directory -Force -Path $out|Out-Null
$resultPath=Join-Path $out 'result.json'
if (Test-Path -LiteralPath $resultPath) {Remove-Item -LiteralPath $resultPath}
$source=Join-Path $PSScriptRoot 'provider.cpp'
$sourceHash=(Get-FileHash -LiteralPath $source -Algorithm SHA256).Hash
$runnerHash=(Get-FileHash -LiteralPath $PSCommandPath -Algorithm SHA256).Hash
$backend=Get-VerificationBackend $root $wave $wave.Config.targets.'windows-x64'
. "$root/tools/build/windows.ps1"
$dependencies=Build-WindowsNative $root $out $backend $false $false $wave.InputRoot
. "$root/tools/build/accessibility.ps1"
$accessibility=Build-AccessibilityNative $root -ProjectSourceRoot $wave.InputRoot
$cl=Get-ChildItem 'C:/Program Files/Microsoft Visual Studio' -Filter cl.exe -Recurse |
    Where-Object {$_.FullName -match '\\bin\\Hostx64\\x64\\cl.exe$'} |
    Sort-Object FullName -Descending|Select-Object -First 1
if (!$cl) {throw 'Visual Studio C++ x64 tools required.'}
$msvc=Split-Path (Split-Path (Split-Path (Split-Path $cl.FullName -Parent) -Parent) -Parent) -Parent
$sdk='C:/Program Files (x86)/Windows Kits/10';$version='10.0.26100.0'
$arguments=@('/nologo','/std:c++17','/EHsc','/permissive-','/W4','/WX','/O2','/MD',
    "/I$sdk/Include/$version/winrt","/I$($wave.InputRoot)/src/platform/windows/native","/Fo$out/provider.obj","/Fe$out/provider.exe",$source,
    "$out/window.obj",'/link',"/LIBPATH:$msvc/lib/x64","/LIBPATH:$sdk/Lib/$version/um/x64","/LIBPATH:$sdk/Lib/$version/ucrt/x64",
    "$($accessibility.Output)/release/gpui_c3_accessibility.dll.lib",'user32.lib','gdi32.lib','imm32.lib','ole32.lib','oleaut32.lib','uuid.lib','shell32.lib','uiautomationcore.lib')
& $cl.FullName @arguments|Out-Host
if ($LASTEXITCODE) {throw 'Hidden provider smoke compilation failed.'}
foreach($runtime in $dependencies.RuntimeFiles){Copy-Item -LiteralPath $runtime -Destination $out}
if ((Get-FileHash -LiteralPath $source -Algorithm SHA256).Hash -ne $sourceHash -or
    (Get-FileHash -LiteralPath $PSCommandPath -Algorithm SHA256).Hash -ne $runnerHash) {throw 'Smoke source changed during compilation.'}
$stdout=Join-Path $out 'stdout.log';$stderr=Join-Path $out 'stderr.log'
# This is the only process this runner may terminate. Never enumerate or operate
# other application windows/processes; the child itself owns its HWND and pump.
$child=Start-Process -FilePath "$out/provider.exe" -ArgumentList '--own-hidden-child' -WorkingDirectory $out -WindowStyle Hidden -PassThru -RedirectStandardOutput $stdout -RedirectStandardError $stderr
$timedOut=$false
try {
    if (!$child.WaitForExit(45000)) {$timedOut=$true;$child.Kill();$child.WaitForExit()}
    $exitCode=$child.ExitCode
} finally {
    if (!$child.HasExited) {$child.Kill();$child.WaitForExit()}
    $child.Dispose()
}
Get-Content -LiteralPath $stdout|Out-Host
Get-Content -LiteralPath $stderr|Out-Host
if ($timedOut) {throw 'Own hidden provider child exceeded its deadline and was terminated.'}
if ($exitCode) {throw "Own hidden provider child failed: $exitCode"}
$null=Get-VerificationWave $root $Manifest
if ((Get-FileHash -LiteralPath $source -Algorithm SHA256).Hash -ne $sourceHash -or
    (Get-FileHash -LiteralPath $PSCommandPath -Algorithm SHA256).Hash -ne $runnerHash) {throw 'Smoke source changed during execution.'}
@{pass=$true;manifest=$Manifest;source_sha256=$sourceHash;runner_sha256=$runnerHash;
    executable_sha256=(Get-FileHash -LiteralPath "$out/provider.exe" -Algorithm SHA256).Hash;
    scope='Own hidden production HWND + real bridge + own-subtree MTA UIA client; no shown window/focus/input/clipboard/AT qualification.'
}|ConvertTo-Json -Depth 5|Set-Content -LiteralPath $resultPath
Write-Output 'T198_HIDDEN_PROVIDER_PASS'
