# Rhift gate: one command, nonzero exit on any failure. Steps run in order; each is time-bounded (every child
# process is killed with its tree when the step deadline passes) and prints one PASS line, or FAIL + the
# failing output only. Prereq on a clean clone: tools/fetch-deps.ps1 (the gate only verifies, never fetches).
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$out = "$root/build/gate"
# Gated artifacts come from project.json (c3c's output resolution), never from hardcoded paths: a stale file at an
# old path must not be gated when the project builds somewhere else.
function Get-Artifacts {
    $p = Get-Content -LiteralPath "$root/project.json" -Raw | ConvertFrom-Json
    $full = { param($rel) [System.IO.Path]::GetFullPath([System.IO.Path]::Combine($root, "$rel")) }
    $st = $p.targets.rhift; $dl = $p.targets.'rhift-dll'
    if (!$st -or !$dl) { throw 'project.json lacks targets rhift / rhift-dll' }
    $stDir = & $full ($st.output ?? $p.output); $dlDir = & $full ($dl.output ?? $p.output)
    $stName = $st.name ?? 'rhift'; $dlName = $dl.name ?? 'rhift-dll'
    # c3c writes the DLL import lib relative to the cwd; project.json must redirect it with /IMPLIB:.
    $imp = @($dl.'link-args' | Where-Object { "$_" -like '/IMPLIB:*' })
    if ($imp.Count -ne 1) { throw 'project.json rhift-dll link-args need exactly one /IMPLIB:<path>' }
    [pscustomobject]@{
        Lib = "$stDir/$stName.lib"; Dll = "$dlDir/$dlName.dll"; ImpLib = & $full $imp[0].Substring(8)
        DllName = "$dlName.dll"; Dirs = @($stDir, $dlDir) | Sort-Object -Unique
        # c3c's default implib/exp location (cwd = root) when /IMPLIB is dropped: stray files a host could bind.
        Strays = @("$root/$dlName.lib", "$root/$dlName.exp", "$root/$stName.lib", "$root/$stName.exp")
    }
}
. "$root/tools/lib/msvc.ps1"
. "$root/tools/lib/dumpbin.ps1"
. "$root/tools/lib/python.ps1"

