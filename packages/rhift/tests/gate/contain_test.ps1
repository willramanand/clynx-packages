# H.2c gate containment tests: tools/lib/contain.ps1 (the functions tools/check.ps1 runs) against temp repo roots.
# Each case: a fresh temp root with the real project.json (optionally edited) and a build/ tree; the function under
# test must throw with the expected message (or pass, for the positive controls). Fixtures live only under the
# system temp dir, never the repo's build/. Prints "contain_test: N checks, F failed"; exit = F (gate floor on N).
$ErrorActionPreference = 'Stop'
$repo = (Resolve-Path "$PSScriptRoot/../..").Path
$base = Join-Path ([System.IO.Path]::GetTempPath()) "rhift-contain-$PID-$([guid]::NewGuid().ToString('N').Substring(0, 8))"
$script:checks = 0; $script:failed = 0
$realProject = Get-Content -LiteralPath "$repo/project.json" -Raw
$script:n = 0

function New-Root([scriptblock]$edit = $null) {
    $script:n++
    $r = "$base/r$script:n"
    New-Item -ItemType Directory -Force -Path "$r/build" | Out-Null
    $p = $realProject | ConvertFrom-Json
    if ($edit) { & $edit $p }
    Set-Content -LiteralPath "$r/project.json" -Value ($p | ConvertTo-Json -Depth 20) -Encoding utf8NoBOM
    $r
}
function Check([string]$name, [scriptblock]$body, [string]$wantThrow) {
    $script:checks++
    try {
        & $body | Out-Null
        if ($wantThrow) { $script:failed++; Write-Host "contain_test FAIL ${name}: no error, want /$wantThrow/" }
    } catch {
        $msg = $_.Exception.Message
        if (!$wantThrow) { $script:failed++; Write-Host "contain_test FAIL ${name}: unexpected error: $msg" }
        elseif ($msg -notmatch $wantThrow) { $script:failed++; Write-Host "contain_test FAIL ${name}: error '$msg', want /$wantThrow/" }
    }
}
function Junction([string]$link, [string]$target) {
    New-Item -ItemType Directory -Force -Path $target | Out-Null
    New-Item -ItemType Junction -Path $link -Target $target | Out-Null
}

