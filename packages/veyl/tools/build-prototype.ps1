param([switch]$Unchecked,[switch]$DebugBuild,[string]$Wave,[switch]$Profile)
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot -Parent
. "$PSScriptRoot/lib/project.ps1"
. "$PSScriptRoot/lib/verification-wave.ps1"
. "$PSScriptRoot/build/windows.ps1"
$waveState=Get-VerificationWave $root $Wave
$inputRoot=if($waveState){$waveState.InputRoot}else{$root}
$config=if($waveState){$waveState.Config}else{Get-Content "$root/config/targets.json" -Raw | ConvertFrom-Json}
$backend=$config.targets.'windows-x64'
$mode=if($Unchecked){'unchecked'}else{'checked'}
$output=Get-VerificationOutput $root $waveState 'windows-prototype' $mode 'build/windows-prototype'
New-Item -ItemType Directory -Path $output -Force | Out-Null
function Get-PrototypeNativeInputs([string]$WorkspaceRoot,$NativeSources) {
    $workspace=[IO.Path]::GetFullPath($WorkspaceRoot).TrimEnd([IO.Path]::DirectorySeparatorChar,[IO.Path]::AltDirectorySeparatorChar)
    $prefix=$workspace+[IO.Path]::DirectorySeparatorChar
    $seen=[Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    $pending=[Collections.Generic.Queue[string]]::new()
    foreach($relative in $NativeSources) {
        $absolute=[IO.Path]::GetFullPath((Join-Path $workspace $relative))
        if(!$absolute.StartsWith($prefix,[StringComparison]::OrdinalIgnoreCase)){throw "Native input escapes project: $relative"}
        if($seen.Add($absolute)){$pending.Enqueue($absolute)}
    }
    while($pending.Count) {
        $absolute=$pending.Dequeue()
        if(!(Test-Path -LiteralPath $absolute -PathType Leaf)){throw "Missing native input: $absolute"}
        $content=Get-Content -LiteralPath $absolute -Raw
        foreach($include in [regex]::Matches($content,'(?m)^\s*#\s*include\s*"([^"\r\n]+)"')) {
            $header=[IO.Path]::GetFullPath((Join-Path (Split-Path $absolute -Parent) $include.Groups[1].Value))
            # SDK/include-search-path inputs remain external. Project-relative
            # quoted headers are followed transitively, including nested .h files.
            if($header.StartsWith($prefix,[StringComparison]::OrdinalIgnoreCase) -and (Test-Path -LiteralPath $header -PathType Leaf)) {
                if($seen.Add($header)){$pending.Enqueue($header)}
            }
        }
    }
    foreach($absolute in $seen | Sort-Object){[IO.Path]::GetRelativePath($workspace,$absolute).Replace('\','/')}
}
$examples=@('examples/windows-prototype/notes.c3','examples/windows-prototype/model.c3','examples/windows-prototype/screens.c3','examples/windows-prototype/app.c3','examples/windows-prototype/services.c3','examples/windows-prototype/motion.c3','examples/windows-prototype/native_modal.c3','examples/windows-prototype/main.c3')
$sources=if($waveState){@(Get-VerificationSources $root $waveState 'runtime' -Relative)}else{
    @(Get-ProjectSources $root $config $backend | ForEach-Object { [IO.Path]::GetRelativePath($root,$_).Replace('\','/') })
}
$sources=@($sources | Where-Object { !$_.StartsWith('src/kit/') })
$sources+=$examples
$safety=if($Unchecked){'--safe=no'}else{'--safe=yes'}
$optimization=if($DebugBuild){'-O0'}else{'-O1'}
# -Profile enables stdx::time::profile @zone timing (feature STDX_PROFILE).
$profileFlags=if($Profile){@('-D','STDX_PROFILE')}else{@()}
$records=@(foreach($path in $sources){@{path=$path;sha256=(Get-FileHash (Resolve-VerificationInput $root $waveState $path) -Algorithm SHA256).Hash.ToLowerInvariant()}})
$records+=@{path='examples/windows-prototype/assets/sample-pack.txt';sha256=(Get-FileHash "$inputRoot/examples/windows-prototype/assets/sample-pack.txt" -Algorithm SHA256).Hash.ToLowerInvariant()}
$records+=@{path='examples/windows-prototype/assets/preview.gif';sha256=(Get-FileHash "$inputRoot/examples/windows-prototype/assets/preview.gif" -Algorithm SHA256).Hash.ToLowerInvariant()}
$imageInputs=@('native/image/Cargo.toml','native/image/Cargo.lock','native/image/pin.json')+@(Get-ChildItem "$inputRoot/native/image/src","$inputRoot/native/image/tests" -File -Recurse | ForEach-Object {[IO.Path]::GetRelativePath($inputRoot,$_.FullName).Replace('\','/')})
$records+=@(foreach($path in $imageInputs){@{path=$path;sha256=(Get-FileHash (Resolve-VerificationInput $root $waveState $path) -Algorithm SHA256).Hash.ToLowerInvariant()}})
$manifest='examples/windows-prototype/prototype.manifest'
$records+=@{path=$manifest;sha256=(Get-FileHash (Resolve-VerificationInput $root $waveState $manifest) -Algorithm SHA256).Hash.ToLowerInvariant()}
$nativeInputs=@(Get-PrototypeNativeInputs $inputRoot $backend.nativeSources)
$records+=@(foreach($path in $nativeInputs){@{path=$path;sha256=(Get-FileHash (Resolve-VerificationInput $root $waveState $path) -Algorithm SHA256).Hash.ToLowerInvariant()}})
# Capture both languages before invoking the native builder; the final check
# rejects changes occurring during either native or C3 compilation.
$nativeDeps=Build-WindowsNative $root $output $backend $false $false $inputRoot
$manifestTool='C:/Program Files (x86)/Windows Kits/10/bin/10.0.26100.0/x64/mt.exe'
if(!(Test-Path -LiteralPath $manifestTool)){throw 'Pinned Windows SDK x64 manifest tool is required.'}
$priorPath=$env:PATH
$env:PATH=(Split-Path $manifestTool -Parent)+[IO.Path]::PathSeparator+$env:PATH
Push-Location -LiteralPath $inputRoot
try {
    & "$root/$($backend.compiler)" compile @(Get-C3InputArguments $sources) $optimization $safety @profileFlags @($nativeDeps.CompilerOptions) -z '/MANIFEST:EMBED' -z "/MANIFESTINPUT:$inputRoot/$manifest" -o "$output/gpui-c3-prototype" @($nativeDeps.Link)
    if($LASTEXITCODE){throw 'Windows prototype compilation failed.'}
    & $manifestTool '-nologo' "-inputresource:$output/gpui-c3-prototype.exe;#1" "-out:$output/embedded.manifest"
    if($LASTEXITCODE){throw 'Prototype embedded manifest extraction failed.'}
    $embedded=Get-Content -LiteralPath "$output/embedded.manifest" -Raw
    if($embedded -notmatch 'PerMonitorV2' -or $embedded -notmatch 'Microsoft.Windows.Common-Controls' -or $embedded -notmatch 'version="6.0.0.0"'){throw 'Prototype requires embedded PerMonitorV2 and CommonControls v6.'}
    foreach($record in $records){if((Get-FileHash "$inputRoot/$($record.path)" -Algorithm SHA256).Hash.ToLowerInvariant() -ne $record.sha256){throw "Prototype input changed during compilation; rebuild: $($record.path)"}}
    foreach($file in $nativeDeps.RuntimeFiles){Copy-Item -LiteralPath $file -Destination $output}
    [IO.File]::WriteAllText("$output/build-inputs.json",([ordered]@{sources=$records;examples=$examples;native_inputs=$nativeInputs;optimization=$optimization;safety=$safety;profile=[bool]$Profile;kit_sources=$false;scope='C3, app sample and Windows native source/header inputs; OS/compiler/SDK and pinned native dependency caches remain external.';binary_sha256=(Get-FileHash "$output/gpui-c3-prototype.exe" -Algorithm SHA256).Hash.ToLowerInvariant()}|ConvertTo-Json -Depth 10),[Text.UTF8Encoding]::new($false))
} finally {Pop-Location;$env:PATH=$priorPath}
Write-Host "Built $output/gpui-c3-prototype.exe. Use --headless for window-free checks."
