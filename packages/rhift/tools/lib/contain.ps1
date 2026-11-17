# Gate containment (tools/check.ps1, moved verbatim for tests/gate/contain_test.ps1, H.2c): build-tree reparse
# refusal, project.json allowlist + output containment (Get-Artifacts), fresh-artifact check. Dot-source after
# setting $root (repo root; the test points it at a temp copy).
# build/ and everything below it must be plain directories + files: a junction / symlink there would turn the clean
# step (and c3c's writes) into deletes / writes outside the repo, whatever the path strings say.
function Assert-NoReparse {
    $b = Join-Path $root 'build'
    if (!(Test-Path -LiteralPath $b)) { return }
    $hits = @(@(Get-Item -LiteralPath $b -Force) + @(Get-ChildItem -LiteralPath $b -Recurse -Force -Attributes ReparsePoint) |
        Where-Object { $_.Attributes -band [System.IO.FileAttributes]::ReparsePoint })
    if ($hits) { throw "reparse point (junction / symlink) under the build tree: $($hits[0].FullName): refused" }
    # H.2c: a hard link (file link count > 1) is no reparse point, but a tool that rewrites the file in place (cl,
    # link, Copy-Item over it) writes the other name's data too, which may live outside the repo.
    $hard = @(Get-ChildItem -LiteralPath $b -Recurse -File -Force | Where-Object LinkType -ceq 'HardLink')
    if ($hard) { throw "hard-linked file (link count > 1) under the build tree: $($hard[0].FullName): refused" }
}
# H.3i: one spelling for every contained path. GetFullPath leaves `..` unresolved under the `\\?\` / `\\?\UNC\`
# prefixes (a `\\?\` repo root let output 'build\..\..\x' pass the build/ prefix test) and a mixed `/` `\` spelling
# fails the prefix test of a good path: fold device forms to the plain drive / `\\server\share` form, then
# GetFullPath; anything else (\\?\GLOBALROOT, \\.\pipe, a relative result) is refused.
# Review H.3i: a `\\?\` path is literal (no Win32 normalisation: `repo.\build`, `repo \build` name a sibling of
# repo, `..` is a name), so folding it into GetFullPath would rename what it points at: a `\\?\` / `\\?\UNC\` form
# is accepted only when already canonical (GetFullPath leaves it unchanged) and is refused otherwise.
# Verify H.3i: `\\.\` / `//./` paths are Win32-normalised, but with the root at `\\.\`: `\\.\C:\..\x` is `\\.\x`
# (`..` eats the drive / share), so strip-then-normalise is not normalise-then-strip. Every device form (`\\?\`,
# `\\.\`, any slash spelling, `UNC\` or not) gets the same rule: accepted only when the stripped path is already
# canonical (no `.` / `..` segment, no trailing dot / space, `\` only for the literal `\\?\` form).
function ConvertTo-PlainPath([string]$path) {
    $o = [StringComparison]::Ordinal
    $ci = [StringComparison]::OrdinalIgnoreCase
    # Only the exact `\\?\` prefix is literal (no slash conversion); `//?/`, `\\.\`, `//./` are Win32-normalised.
    $s = if ($path.StartsWith('\\?\', $o)) { $path } else { $path.Replace('/', '\') }
    $device = $true
    if ($s.StartsWith('\\?\UNC\', $ci) -or $s.StartsWith('\\.\UNC\', $ci)) { $t = '\\' + $s.Substring(8) }
    elseif ($s.StartsWith('\\?\', $o) -or $s.StartsWith('\\.\', $o)) { $t = $s.Substring(4) }
    else { $t = $s; $device = $false }
    if ($t -notmatch '\A([A-Za-z]:\\|\\\\[^\\?.][^\\]*\\[^\\]+)') { throw "path '$path' is not a drive or \\server\share path: refused" }
    $f = [System.IO.Path]::GetFullPath($t)
    if ($device -and !$f.Equals($t, $ci)) {
        throw "path '$path' is a device path that is not canonical (Win32 / the file system read it as '$f' only after normalising): refused"
    }
    $f
}
# project.json keys the gate understands. c3c resolves many more (build-dir, extension, script dirs, link args ...),
# any of which can move a write or delete outside build/: an unknown key is refused, not ignored.
$projectKeys = @('langrev', 'version', 'sources', 'test-sources', 'output', 'wincrt', 'use-stdlib', 'panicfn', 'targets')
$targetKeys = @('type', 'name', 'output', 'windef', 'link-args', 'no-entry', 'sources', 'use-stdlib', 'panicfn')
$targetTypes = @{ rhift = 'static-lib'; 'rhift-dll' = 'dynamic-lib'; nostd = 'executable'; 'nostd-panic' = 'executable'
    'nostd-lib' = 'static-lib'; test = 'test' }
# Gated artifacts come from project.json (c3c's output resolution), never from hardcoded paths: a stale file at an
# old path must not be gated when the project builds somewhere else.
function Get-Artifacts {
    Assert-NoReparse
    $p = Get-Content -LiteralPath "$root/project.json" -Raw | ConvertFrom-Json
    $bad = @($p.PSObject.Properties.Name | Where-Object { $projectKeys -cnotcontains $_ })
    if ($bad) { throw "project.json key(s) not allowlisted: $($bad -join ', '): refused" }
    $names = @($p.targets.PSObject.Properties.Name)
    if ((@($names | Sort-Object) -join ',') -cne (@($targetTypes.Keys | Sort-Object) -join ',')) {
        throw "project.json targets [$($names -join ', ')], want exactly [$(($targetTypes.Keys | Sort-Object) -join ', ')]"
    }
    # Inputs (sources, windef): repo-relative under src/ or tests/, no `..`, no rooted / drive / UNC form.
    $inRepo = { param($v, $what)
        if ("$v" -cnotmatch '\A(src|tests)/[A-Za-z0-9_./*-]+\z' -or "$v" -match '\.\.') { throw "project.json $what '$v' is not a repo input path: refused" } }
    foreach ($k in 'sources', 'test-sources') { foreach ($v in @($p.$k)) { & $inRepo $v $k } }
    foreach ($t in $p.targets.PSObject.Properties) {
        $bad = @($t.Value.PSObject.Properties.Name | Where-Object { $targetKeys -cnotcontains $_ })
        if ($bad) { throw "project.json target $($t.Name) key(s) not allowlisted: $($bad -join ', '): refused" }
        if ($t.Value.type -cne $targetTypes[$t.Name]) { throw "project.json target $($t.Name) type '$($t.Value.type)': want $($targetTypes[$t.Name])" }
        foreach ($v in @($t.Value.sources)) { if ($null -ne $v) { & $inRepo $v "$($t.Name) sources" } }
        if ($null -ne $t.Value.windef) { & $inRepo $t.Value.windef "$($t.Name) windef" }
        # Linker flags can name output files (/MAP:, /PDB:, /OUT: ...): only rhift-dll's single /IMPLIB: (checked below).
        if ($null -ne $t.Value.'link-args' -and $t.Name -cne 'rhift-dll') { throw "project.json target $($t.Name) link-args: refused" }
    }
    foreach ($k in @($p.panicfn) + @($p.targets.PSObject.Properties.Value.panicfn)) {
        if ($null -ne $k -and "$k" -cnotmatch '\A[A-Za-z_][\w:]*\z') { throw "project.json panicfn '$k': refused" }
    }
    # Relative values resolve against the plain root (as c3c's cwd does); an absolute value replaces it.
    $rootPlain = ConvertTo-PlainPath $root
    $full = { param($rel) ConvertTo-PlainPath ([System.IO.Path]::Combine($rootPlain, "$rel")) }
    $st = $p.targets.rhift; $dl = $p.targets.'rhift-dll'
    if (!$st -or !$dl) { throw 'project.json lacks targets rhift / rhift-dll' }
    $ns = $p.targets.nostd; $np = $p.targets.'nostd-panic'; $nl = $p.targets.'nostd-lib'
    if (!$ns -or !$np -or !$nl) { throw 'project.json lacks targets nostd / nostd-panic / nostd-lib' }
    # Every path below is built from project.json, which a branch can change: contain each one before any step
    # deletes, builds into or runs it (build/ for outputs, the repo root for c3c's stray implib files).
    $buildDir = & $full 'build'
    $sep = [System.IO.Path]::DirectorySeparatorChar
    $inBuild = { param($path, $what)
        if (!$path.StartsWith("$buildDir$sep", [StringComparison]::OrdinalIgnoreCase)) {
            throw "project.json $what $path is outside build/: refused"
        }
        $path }
    $named = { param($t, $default, $what)
        $n = "$($t.name ?? $default)"
        if ($n -cnotmatch '\A[A-Za-z0-9_-]+\z') { throw "project.json $what name '$n' is not a plain file name: refused" }
        $n }
    # Every target that c3c may build (incl. test) writes to its output or the global one.
    & $inBuild (& $full $p.output) 'global output' | Out-Null
    foreach ($t in $p.targets.PSObject.Properties) {
        if ($t.Value.output) { & $inBuild (& $full $t.Value.output) "$($t.Name) output" | Out-Null }
    }
    $stDir = & $inBuild (& $full ($st.output ?? $p.output)) 'rhift output'
    $dlDir = & $inBuild (& $full ($dl.output ?? $p.output)) 'rhift-dll output'
    $nsDir = & $inBuild (& $full ($ns.output ?? $p.output)) 'nostd output'
    $npDir = & $inBuild (& $full ($np.output ?? $p.output)) 'nostd-panic output'
    $nlDir = & $inBuild (& $full ($nl.output ?? $p.output)) 'nostd-lib output'
    $stName = & $named $st 'rhift' 'rhift'; $dlName = & $named $dl 'rhift-dll' 'rhift-dll'
    $nsName = & $named $ns 'nostd' 'nostd'; $npName = & $named $np 'nostd-panic' 'nostd-panic'
    $nlName = & $named $nl 'nostd-lib' 'nostd-lib'
    # c3c writes the DLL import lib relative to the cwd; project.json must redirect it with /IMPLIB:.
    $imp = @($dl.'link-args')
    if ($imp.Count -ne 1 -or "$($imp[0])" -cnotmatch '\A/IMPLIB:build/[A-Za-z0-9_./-]+\.lib\z') {
        throw "project.json rhift-dll link-args must be exactly [/IMPLIB:build/<path>.lib], got [$($imp -join ', ')]"
    }
    $impLib = & $inBuild (& $full $imp[0].Substring(8)) 'rhift-dll /IMPLIB'
    # c3c's default implib/exp location (cwd = root) when /IMPLIB is dropped: stray files a host could bind.
    $strays = @("$dlName.lib", "$dlName.exp", "$stName.lib", "$stName.exp") | ForEach-Object {
        $f = & $full $_
        if ([System.IO.Path]::GetDirectoryName($f) -ne $rootPlain.TrimEnd($sep)) {
            throw "stray path $f is not directly in the repo root: refused"
        }
        $f }
    [pscustomobject]@{
        Lib = "$stDir/$stName.lib"; Dll = "$dlDir/$dlName.dll"; ImpLib = $impLib
        DllName = "$dlName.dll"
        NostdExe = "$nsDir/$nsName.exe"; PanicExe = "$npDir/$npName.exe"; NostdLib = "$nlDir/$nlName.lib"
        Dirs = @($stDir, $dlDir, $nsDir, $npDir, $nlDir) | Sort-Object -Unique
        Strays = $strays
    }
}
# Fresh artifact check: exists + written during this step (a stale file from an earlier run can never pass). H.2c:
# also bounded above: a planted file dated in the future would otherwise pass for one the build never wrote.
function Assert-Fresh([string[]]$files, [DateTime]$start) {
    foreach ($f in $files) {
        if (!(Test-Path -LiteralPath $f -PathType Leaf)) { throw "build did not produce $f" }
        $t = (Get-Item -LiteralPath $f).LastWriteTimeUtc
        if ($t -lt $start) { throw "$f predates this build (stale)" }
        if ($t -gt [DateTime]::UtcNow.AddSeconds(2)) { throw "$f is dated in the future ($($t.ToString('o'))): not written by this build" }
    }
}
# H.2c: delete gated artifacts (Get-Artifacts paths, already contained) before the build that must produce them.
function Remove-Artifacts([string[]]$files) {
    Assert-NoReparse
    foreach ($f in $files) { if (Test-Path -LiteralPath $f) { Remove-Item -LiteralPath $f -Force } }
}
