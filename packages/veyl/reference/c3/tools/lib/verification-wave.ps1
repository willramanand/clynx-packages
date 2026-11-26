# Frozen project inputs only. OS, compiler, SDK and pinned dependency caches
# remain those of the original workspace; this is not a hermetic build system.

# Layer-boundary gate (E-L): live focused entries run it once per invocation;
# freeze-check-wave runs it on the workspace and on the captured inputs, then
# stamps the manifest, so frozen suites never rescan a live tree that no longer
# matches the snapshot. Python helpers load lazily: wave callers that never
# gate (and their fixtures) do not depend on tools/lib/python.ps1.
function Invoke-LayerBoundaryCheck($Root) {
    if (!(Get-Command Get-ProjectPython -CommandType Function -ErrorAction SilentlyContinue)) { . (Join-Path $PSScriptRoot 'python.ps1') }
    $python=Get-ProjectPython
    $checker=Join-Path (Split-Path $PSScriptRoot -Parent) 'check-layers.py'
    & $python -I $checker --root ([IO.Path]::GetFullPath($Root)) | Out-Host
    if ($LASTEXITCODE) { throw "Layer-boundary check failed (engine/framework/host), exit $LASTEXITCODE; violations above." }
}
function Resolve-VerificationWorkspacePath($Root, [string]$Path, [switch]$MustExist) {
    $workspace=[IO.Path]::GetFullPath($Root).TrimEnd([IO.Path]::DirectorySeparatorChar,[IO.Path]::AltDirectorySeparatorChar)
    $resolved=[IO.Path]::GetFullPath($(if ([IO.Path]::IsPathRooted($Path)) { $Path } else { Join-Path $workspace $Path }))
    $prefix=$workspace+[IO.Path]::DirectorySeparatorChar
    if ($resolved -ne $workspace -and !$resolved.StartsWith($prefix,[StringComparison]::OrdinalIgnoreCase)) { throw "Verification path escapes workspace: $Path" }
    $ancestor=$resolved
    while ($ancestor -and $ancestor.Length -ge $workspace.Length) {
        # Native attribute reads keep the same per-call ancestor checks without
        # repeatedly constructing PowerShell filesystem objects for every input.
        # Do not cache ancestors: a later call must notice a newly created link.
        try { $attributes=[IO.File]::GetAttributes($ancestor) }
        catch [IO.FileNotFoundException] { $attributes=0 }
        catch [IO.DirectoryNotFoundException] { $attributes=0 }
        if ($attributes -band [IO.FileAttributes]::ReparsePoint) { throw "Verification paths cannot traverse a link: $ancestor" }
        if ($ancestor -eq $workspace) { break }
        $ancestor=[IO.Path]::GetDirectoryName($ancestor)
    }
    if ($MustExist -and ![IO.File]::Exists($resolved)) { throw "Missing verification input: $Path" }
    return $resolved
}