# Run one child process bounded by the current step deadline; stdout+stderr captured (async reads, no pipe
# deadlock). Throws on timeout or nonzero exit; returns the captured text.
function Invoke-Tool([string]$exe, [string[]]$arguments, [string]$cwd = $root) {
    $left = [int]($script:deadline - [DateTime]::UtcNow).TotalMilliseconds
    if ($left -le 0) { throw "step deadline passed before: $exe" }
    $psi = [System.Diagnostics.ProcessStartInfo]::new($exe)
    foreach ($a in $arguments) { $psi.ArgumentList.Add($a) }
    $psi.WorkingDirectory = $cwd
    $psi.UseShellExecute = $false
    $psi.RedirectStandardOutput = $true; $psi.RedirectStandardError = $true
    $p = [System.Diagnostics.Process]::Start($psi)
    $so = $p.StandardOutput.ReadToEndAsync(); $se = $p.StandardError.ReadToEndAsync()
    $what = "$(Split-Path $exe -Leaf) $($arguments -join ' ')"
    $exited = $p.WaitForExit($left)
    if (!$exited) { try { $p.Kill($true) } catch {} }
    # A grandchild (mspdbsrv, VCTIP, ...) may inherit the pipes and keep them open after the child exits:
    # bound the reads by the remaining step time too, never block on them.
    $left = [Math]::Max(0, [int]($script:deadline - [DateTime]::UtcNow).TotalMilliseconds)
    $drained = [System.Threading.Tasks.Task]::WaitAll(@($so, $se), $(if ($exited) { $left } else { 2000 }))
    $text = if ($drained) { ($so.Result + $se.Result) -replace '\x1b\[[0-9;]*m', '' } else { '' }
    if (!$exited -or !$drained) {
        $script:toolFailed = $true
        $why = if ($exited) { 'output pipe still open after exit (inherited by a grandchild?)' } else { 'killed' }
        $script:log += "`n> $what ($why)`n$text"
        throw "$what $(if ($exited) { $why } else { 'killed' }): step time limit ($script:limit s)"
    }
    $script:log += "`n> $what`n$text"
    if ($p.ExitCode) { $script:toolFailed = $true; throw "$(Split-Path $exe -Leaf) exit $($p.ExitCode)" }
    $text
}
function C3([string[]]$arguments, [string]$cwd = $root) {
    $text = Invoke-Tool $pwsh (@('-NoProfile', '-File', "$root/tools/c3c.ps1") + $arguments) $cwd
    # Unknown project.json keys are only a c3c warning; a typo (e.g. windef) would silently change the ABI.
    if ($text -match 'Unknown parameter') { throw "c3c: unknown project parameter:`n$(($text -split "`n") -match 'Unknown parameter' -join "`n")" }
    $text
}
function Get-Exports([string]$image) {
    $lines = Invoke-Tool $msvc.Dumpbin @('/nologo', '/exports', $image)
    @(($lines -split "`r?`n") | Where-Object { $_ -match '^\s+\d+\s+[0-9A-F]+\s+[0-9A-F]{8}\s+(\S+)' } |
        ForEach-Object { ($_.Trim() -split '\s+')[3] })
}
function Get-Dependents-Bounded([string]$image) {
    if (!(Test-Path -LiteralPath $image -PathType Leaf)) { throw "dumpbin target not found: $image" }
    ConvertFrom-Dependents $image ((Invoke-Tool $msvc.Dumpbin @('/nologo', '/dependents', $image)) -split "`r?`n")
}
function Assert-Imports([string]$image, [string[]]$load, [string[]]$delay = @()) {
    $d = Get-Dependents-Bounded $image
    $got = @($d.Load | ForEach-Object { $_.ToLowerInvariant() } | Sort-Object)
    $gotDelay = @($d.Delay | ForEach-Object { $_.ToLowerInvariant() } | Sort-Object)
    if (($got -join ',') -ne (($load | Sort-Object) -join ',') -or ($gotDelay -join ',') -ne (($delay | Sort-Object) -join ',')) {
        throw "$(Split-Path $image -Leaf) imports load [$($got -join ', ')] delay [$($gotDelay -join ', ')]; want load [$($load -join ', ')] delay [$($delay -join ', ')]"
    }
}
function Assert-Run([string]$exe, [string]$expect) {
    $text = Invoke-Tool $exe @() (Split-Path $exe)
    if ($text -notmatch [regex]::Escape($expect)) { throw "$(Split-Path $exe -Leaf) output lacks '$expect'" }
}
function Build-Cl([string]$name, [string[]]$clArgs, [string[]]$linkArgs) {
    $dir = "$out/$name"; New-Item -ItemType Directory -Force -Path $dir | Out-Null
    Invoke-Tool $msvc.Cl (@('/nologo', '/std:c11', '/W4', '/WX') + $clArgs + @("/Fo$dir/", "/Fe$dir/$name.exe",
        "$root/tests/c/abi_link.c", '/link') + $msvc.LibPaths + $linkArgs) | Out-Null
    "$dir/$name.exe"
}

