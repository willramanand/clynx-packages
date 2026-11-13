# Package an existing optimized, checked frozen build; never builds or installs.
param(
    [Parameter(Mandatory=$true)][string]$Wave,
    [Parameter(Mandatory=$true)][string]$Name,
    [switch]$InternalTestOnly
)
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot -Parent
. "$PSScriptRoot/lib/verification-wave.ps1"
if($Name -notmatch '^[A-Za-z0-9][A-Za-z0-9_-]{0,63}$' -or $Name -match '^(?i:CON|PRN|AUX|NUL|COM[1-9]|LPT[1-9])$'){throw 'Package name must be a safe simple name.'}
$noticeGaps=@('Complete upstream and transitive notices for the pinned prebuilt wgpu-native binary are not recorded locally; retained project dependency notices are included but do not establish redistribution compliance.')
if(!$InternalTestOnly){throw 'Redistributable packaging is blocked by incomplete pinned wgpu binary notices. Use -InternalTestOnly solely for a local candidate staging/zip smoke.'}
$waveState=Get-VerificationWave $root $Wave
if(!$waveState){throw 'A frozen -Wave manifest is required.'}
$output=Get-VerificationOutput $root $waveState 'windows-prototype' 'checked' ''
$buildPath=Resolve-VerificationWorkspacePath $root "$output/build-inputs.json" -MustExist
$buildHash=(Get-FileHash -LiteralPath $buildPath -Algorithm SHA256).Hash.ToLowerInvariant()
$build=Get-Content -LiteralPath $buildPath -Raw | ConvertFrom-Json
if($build.optimization -ne '-O1' -or $build.safety -ne '--safe=yes' -or $build.kit_sources -ne $false -or [bool]$build.profile){throw 'Packaging requires an optimized checked core-only prototype.'}
$seen=[Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
foreach($record in $build.sources){
    if(!$seen.Add($record.path)){throw "Duplicate build source: $($record.path)"}
    $input=Resolve-VerificationInput $root $waveState $record.path
    if($record.sha256 -notmatch '^[0-9a-f]{64}$' -or (Get-FileHash -LiteralPath $input -Algorithm SHA256).Hash.ToLowerInvariant() -ne $record.sha256){throw "Build source does not match frozen wave: $($record.path)"}
}
if($seen.Count -eq 0){throw 'Build source records are required.'}
$exe=Resolve-VerificationWorkspacePath $root "$output/gpui-c3-prototype.exe" -MustExist
if($build.binary_sha256 -notmatch '^[0-9a-f]{64}$' -or (Get-FileHash -LiteralPath $exe -Algorithm SHA256).Hash.ToLowerInvariant() -ne $build.binary_sha256){throw 'Prototype binary hash does not match build-inputs.json.'}
$runtime=@('wgpu_native.dll','gpui_c3_layout.dll','gpui_c3_path.dll','gpui_c3_svg.dll','gpui_c3_text.dll','gpui_c3_image.dll','gpui_c3_accessibility.dll')
$binaries=@($exe)+@(foreach($dll in $runtime){Resolve-VerificationWorkspacePath $root "$output/$dll" -MustExist})
$destination=Resolve-VerificationWorkspacePath $root "build/packages/$Name"
$zip=Resolve-VerificationWorkspacePath $root "build/packages/$Name.zip"
if((Test-Path -LiteralPath $destination) -or (Test-Path -LiteralPath $zip) -or (Test-Path -LiteralPath "$zip.sha256")){throw 'Package output already exists; choose a fresh name.'}
$dumpbin=Get-ChildItem 'C:/Program Files/Microsoft Visual Studio/*/*/VC/Tools/MSVC/*/bin/Hostx64/x64/dumpbin.exe' -File | Sort-Object FullName -Descending | Select-Object -First 1
if(!$dumpbin){throw 'Packaging requires the existing MSVC x64 dumpbin for import inventory.'}
$imports=[ordered]@{}
$binaryHashes=@{}
$osNames=@('kernel32.dll','ntdll.dll','user32.dll','gdi32.dll','dwrite.dll','imm32.dll','ole32.dll','oleaut32.dll','combase.dll','shell32.dll','comctl32.dll','dbghelp.dll','shcore.dll','runtimeobject.dll','windowscodecs.dll','uuid.dll','uiautomationcore.dll','bcryptprimitives.dll','setupapi.dll','opengl32.dll','advapi32.dll','ws2_32.dll','bcrypt.dll','dxgi.dll','d3d12.dll','d3d11.dll')
foreach($binary in $binaries){
    $binaryHashes[$binary]=(Get-FileHash -LiteralPath $binary -Algorithm SHA256).Hash.ToLowerInvariant()
    $lines=@(& $dumpbin.FullName /NOLOGO /DEPENDENTS $binary 2>&1)
    if($LASTEXITCODE){throw "Cannot inspect imports: $binary"}
    $dependencies=@($lines | ForEach-Object {if("$_" -match '^\s+([A-Za-z0-9_.-]+\.dll)\s*$'){$Matches[1].ToLowerInvariant()}} | Sort-Object -Unique)
    if(!$dependencies.Count){throw "No PE imports found: $binary"}
    foreach($dll in $dependencies){
        if($dll -notin $runtime -and $dll -notin $osNames -and $dll -notmatch '^(api-ms-win-|ext-ms-win-)[a-z0-9-]+\.dll$' -and $dll -notin @('vcruntime140.dll','vcruntime140_1.dll','msvcp140.dll','ucrtbase.dll')){throw "Undeclared native dependency $dll in $binary"}
    }
    $imports[[IO.Path]::GetFileName($binary)]=$dependencies
}
# Only retained notices/provenance are copied, never native source or caches.
# Native records with explicit notice hashes must still match retained bytes.
foreach($metadata in @('native/svg/pin.json','native/text/pin.json','native/image/pin.json','third_party/accessibility/provenance.json')){
    $path=if($waveState.Files.ContainsKey($metadata)){$waveState.Files[$metadata]}else{Resolve-VerificationWorkspacePath $root $metadata -MustExist}
    $data=Get-Content -LiteralPath $path -Raw | ConvertFrom-Json
    foreach($package in @($data.compiled_registry_packages)+@($data.packages)){
        foreach($notice in $package.notices){
            $file=Resolve-VerificationWorkspacePath $root $notice.path -MustExist
            if(!$notice.path.StartsWith('third_party/') -or $notice.sha256 -notmatch '^[0-9a-f]{64}$' -or (Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash.ToLowerInvariant() -ne $notice.sha256){throw "Pinned notice hash mismatch: $($notice.path)"}
        }
    }
}
$copies=[ordered]@{}
foreach($binary in $binaries){$copies[[IO.Path]::GetFileName($binary)]=$binary}
$copies['evidence/build-inputs.json']=$buildPath
$copies['evidence/wave-manifest.json']=Resolve-VerificationWorkspacePath $root $Wave -MustExist
$copies['evidence/dependencies.json']=Resolve-VerificationWorkspacePath $root 'dependencies.json' -MustExist
foreach($kernel in @('layout','path','svg','text','image','accessibility')){
    foreach($file in @('pin.json','Cargo.lock','Cargo.toml')){
        $relative="native/$kernel/$file"
        $source=if($waveState.Files.ContainsKey($relative)){$waveState.Files[$relative]}else{Resolve-VerificationWorkspacePath $root $relative -MustExist}
        $copies["evidence/$relative"]=$source
    }
}
$notices=Resolve-VerificationWorkspacePath $root 'third_party'
foreach($file in Get-ChildItem -LiteralPath $notices -File -Recurse){
    if($file.Name -match '^(?i:LICENSE|COPYING|COPYRIGHT|UNLICENSE|NOTICE)' -or $file.Extension -in @('.md','.json')){
        $relative=Get-VerificationRelativePath $root $file.FullName
        $copies["notices/$relative"]=Resolve-VerificationWorkspacePath $root $relative -MustExist
    }
}
$copyRecords=@(foreach($key in $copies.Keys){
    $hash=(Get-FileHash -LiteralPath $copies[$key] -Algorithm SHA256).Hash.ToLowerInvariant()
    if($binaryHashes.ContainsKey($copies[$key]) -and $binaryHashes[$copies[$key]] -ne $hash){throw "Binary changed during import inspection: $key"}
    if($key -eq 'gpui-c3-prototype.exe' -and $hash -ne $build.binary_sha256){throw 'Prototype binary changed during package preparation.'}
    if($key -eq 'evidence/build-inputs.json' -and $hash -ne $buildHash){throw 'Build input record changed during package preparation.'}
    [ordered]@{path=$key;sha256=$hash}
})
New-Item -ItemType Directory -Path (Split-Path $destination -Parent) -Force | Out-Null
New-Item -ItemType Directory -Path $destination -ErrorAction Stop | Out-Null
foreach($record in $copyRecords){
    $target=Resolve-VerificationWorkspacePath $root "$destination/$($record.path)"
    New-Item -ItemType Directory -Path (Split-Path $target -Parent) -Force | Out-Null
    [IO.File]::Copy($copies[$record.path],$target,$false)
    if((Get-FileHash -LiteralPath $target -Algorithm SHA256).Hash.ToLowerInvariant() -ne $record.sha256){throw "Input changed while packaging: $($record.path); incomplete folder retained."}
}
$readme=@'
GPUI C3 Windows core prototype candidate - INTERNAL TEST ONLY

Do not redistribute: complete pinned prebuilt wgpu-native binary/transitive
notices have not been recorded. Included notices do not close this gap.

Run gpui-c3-prototype.exe from this directory; --headless runs window-free checks.
No compiler, SDK, Cargo, development cache or network setup is needed at startup.

Prerequisites: Windows 10/11 x64 with Windows UCRT/system APIs and a compatible
Microsoft Visual C++ v14 x64 runtime (VCRUNTIME140, and any imports recorded in
package-manifest.json). These Microsoft runtime/OS files are NOT bundled or
installed by this package. A supported D3D12 or Vulkan driver is required for GPU
presentation; Vulkan additionally requires its installed loader. The wgpu backend
can dynamically load driver/compiler libraries that PE import tables do not list.
DXC/dxcompiler/dxil are not bundled; backend/compiler availability on a clean host
has not been qualified. Do not copy Windows system DLLs into this folder.

The staged headless smoke checks local startup/model behavior only. It does not
qualify GPU startup, Windows versions, visible UI, IME, accessibility, performance,
clean-host dependency closure, redistribution licensing or release readiness.
Retained third-party attribution is in notices/; dependency identities and build
source hashes are in evidence/. Native DLL hashes are packaging-time observations,
not build-time attestations. The source freeze excludes OS/compiler/SDK/caches;
text-kernel metadata may be external to older captured waves.
'@
[IO.File]::WriteAllText("$destination/README.txt",$readme,[Text.UTF8Encoding]::new($false))
$start=[Diagnostics.ProcessStartInfo]::new("$destination/gpui-c3-prototype.exe")
$start.WorkingDirectory=$destination
$start.UseShellExecute=$false
$start.CreateNoWindow=$true
$start.RedirectStandardOutput=$true
$start.RedirectStandardError=$true
$start.ArgumentList.Add('--headless')
$start.Environment['PATH']="$env:SystemRoot/System32;$env:SystemRoot"
$process=[Diagnostics.Process]::Start($start)
$stdout=$process.StandardOutput.ReadToEndAsync()
$stderr=$process.StandardError.ReadToEndAsync()
if(!$process.WaitForExit(30000)){$process.Kill($true);throw 'Staged headless smoke timed out; incomplete folder retained.'}
$log=$stdout.GetAwaiter().GetResult()+$stderr.GetAwaiter().GetResult()
[IO.File]::WriteAllText("$destination/evidence/headless-smoke.txt",$log,[Text.UTF8Encoding]::new($false))
if($process.ExitCode -ne 0){throw "Staged headless smoke failed ($($process.ExitCode)); incomplete folder retained."}
$files=@(foreach($file in Get-ChildItem -LiteralPath $destination -File -Recurse | Sort-Object FullName){[ordered]@{path=(Get-VerificationRelativePath $destination $file.FullName);bytes=$file.Length;sha256=(Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash.ToLowerInvariant()}})
$manifest=[ordered]@{schema=1;name=$Name;internal_test_only=$true;redistribution_blockers=$noticeGaps;wave=$waveState.Data.name;original_git_head=$waveState.Data.original_git_head;binary_sha256=$build.binary_sha256;safety=$build.safety;optimization=$build.optimization;runtime_files=$runtime;imports=$imports;headless_smoke=[ordered]@{exit_code=0;working_directory='package root';path='Windows system directories only';timeout_seconds=30};files=$files;scope='Candidate packaging plus local staged headless smoke; no clean-host, GPU, performance or release qualification.'}
[IO.File]::WriteAllText("$destination/package-manifest.json",($manifest|ConvertTo-Json -Depth 30),[Text.UTF8Encoding]::new($false))
[IO.Compression.ZipFile]::CreateFromDirectory($destination,$zip,[IO.Compression.CompressionLevel]::Optimal,$false)
$zipHash=(Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash.ToLowerInvariant()
[IO.File]::WriteAllText("$zip.sha256","$zipHash  $Name.zip`n",[Text.UTF8Encoding]::new($false))
Write-Host "Packaged $destination and $zip; staged headless exit=0. Qualification limits: README.txt."
