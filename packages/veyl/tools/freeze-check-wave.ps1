# Publish a named project-input snapshot. Existing wave names are never reused.
param([Parameter(Mandatory=$true)][string]$Name, [string]$WorkspaceRoot=(Split-Path $PSScriptRoot -Parent))
$ErrorActionPreference='Stop'
. "$PSScriptRoot/lib/verification-wave.ps1"
. "$PSScriptRoot/lib/project.ps1"
if ($Name -notmatch '^[A-Za-z0-9][A-Za-z0-9_-]{0,63}$' -or $Name -match '^(?i:CON|PRN|AUX|NUL|COM[1-9]|LPT[1-9])$') { throw 'Wave name must be a safe simple name (letters, digits, underscore or hyphen; maximum 64 characters)' }
$root=[IO.Path]::GetFullPath($WorkspaceRoot)
$destination=Resolve-VerificationWorkspacePath $root "build/verification-waves/$Name"
if (Test-Path -LiteralPath $destination) { throw "Verification wave already exists; choose a new name: $Name" }
# Gate before capture: a wave that breaks the engine/framework/host boundary is never published.
Invoke-LayerBoundaryCheck $root
$configPath=Resolve-VerificationWorkspacePath $root 'config/targets.json' -MustExist
$configHash=(Get-FileHash -Algorithm SHA256 -LiteralPath $configPath).Hash.ToLowerInvariant()
$config=Get-Content -LiteralPath $configPath -Raw | ConvertFrom-Json
$head=(& git -C $root rev-parse HEAD).Trim()
if ($LASTEXITCODE -or $head -notmatch '^[0-9a-f]{40}$') { throw 'A Git HEAD is required for a verification wave' }
$all=[Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
$all.Add('config/targets.json') | Out-Null
# Captured so the post-capture layer scan of inputs/ sees the same allowlist.
$all.Add('config/engine-public-modules.json') | Out-Null
$runtime=[ordered]@{}
foreach ($property in $config.targets.PSObject.Properties | Sort-Object Name) {
    $backend=$property.Value
    if (!$backend.implemented) { continue }
    $sources=@(Get-ProjectSources $root $config $backend | ForEach-Object { Get-VerificationRelativePath $root $_ })
    $tests=@(Get-VerificationDirectorySources $root (@($config.testDirectories)+@($backend.testDirectories)))
    $entry=Get-VerificationRelativePath $root $config.testEntry
    $runtime[$property.Name]=[ordered]@{ sources=$sources; tests=$tests; entry=$entry }
    foreach ($path in $sources+$tests+@($entry)+@($backend.nativeSources)+@($backend.verificationSources)) { $all.Add((Get-VerificationRelativePath $root $path)) | Out-Null }
}
$portable=@(Get-VerificationDirectorySources $root $config.portableCheckDirectories)
foreach ($path in $config.portableCheckFiles) { $portable+=Get-VerificationRelativePath $root $path }
$portable+=@(Get-VerificationDirectorySources $root @('tests/unit') | Where-Object { [IO.Path]::GetFileName($_) -ne 'runner.c3' })
foreach ($path in $portable) { $all.Add($path) | Out-Null }
# Layer-check fixtures (tests/tools/layers) are never compiled and embed
# deliberately missing/outside paths; check-layers.py excludes the same tree.
$auxiliary=@(Get-VerificationDirectorySources $root @('tests') | Where-Object { $_ -notmatch '^tests/tools/layers/' })
# Workbench probes compile application sources alongside the core. Capture those
# sources too, without adding example entry points to any runtime source list.
$prototype=Resolve-VerificationWorkspacePath $root 'examples/windows-prototype'
if (Test-Path -LiteralPath $prototype -PathType Container) {
    $auxiliary+=@(Get-VerificationDirectorySources $root @('examples/windows-prototype'))
    foreach ($file in Get-ChildItem -LiteralPath $prototype -Filter '*.manifest' -File) {
        $all.Add((Get-VerificationRelativePath $root $file.FullName)) | Out-Null
    }
    $assets=Resolve-VerificationWorkspacePath $root 'examples/windows-prototype/assets'
    if (Test-Path -LiteralPath $assets -PathType Container) {
        foreach ($file in Get-ChildItem -LiteralPath $assets -File -Recurse) {
            $all.Add((Get-VerificationRelativePath $root $file.FullName)) | Out-Null
        }
    }
}
$auxiliary=@($auxiliary | Sort-Object -Unique -CaseSensitive)
foreach ($path in $auxiliary) { $all.Add($path) | Out-Null }
$native=@(Get-ChildItem -LiteralPath (Join-Path $root 'tests') -File -Recurse | Where-Object Extension -in @('.c','.cpp','.h','.hpp') | Sort-Object FullName | ForEach-Object { Get-VerificationRelativePath $root $_.FullName })
# Keep mutable project kernels separate from external registry/toolchain caches.
# Capturing their source lets checks use a wave-specific Cargo target directory.
foreach ($kernel in @('path','layout','accessibility','image','svg')) {
    $directory=Resolve-VerificationWorkspacePath $root "native/$kernel"
    if (!(Test-Path -LiteralPath $directory -PathType Container)) { continue }
    foreach ($kernelInputName in @('Cargo.toml','Cargo.lock','pin.json','build.rs')) {
        $file=Join-Path $directory $kernelInputName
        if (Test-Path -LiteralPath $file -PathType Leaf) { $native+=Get-VerificationRelativePath $root $file }
    }
    foreach ($subdirectory in @('src','tests','include')) {
        $path=Join-Path $directory $subdirectory
        if (!(Test-Path -LiteralPath $path -PathType Container)) { continue }
        $native+=@(Get-ChildItem -LiteralPath $path -File -Recurse | Where-Object Extension -in @('.rs','.c','.cpp','.h','.hpp') | Sort-Object FullName | ForEach-Object { Get-VerificationRelativePath $root $_.FullName })
    }
    # Vendored [patch.crates-io] crates are build inputs: capture every file
    # (manifest, sources, notices, provenance) so captured builds stay offline.
    $vendor=Join-Path $directory 'vendor'
    if (Test-Path -LiteralPath $vendor -PathType Container) {
        $native+=@(Get-ChildItem -LiteralPath $vendor -File -Recurse -Force | Sort-Object FullName | ForEach-Object { Get-VerificationRelativePath $root $_.FullName })
    }
}
$native=@($native | Sort-Object -Unique -CaseSensitive)
foreach ($path in $native) { $all.Add($path) | Out-Null }
# Preserve relative $embed and quoted native #include inputs, including fixture
# fonts and renderer shaders. System/toolchain includes are deliberately external.
$pending=[Collections.Generic.Queue[string]]::new()
foreach ($path in @($all)) { $pending.Enqueue($path) }
while ($pending.Count) {
    $relative=$pending.Dequeue()
    $source=Resolve-VerificationWorkspacePath $root $relative -MustExist
    $extension=[IO.Path]::GetExtension($source)
    if ($extension -notin @('.c3','.c','.cpp','.h','.hpp')) { continue }
    $text=Get-Content -LiteralPath $source -Raw
    $pattern=if ($extension -eq '.c3') { '\$embed\s*\(\s*"([^"\r\n]+)"\s*\)' } else { '(?m)^\s*#\s*include\s*"([^"\r\n]+)"' }
    foreach ($match in [regex]::Matches($text,$pattern)) {
        $dependency=Get-VerificationRelativePath $root (Join-Path (Split-Path $source -Parent) $match.Groups[1].Value)
        if ($all.Add($dependency)) { $pending.Enqueue($dependency) }
    }
}
# Capture bytes before publication; a concurrent edit during copying is rejected.
$records=@(foreach ($relative in @($all) | Sort-Object -CaseSensitive) {
    $source=Resolve-VerificationWorkspacePath $root $relative -MustExist
    [ordered]@{ path=$relative; snapshot=('inputs/'+$relative); sha256=(Get-FileHash -Algorithm SHA256 -LiteralPath $source).Hash.ToLowerInvariant() }
})
if (($records | Where-Object path -eq 'config/targets.json').sha256 -ne $configHash) { throw 'Project config changed during verification freeze; no wave published' }
$parent=Resolve-VerificationWorkspacePath $root 'build/verification-waves'
New-Item -ItemType Directory -Path $parent -Force | Out-Null
New-Item -ItemType Directory -Path $destination -ErrorAction Stop | Out-Null
foreach ($record in $records) {
    $source=Resolve-VerificationWorkspacePath $root $record.path -MustExist
    $snapshot=Resolve-VerificationWorkspacePath $root (Join-Path $destination $record.snapshot)
    New-Item -ItemType Directory -Path (Split-Path $snapshot -Parent) -Force | Out-Null
    $bytes=[IO.File]::ReadAllBytes($source)
    $stream=[IO.File]::Open($snapshot,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
    try { $stream.Write($bytes,0,$bytes.Length) } finally { $stream.Dispose() }
    if ((Get-FileHash -Algorithm SHA256 -LiteralPath $snapshot).Hash.ToLowerInvariant() -ne $record.sha256) { throw "Input changed during verification freeze: $($record.path); incomplete wave kept unpublished" }
    [IO.File]::SetAttributes($snapshot,([IO.File]::GetAttributes($snapshot) -bor [IO.FileAttributes]::ReadOnly))
}
# Rescan the captured bytes: closes the window between the workspace gate and
# capture. inputs/ holds only selected sources, so this is a subset check; the
# workspace gate above covers framework/host trees the wave never captures.
Invoke-LayerBoundaryCheck (Join-Path $destination 'inputs')
$portableLists=[ordered]@{sources=$portable}
$manifest=[ordered]@{ schema=1; name=$Name; original_git_head=$head; layer_check='passed'; config_path='config/targets.json'; membership_sha256=(Get-VerificationMembershipHash $runtime $portableLists $auxiliary $native); runtime=$runtime; portable=$portableLists; auxiliary_c3=$auxiliary; native_inputs=$native; files=$records; scope='Project inputs, including available path/layout/accessibility kernel sources and locks; original workspace OS/toolchain/SDK and registry caches remain external. Selected builders use captured kernel sources when present; older waves retain their original external-kernel scope.' }
$pendingManifest=Join-Path $destination '.manifest-pending.json'
[IO.File]::WriteAllText($pendingManifest,($manifest | ConvertTo-Json -Depth 40)+"`n",[Text.UTF8Encoding]::new($false))
$manifestPath=Join-Path $destination 'manifest.json'
[IO.File]::Move($pendingManifest,$manifestPath)
[IO.File]::SetAttributes($manifestPath,([IO.File]::GetAttributes($manifestPath) -bor [IO.FileAttributes]::ReadOnly))
Write-Host "Frozen verification wave '$Name': $($records.Count) project inputs at $manifestPath"