$results = [System.Collections.Generic.List[object]]::new()
function Step([string]$name, [int]$seconds, [scriptblock]$body) {
    $script:log = ''; $script:limit = $seconds; $script:toolFailed = $false
    $script:deadline = [DateTime]::UtcNow.AddSeconds($seconds)
    $sw = [System.Diagnostics.Stopwatch]::StartNew()
    $ok = $true; $msg = ''
    try { & $body | Out-Null } catch { $ok = $false; $msg = $_.Exception.Message }
    $t = '{0,5:N1}s' -f $sw.Elapsed.TotalSeconds
    $results.Add([pscustomobject]@{ Name = $name; Ok = $ok; Time = $t })
    if ($ok) { Write-Host "PASS $t  $name"; return }
    Write-Host "FAIL $t  $name"
    Write-Host "     $($msg -replace "`n", "`n     ")"
    # Assertion failures carry their own message; a failed tool adds its error-looking lines (else log tail).
    if (!$script:toolFailed) { return }
    $lines = @(($script:log -split "`r?`n") | Where-Object { $_.Trim() })
    $hits = @($lines | Where-Object { $_ -match 'error|fail|unresolved|differs|mismatch|not match|refus|pinned|violation|!=' })
    $show = if ($hits) { $hits | Select-Object -First 25 } else { $lines | Select-Object -Last 25 }
    foreach ($l in $show) { Write-Host "     | $l" }
}

$total = [System.Diagnostics.Stopwatch]::StartNew()
$pwsh = (Get-Process -Id $PID).Path
# Fresh gate output every run: no host exe or copied DLL from an earlier run can be gated.
if (Test-Path -LiteralPath $out) { Remove-Item -LiteralPath $out -Recurse -Force }
New-Item -ItemType Directory -Force -Path $out | Out-Null
$lib = $dll = $impLib = $dllName = $null  # set only by a passing build step
function Assert-Built { if (!$script:lib) { throw 'no artifacts: build step failed' } }
try { $msvc = Get-Msvc; $python = Get-Python }
catch { Write-Host "FAIL setup: $($_.Exception.Message)"; exit 1 }

