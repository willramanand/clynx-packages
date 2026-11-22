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
    # H.3i (H.2c gap): the repo root in other spellings. Old: a `\\?\` root left `..` unresolved, so an escaping
    # output passed the build/ prefix test, and the real project.json was refused ('/' vs '\'). Admin-share forms
    # only when \\localhost\X$ is reachable (loud SKIP otherwise; the floor counts the `\\?\` checks only).
    $escape = { param($p) $p.output = 'build\..\..\outside'
        foreach ($t in $p.targets.PSObject.Properties) { if ($t.Value.output) { $t.Value.output = 'build\..\..\outside' } } }
    $plain = { param($r) [System.IO.Path]::GetFullPath($r) }
    $spell = [ordered]@{ 'device \\?\' = { param($r) '\\?\' + (& $plain $r) } }
    $drive = (& $plain $base).Substring(0, 1)
    if ([System.IO.Directory]::Exists("\\localhost\$drive`$\")) {
        $spell['admin share \\localhost\X$'] = { param($r) $f = & $plain $r; "\\localhost\$($f[0])`$$($f.Substring(2))" }
        $spell['device UNC \\?\UNC\localhost\X$'] = { param($r) $f = & $plain $r; "\\?\UNC\localhost\$($f[0])`$$($f.Substring(2))" }
    } else { Write-Host "contain_test SKIP admin-share root spellings: \\localhost\$drive`$ not reachable" }
    foreach ($k in $spell.Keys) {
        $root = & $spell[$k] (New-Root)
        Check "real project.json ($k root)" {
            $a = Get-Artifacts
            $b = (& $plain ($root -replace '^\\\\\?\\UNC\\', '\\' -replace '^\\\\\?\\', '')) + '\build\'
            foreach ($f in @($a.Lib, $a.Dll, $a.ImpLib, $a.NostdExe, $a.PanicExe, $a.NostdLib)) {
                if (!$f.StartsWith($b, [StringComparison]::OrdinalIgnoreCase)) { throw "$f not under $b" }
            }
        } ''
        $root = & $spell[$k] (New-Root $escape)
        Check "output escaping via .. ($k root)" { Get-Artifacts } 'global output .*outside build/'
    }
    # Review H.3i: a `\\?\` output is literal: `repo.\build\x` names sibling dir `repo.` (outside the repo) and
    # `build\x ` a dir `x ` no Win32 path reaches, while GetFullPath reads both as repo\build\x. Old: accepted.
    $lit = [ordered]@{
        'trailing dot' = { param($r) '\\?\' + (& $plain $r) + '.\build\x' }
        'trailing space' = { param($r) '\\?\' + (& $plain $r) + '\build\x ' }
    }
    # Verify H.3i: `\\.\` normalises with the root at `\\.\`: `\\.\C:\..\<rest>` is `\\.\<rest>` (no drive), yet the
    # old strip-then-GetFullPath read it as C:\<rest>. Same for `//./` and `\\.\UNC\server\share\..`.
    $lit['\\.\ drive ..'] = { param($r) $f = & $plain $r; "\\.\$($f.Substring(0, 3))..$($f.Substring(2))\build\x" }
    $lit['//./ drive ..'] = { param($r) $f = & $plain $r; ("//./$($f.Substring(0, 3))..$($f.Substring(2))\build\x").Replace('\', '/') }
    if ($spell.Contains('admin share \\localhost\X$')) {
        $lit['UNC trailing dot'] = { param($r) $f = & $plain $r; "\\?\UNC\localhost\$($f[0])`$$($f.Substring(2)).\build\x" }
        $lit['UNC \\.\ share ..'] = { param($r) $f = & $plain $r; "\\.\UNC\localhost\$($f[0])`$\..$($f.Substring(2))\build\x" }
    }
    foreach ($k in $lit.Keys) {
        $out = & $lit[$k] "$base/r$($script:n + 1)"  # the root New-Root creates next
        $root = New-Root { param($p) $p.output = $out
            foreach ($t in $p.targets.PSObject.Properties) { if ($t.Value.output) { $t.Value.output = $out } } }
        # The UNC output against the admin-share spelling of the root (old: both folded, so the escape passed).
        if ($k -clike 'UNC*') { $root = & $spell['admin share \\localhost\X$'] $root }
        Check "device-path output, $k" { Get-Artifacts } 'not canonical'
    }
    Check 'device-namespace path (\\?\GLOBALROOT) refused' { ConvertTo-PlainPath '\\?\GLOBALROOT\Device\HarddiskVolume1\rhift\build' } 'not a drive or'
    Check 'pipe path (\\.\pipe) refused' { ConvertTo-PlainPath '\\.\pipe\rhift' } 'not a drive or'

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

    # H.2c: hard-linked files (link count > 1) under build/: an in-place rewrite would change the other name too.
    $root = New-Root
    $outside = "$base/outside$script:n"; New-Item -ItemType Directory -Force -Path $outside | Out-Null
    Set-Content -LiteralPath "$outside/victim.txt" -Value 'keep'
    New-Item -ItemType Directory -Force -Path "$root/build/rhift" | Out-Null
    New-Item -ItemType HardLink -Path "$root/build/rhift/rhift.lib" -Target "$outside/victim.txt" | Out-Null
    Check 'hard link under build/' { Get-Artifacts } 'hard-linked file'
    Check 'hard link refused before removal' { Remove-Artifacts @("$root/build/rhift/rhift.lib") } 'hard-linked file'
    Check 'hard link target untouched' { if ((Get-Content -LiteralPath "$outside/victim.txt" -Raw).Trim() -cne 'keep') { throw 'victim changed' } } ''
    $root = New-Root
    New-Item -ItemType Directory -Force -Path "$root/build/a" | Out-Null
    Set-Content -LiteralPath "$root/build/a/one.obj" -Value 'x'
    New-Item -ItemType HardLink -Path "$root/build/a/two.obj" -Target "$root/build/a/one.obj" | Out-Null
    Check 'hard link pair inside build/' { Assert-NoReparse } 'hard-linked file'
    $root = New-Root
    Set-Content -LiteralPath "$root/build/plain.lib" -Value 'x'
    Check 'plain file under build/' { Assert-NoReparse } ''
    Check 'Remove-Artifacts removes a plain artifact' { Remove-Artifacts @("$root/build/plain.lib"); if (Test-Path -LiteralPath "$root/build/plain.lib") { throw 'still there' } } ''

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
    (Get-Item -LiteralPath $f).LastWriteTimeUtc = [DateTime]::UtcNow.AddDays(1)
    Check 'artifact dated in the future (planted)' { Assert-Fresh @($f) $start } 'in the future'
} finally {
    # Junctions first (delete the link, never its target), then the tree; all of it is under the temp dir.
    Get-ChildItem -LiteralPath $base -Recurse -Force -Attributes ReparsePoint -ErrorAction SilentlyContinue |
        Sort-Object { $_.FullName.Length } -Descending | ForEach-Object { [System.IO.Directory]::Delete($_.FullName) }
    Remove-Item -LiteralPath $base -Recurse -Force -ErrorAction SilentlyContinue
}
Write-Host "contain_test: $script:checks checks, $script:failed failed"
exit $script:failed