New-Item -ItemType Directory -Force -Path $base | Out-Null
try {
    . "$repo/tools/lib/contain.ps1"

    # Positive control: the real project.json resolves, every output under build/.
    $root = New-Root
    Check 'real project.json' {
        $a = Get-Artifacts
        $b = [System.IO.Path]::GetFullPath("$root/build") + [System.IO.Path]::DirectorySeparatorChar
        foreach ($f in @($a.Lib, $a.Dll, $a.ImpLib, $a.NostdExe, $a.PanicExe, $a.NostdLib)) {
            if (![System.IO.Path]::GetFullPath($f).StartsWith($b, [StringComparison]::OrdinalIgnoreCase)) { throw "$f not under $b" }
        }
    } ''
    Check 'no build/ dir' { Remove-Item -LiteralPath "$root/build" -Recurse -Force; Assert-NoReparse } ''

    # project.json allowlist + containment.
    $root = New-Root { param($p) $p | Add-Member -NotePropertyName 'build-dir' -NotePropertyValue 'elsewhere' }
    Check 'unknown top-level key' { Get-Artifacts } 'not allowlisted'
    $root = New-Root { param($p) $p.targets.rhift | Add-Member -NotePropertyName 'extension' -NotePropertyValue '.x' }
    Check 'unknown target key' { Get-Artifacts } 'not allowlisted'
    $root = New-Root { param($p) $p.targets.rhift | Add-Member -NotePropertyName 'output' -NotePropertyValue '../outside' -Force }
    Check 'target output outside build/' { Get-Artifacts } 'outside build/'
    $root = New-Root { param($p) $p.output = 'C:/Windows/Temp/rhift' }
    Check 'rooted global output' { Get-Artifacts } 'outside build/'
    $root = New-Root { param($p) $p.output = 'build/../src' }
    Check 'global output escaping via ..' { Get-Artifacts } 'outside build/'
    $root = New-Root { param($p) $p.targets.nostd | Add-Member -NotePropertyName 'link-args' -NotePropertyValue @('/MAP:C:/x.map') -Force }
    Check 'link-args on a non-DLL target' { Get-Artifacts } 'link-args: refused'
    $root = New-Root { param($p) $p.targets.'rhift-dll'.'link-args' = @('/IMPLIB:../x.lib') }
    Check 'implib outside build/' { Get-Artifacts } 'IMPLIB'
    $root = New-Root { param($p) $p.targets.'rhift-dll'.'link-args' = @('/IMPLIB:build/x.lib', '/PDB:C:/x.pdb') }
    Check 'extra DLL link arg' { Get-Artifacts } 'IMPLIB'
    $root = New-Root { param($p) $p.sources = @('../stdx/**') }
    Check 'source outside the repo' { Get-Artifacts } 'not a repo input path'
    $root = New-Root { param($p) $p.targets.rhift | Add-Member -NotePropertyName 'name' -NotePropertyValue '..\evil' -Force }
    Check 'target name with a path' { Get-Artifacts } 'not a plain file name'
    $root = New-Root { param($p) $p.targets.rhift.type = 'executable' }
    Check 'target type changed' { Get-Artifacts } "type 'executable'"
    $root = New-Root { param($p) $p.targets.PSObject.Properties.Remove('nostd-lib') }
    Check 'target missing' { Get-Artifacts } 'want exactly'
    $root = New-Root { param($p) $p | Add-Member -NotePropertyName 'panicfn' -NotePropertyValue 'x; rm' -Force }
    Check 'panicfn not an identifier' { Get-Artifacts } 'panicfn'

    # Build tree: no reparse point anywhere below build/ (a junction would turn the clean into deletes outside).
    $root = New-Root
    Junction "$root/build/gate" "$base/outside$script:n"
    Check 'junction under build/' { Get-Artifacts } 'reparse point'
    $root = New-Root
    New-Item -ItemType Directory -Force -Path "$root/build/a/b" | Out-Null
    Junction "$root/build/a/b/deep" "$base/outside$script:n"
    Check 'nested junction under build/' { Assert-NoReparse } 'reparse point'
    $root = New-Root
    Remove-Item -LiteralPath "$root/build" -Force
    Junction "$root/build" "$base/outside$script:n"
    Check 'build/ itself a junction' { Assert-NoReparse } 'reparse point'

    # Fresh-artifact check.
    $root = New-Root
    $f = "$root/build/x.lib"
    $start = [DateTime]::UtcNow
    Check 'artifact missing' { Assert-Fresh @($f) $start } 'did not produce'
    Set-Content -LiteralPath $f -Value 'x'
    (Get-Item -LiteralPath $f).LastWriteTimeUtc = $start.AddMinutes(-5)
    Check 'artifact predates the build' { Assert-Fresh @($f) $start } 'predates'
    (Get-Item -LiteralPath $f).LastWriteTimeUtc = [DateTime]::UtcNow
    Check 'artifact written now' { Assert-Fresh @($f) $start } ''
} finally {
    # Junctions first (delete the link, never its target), then the tree; all of it is under the temp dir.
    Get-ChildItem -LiteralPath $base -Recurse -Force -Attributes ReparsePoint -ErrorAction SilentlyContinue |
        Sort-Object { $_.FullName.Length } -Descending | ForEach-Object { [System.IO.Directory]::Delete($_.FullName) }
    Remove-Item -LiteralPath $base -Recurse -Force -ErrorAction SilentlyContinue
}
Write-Host "contain_test: $script:checks checks, $script:failed failed"
exit $script:failed