$c3cPin = if ($env:C3C) { "version only, `$env:C3C=$env:C3C not hashed" } else { 'version + sha256 of dependencies.json local_exe' }
Step "c3c pin ($c3cPin)" 30 {
    $v = C3 @('--version')
    if ($v -notmatch 'C3 Compiler Version:') { throw 'c3c --version output not understood' }
}
Step 'stdx pin (fetch-deps -Verify)' 60 {
    Invoke-Tool $pwsh @('-NoProfile', '-File', "$root/tools/fetch-deps.ps1", '-Verify')
}
Step 'generators --check (byte-identical)' 120 {
    Invoke-Tool $python @('-I', "$root/tools/bindings/d3d12.py", '--check')
    Invoke-Tool $python @('-I', "$root/tools/bindings/vulkan.py", '--check')
}
Step 'build rhift static-lib + dll' 300 {
    $start = [DateTime]::UtcNow
    $a = Get-Artifacts
    # Clean build: remove every gated artifact location first (only under build/ or the root strays).
    $buildDir = [System.IO.Path]::GetFullPath("$root/build")
    foreach ($d in $a.Dirs) {
        if (!$d.StartsWith("$buildDir$([System.IO.Path]::DirectorySeparatorChar)", [StringComparison]::OrdinalIgnoreCase)) {
            throw "project.json output $d is outside build/: refusing to clean it"
        }
    }
    foreach ($d in $a.Dirs) { if (Test-Path -LiteralPath $d) { Remove-Item -LiteralPath $d -Recurse -Force } }
    foreach ($f in $a.Strays) { if (Test-Path -LiteralPath $f) { Remove-Item -LiteralPath $f -Force } }
    C3 @('build', 'rhift'); C3 @('build', 'rhift-dll')
    foreach ($f in $a.Lib, $a.Dll, $a.ImpLib) {
        if (!(Test-Path -LiteralPath $f -PathType Leaf)) { throw "build did not produce $f" }
        if ((Get-Item -LiteralPath $f).LastWriteTimeUtc -lt $start) { throw "$f predates this build (stale)" }
    }
    foreach ($f in $a.Strays) { if (Test-Path -LiteralPath $f) { throw "build left stray $f (implib not redirected)" } }
    $script:dllName = $a.DllName; $script:impLib = $a.ImpLib; $script:dll = $a.Dll
    $lib = $a.Lib
    # Static lib must not embed /EXPORT (a host exe would re-export it); only the DLL exports, via rhift.def.
    $dirs = Invoke-Tool $msvc.Dumpbin @('/nologo', '/directives', $lib)
    # Positive control: the lib always carries compiler_rt /INCLUDE: directives, so an empty dump cannot pass.
    if ($dirs -notmatch '/INCLUDE:') { throw 'rhift.lib /directives shows no /INCLUDE: (dump not understood)' }
    if ($dirs -match '(?i)/EXPORT') { throw "rhift.lib embeds /EXPORT:`n$(($dirs -split "`n") -match '(?i)/EXPORT' -join "`n")" }
    $exports = Get-Exports $dll
    if (($exports -join ',') -ne 'rhift_get_api') { throw "rhift.dll exports [$($exports -join ', ')]; want [rhift_get_api]" }
    # dbghelp: C3 stdlib @init exception handler → backtrace → Sym*; delay-loaded so it maps only on a crash.
    Assert-Imports $dll @('kernel32.dll') @('dbghelp.dll')
    $script:lib = $lib
}
foreach ($mode in @(@{ Name = 'safe'; Args = @() }, @{ Name = '--safe=no -O3'; Args = @('--safe=no', '-O3') })) {
    Step "C3 tests ($($mode.Name))" 300 {
        $text = C3 (@('test', 'test') + $mode.Args)
        if ($text -notmatch 'Test Result: PASSED: (\d+) passed, 0 failed' -or [int]$Matches[1] -lt 1) {
            throw 'test runner did not report PASSED with >= 1 test'
        }
    }
}
Step 'C ABI link (cl /std:c11 /W4 /WX /MT) + DLL allowlist' 180 {
    Assert-Built
    # Static host, documented link line: rhift.lib dbghelp.lib delayimp.lib /DELAYLOAD:dbghelp.dll.
    $exe = Build-Cl 'abi_link_mt' @('/MT') @($lib, 'dbghelp.lib', 'delayimp.lib', '/DELAYLOAD:dbghelp.dll')
    Assert-Run $exe 'abi_link: rhift_get_api stub OK'
    Assert-Imports $exe @('kernel32.dll') @('dbghelp.dll')
    $e = Get-Exports $exe
    if ($e) { throw "static host exe re-exports [$($e -join ', ')]; want none" }
    # DLL host: imports rhift.dll + kernel32 only.
    $exe = Build-Cl 'abi_link_dll' @('/MT', '/DRHIFT_DLL') @($impLib)
    Copy-Item -LiteralPath $dll -Destination (Split-Path $exe) -Force
    Assert-Run $exe 'abi_link: rhift_get_api stub OK'
    Assert-Imports $exe @('kernel32.dll', $dllName)
}
Step 'C3-host link (C3 program + own stdlib + rhift.lib)' 180 {
    Assert-Built
    $dir = "$out/c3host"; New-Item -ItemType Directory -Force -Path $dir | Out-Null
    C3 @('compile', "$root/tests/c3host/main.c3", '-o', "$dir/c3host", '--wincrt=static', '--no-headers',
        '-z', $lib)
    # Linked by full path (no -L/-l search); still assert it bound the static lib, never the DLL import lib.
    $d = Get-Dependents-Bounded "$dir/c3host.exe"
    if ($d.Load -contains $dllName) { throw 'c3host.exe imports rhift.dll: linked the DLL import lib, not the static lib' }
    Assert-Run "$dir/c3host.exe" 'c3host: rhift_get_api stub OK'
}
Step 'feasibility probes (probes/feasibility/run.ps1)' 300 {
    Invoke-Tool $pwsh @('-NoProfile', '-File', "$root/probes/feasibility/run.ps1")
}

$failed = @($results | Where-Object { !$_.Ok })
Write-Host ('{0}: {1}/{2} steps passed in {3:N1}s' -f $(if ($failed) { 'GATE RED' } else { 'GATE GREEN' }),
    ($results.Count - $failed.Count), $results.Count, $total.Elapsed.TotalSeconds)
exit [int]($failed.Count -ne 0)