function Get-VerificationRelativePath($Root, [string]$Path) {
    $full=Resolve-VerificationWorkspacePath $Root $Path
    return [IO.Path]::GetRelativePath([IO.Path]::GetFullPath($Root),$full).Replace('\','/')
}

function Get-VerificationMembershipHash($Runtime, $Portable, $Auxiliary, $Native) {
    $membership=[ordered]@{runtime=$Runtime; portable=$Portable; auxiliary_c3=@($Auxiliary); native_inputs=@($Native)}
    $bytes=[Text.Encoding]::UTF8.GetBytes(($membership | ConvertTo-Json -Compress -Depth 40))
    $hash=[Security.Cryptography.SHA256]::Create()
    try { return [Convert]::ToHexString($hash.ComputeHash($bytes)).ToLowerInvariant() } finally { $hash.Dispose() }
}

# Single exclusion for every wave input-discovery path: layer-check fixtures
# (tests/tools/layers) are never compiled, reference absent files on purpose,
# and check-layers.py skips the same tree. Takes a workspace-relative path.
function Test-VerificationExcludedInput([string]$Relative) {
    return ($Relative.Replace('\','/') -match '^tests/tools/layers(/|$)')
}

function Get-VerificationDirectorySources($Root, $Directories, [string]$Filter='*.c3') {
    foreach ($directory in $Directories) {
        $path=Resolve-VerificationWorkspacePath $Root $directory
        if (!(Test-Path -LiteralPath $path -PathType Container)) { throw "Missing verification source directory: $directory" }
        Get-ChildItem -LiteralPath $path -Filter $Filter -File -Recurse | Sort-Object FullName | ForEach-Object { Get-VerificationRelativePath $Root $_.FullName } |
            Where-Object { !(Test-VerificationExcludedInput $_) }
    }
}

function Get-VerificationWave($Root, [string]$Manifest) {
    if (!$Manifest) { return $null }
    $manifestPath=Resolve-VerificationWorkspacePath $Root $Manifest -MustExist
    $waveRoot=Split-Path $manifestPath -Parent
    $relativeRoot=Get-VerificationRelativePath $Root $waveRoot
    if ($relativeRoot -notmatch '^build/verification-waves/[A-Za-z0-9][A-Za-z0-9_-]{0,63}$' -or [IO.Path]::GetFileName($manifestPath) -ne 'manifest.json') { throw 'Wave manifest must be inside build/verification-waves/<name>/manifest.json' }
    $data=Get-Content -LiteralPath $manifestPath -Raw | ConvertFrom-Json
    if ($data.schema -ne 1 -or $data.name -ne [IO.Path]::GetFileName($waveRoot) -or $data.original_git_head -notmatch '^[0-9a-f]{40}$') { throw 'Invalid verification-wave manifest identity/schema' }
    if ($data.layer_check -ne 'passed') { throw 'Verification wave has no passed layer-boundary gate (frozen before E-L2?); freeze a new wave' }
    if ($data.membership_sha256 -ne (Get-VerificationMembershipHash $data.runtime $data.portable $data.auxiliary_c3 $data.native_inputs)) { throw 'Verification-wave source membership hash drift' }
    $files=@{}
    foreach ($file in $data.files) {
        if ($files.ContainsKey($file.path)) { throw "Duplicate wave input: $($file.path)" }
        $original=Get-VerificationRelativePath $Root $file.path
        if ($original -ne $file.path -or $file.snapshot -ne ('inputs/'+$original)) { throw "Invalid wave snapshot path: $($file.path)" }
        $snapshot=Resolve-VerificationWorkspacePath $Root (Join-Path $waveRoot $file.snapshot) -MustExist
        $snapshotRelative=Get-VerificationRelativePath $waveRoot $snapshot
        if (!$snapshotRelative.StartsWith('inputs/')) { throw "Wave snapshot escapes inputs: $($file.path)" }
        if ($file.sha256 -notmatch '^[0-9a-f]{64}$' -or (Get-FileHash -Algorithm SHA256 -LiteralPath $snapshot).Hash.ToLowerInvariant() -ne $file.sha256) { throw "Verification-wave snapshot hash drift: $($file.path)" }
        $files[$file.path]=$snapshot
    }
    if ($data.config_path -ne 'config/targets.json' -or !$files.ContainsKey($data.config_path)) { throw 'Wave is missing frozen config/targets.json' }
    return @{ Root=$waveRoot; InputRoot=(Join-Path $waveRoot 'inputs'); Data=$data; Files=$files; Config=(Get-Content -LiteralPath $files[$data.config_path] -Raw | ConvertFrom-Json) }
}

function Resolve-VerificationInput($Root, $Wave, [string]$Path, [switch]$Relative) {
    if (!$Wave) { return Join-Path $Root $Path }
    if (!$Wave.Files.ContainsKey($Path)) { throw "Input was not captured in verification wave: $Path" }
    if ($Relative) { return $Path }
    return $Wave.Files[$Path]
}

function Get-VerificationSources($Root, $Wave, [string]$Kind, [string]$Target='windows-x64', [switch]$Relative) {
    if (!$Wave) { throw 'Frozen source lists require a loaded wave' }
    $paths=@(switch ($Kind) {
        'runtime' { if (!$Wave.Data.runtime.PSObject.Properties[$Target]) { throw "Wave has no runtime target $Target" }; $Wave.Data.runtime.$Target.sources; break }
        'runtime-tests' { if (!$Wave.Data.runtime.PSObject.Properties[$Target]) { throw "Wave has no runtime target $Target" }; $Wave.Data.runtime.$Target.tests; break }
        'portable' { $Wave.Data.portable.sources; break }
        default { throw "Unknown frozen source list: $Kind" }
    })
    foreach ($path in $paths) { Resolve-VerificationInput $Root $Wave $path -Relative:$Relative }
}

function Get-VerificationOutput($Root, $Wave, [string]$Suite, [string]$Mode, [string]$LiveRelative) {
    if (!$Wave) { return Join-Path $Root $LiveRelative }
    if ($Suite -notmatch '^[A-Za-z0-9][A-Za-z0-9_-]*$' -or $Mode -notin @('checked','unchecked')) { throw 'Invalid verification suite/safety output name' }
    return Resolve-VerificationWorkspacePath $Root (Join-Path $Wave.Root "results/$Suite/$Mode")
}

function Get-VerificationBackend($Root, $Wave, $Backend) {
    if (!$Wave) { return $Backend }
    $copy=$Backend | ConvertTo-Json -Depth 30 | ConvertFrom-Json
    $copy.nativeSources=@(foreach ($path in $Backend.nativeSources) { Get-VerificationRelativePath $Root (Resolve-VerificationInput $Root $Wave $path) })
    $copy.verificationSources=@(foreach ($path in $Backend.verificationSources) { Get-VerificationRelativePath $Root (Resolve-VerificationInput $Root $Wave $path) })
    return $copy
}
