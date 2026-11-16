# Rhift gate: one command, nonzero exit on any failure. Steps run in order; each is time-bounded (every child
# process is killed with its tree when the step deadline passes) and prints one PASS line, or FAIL + the
# failing output only. No fetch step: Rhift has no C3 library deps (src/** builds with --use-stdlib=no).
# -Hardware: GPU suite also on the first hardware adapter (local opt-in). -Sweep: full host-allocator failure sweep
# (H.2e: + gpu pipeline + present, here and in the Linux suite); -Hardware implies it. Default: the sweep subset.
# -AllowNoDebugLayer (H.3i): GPU validation step passes when a required backend's rows all SKIP (no debug layer);
# default red. Loud: in the step name and the final GATE line.
param([switch]$Hardware, [switch]$Sweep, [switch]$AllowNoDebugLayer)
$ErrorActionPreference = 'Stop'
if ($Hardware) { $Sweep = [switch]$true }
$root = Split-Path $PSScriptRoot -Parent
$out = "$root/build/gate"
. "$root/tools/lib/contain.ps1"
. "$root/tools/lib/msvc.ps1"
. "$root/tools/lib/dumpbin.ps1"
. "$root/tools/lib/python.ps1"
. "$root/tools/lib/wsl.ps1"

# Run one child process bounded by the current step deadline; stdout+stderr captured (async reads, no pipe
# deadlock). Throws on timeout or an exit code not in $okExit; returns the captured text ($script:exitCode = code).
function Invoke-Tool([string]$exe, [string[]]$arguments, [string]$cwd = $root, [int[]]$okExit = @(0)) {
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
    $script:exitCode = $p.ExitCode
    if ($okExit -notcontains $p.ExitCode) { $script:toolFailed = $true; throw "$(Split-Path $exe -Leaf) exit $($p.ExitCode)" }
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
function Assert-Run([string]$exe, [string]$expect, [string[]]$arguments = @()) {
    $text = Invoke-Tool $exe $arguments (Split-Path $exe)
    if ($text -notmatch [regex]::Escape($expect)) { throw "$(Split-Path $exe -Leaf) output lacks '$expect'" }
}
function Get-ClArgs([string]$name, [string]$source, [string[]]$clArgs, [string[]]$linkArgs, [string[]]$lang = @('/std:c11')) {
    $dir = "$out/$name"; New-Item -ItemType Directory -Force -Path $dir | Out-Null
    @('/nologo') + $lang + @('/W4', '/WX', "/I$root/include") + $clArgs + @("/Fo$dir/", "/Fe$dir/$name.exe",
        "$root/tests/c/$source", '/link') + $msvc.LibPaths + $linkArgs
}
function Build-Cl([string]$name, [string]$source, [string[]]$clArgs, [string[]]$linkArgs, [string[]]$lang = @('/std:c11')) {
    $script:clOut = Invoke-Tool $msvc.Cl (Get-ClArgs $name $source $clArgs $linkArgs $lang)
    "$out/$name/$name.exe"
}
# A no-stdlib Rhift lib may leave unresolved only the kernel32 functions the generated PAL declares (cl-checked
# vs the SDK) + the mem* intrinsics LLVM lowers to (host CRT provides them; Rhift never defines them).
function Assert-Undef([string]$lib) {
    $sym = Invoke-Tool $msvc.Dumpbin @('/nologo', '/symbols', $lib)
    $undef = @(($sym -split "`r?`n") | Where-Object { $_ -match '\sUNDEF\s.*\sExternal\s+\|\s+(\S+)' } |
        ForEach-Object { $Matches[1] } | Sort-Object -Unique)
    if (!$undef) { throw "$(Split-Path $lib -Leaf): no UNDEF externals parsed (dumpbin /symbols not understood)" }
    $bad = @($undef | Where-Object { $script:allowUndef -cnotcontains $_ })
    if ($bad) { throw "$(Split-Path $lib -Leaf) needs non-allowlisted symbol(s): $($bad -join ', ')" }
}
# tests/c/abi_test.c: exit = failed-check count; a floor on the check count so a gutted test cannot pass.
function Assert-AbiTest([string]$exe) {
    $text = Invoke-Tool $exe @() (Split-Path $exe) @(0..255)
    if ($script:exitCode -or $text -notmatch 'abi_test: (\d+) checks, 0 failed' -or [int]$Matches[1] -lt (Floor 'abi_test')) {
        $fails = @(($text -split "`r?`n") -match 'abi_test' | Select-Object -First 15)
        throw "$(Split-Path $exe -Leaf) exit $($script:exitCode), want >= $(Floor 'abi_test') checks, 0 failed:`n$($fails -join "`n")"
    }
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
try { Assert-NoReparse } catch { Write-Host "FAIL setup: $($_.Exception.Message)"; exit 1 }
if (Test-Path -LiteralPath $out) { Remove-Item -LiteralPath $out -Recurse -Force }
New-Item -ItemType Directory -Force -Path $out | Out-Null
$lib = $dll = $impLib = $dllName = $nostdLib = $null  # set only by a passing build step
function Assert-Built { if (!$script:lib) { throw 'no artifacts: build step failed' } }
function Assert-Nostd { if (!$script:nostdLib) { throw 'no rhift_nostd.lib: no-stdlib harness step failed' } }
try { $msvc = Get-Msvc; $python = Get-Python; $floors = Get-Content -LiteralPath "$root/tools/floors.json" -Raw | ConvertFrom-Json -AsHashtable }
catch { Write-Host "FAIL setup: $($_.Exception.Message)"; exit 1 }
# H.1 D5: shared gate floors (tools/floors.json; tools/check-linux.sh reads the same file). A key's 'windows' value
# when it has one; a missing key / platform or a non-positive value throws (a typo can never disable a floor).
function Floor([string]$key) {
    $v = $script:floors[$key]
    if ($v -is [System.Collections.IDictionary]) { $v = $v['windows'] }
    if ($v -isnot [long] -and $v -isnot [int]) { throw "tools/floors.json: '$key' has no windows integer floor" }
    if ($v -le 0) { throw "tools/floors.json: '$key' floor $v not positive" }
    [int]$v
}
# 0xC000001D (STATUS_ILLEGAL_INSTRUCTION): llvm.trap = how the Rhift panic hook ends the process.
$trapExit = -1073741795
$allowUndef = @('memcpy', 'memset', 'memmove', 'memcmp', '__chkstk', '_fltused') +
    @([regex]::Matches((Get-Content -LiteralPath "$root/src/pal/win32/kernel32.c3" -Raw), '@cname\("(\w+)"\)') |
        ForEach-Object { $_.Groups[1].Value })

$c3cPin = if ($env:C3C) { "version only, `$env:C3C=$env:C3C not hashed" } else { 'version + sha256 of dependencies.json local_exe' }
Step "c3c pin ($c3cPin)" 30 {
    $v = C3 @('--version')
    if ($v -notmatch 'C3 Compiler Version:') { throw 'c3c --version output not understood' }
}
# H.2c: the containment functions every later step relies on (tools/lib/contain.ps1), tested against temp roots.
Step 'gate containment tests (tests/gate/contain_test.ps1: project.json allowlist, build-tree links, fresh artifacts)' 60 {
    $text = Invoke-Tool $pwsh @('-NoProfile', '-File', "$root/tests/gate/contain_test.ps1") $root @(0..255)
    if ($script:exitCode -or $text -notmatch 'contain_test: (\d+) checks, 0 failed' -or [int]$Matches[1] -lt (Floor 'gate_contain_checks')) {
        throw "contain_test exit $($script:exitCode), want >= $(Floor 'gate_contain_checks') checks, 0 failed:`n$((($text -split "`r?`n") -match 'contain_test') -join "`n")"
    }
}
Step 'generators --check (byte-identical)' 120 {
    Invoke-Tool $python @('-I', "$root/tools/bindings/d3d12.py", '--check')
    Invoke-Tool $python @('-I', "$root/tools/bindings/abi.py", '--check')
    Invoke-Tool $python @('-I', "$root/tools/bindings/vulkan.py", '--check')
    Invoke-Tool $python @('-I', "$root/tools/bindings/win32.py", '--check')
    Invoke-Tool $python @('-I', "$root/tools/bindings/posix.py", '--check')
    # Generator parser unit tests (tests/bindings): unparsed header forms are red, never silently unpinned.
    $text = Invoke-Tool $python @('-I', '-m', 'unittest', 'discover', '-s', "$root/tests/bindings", '-t', "$root/tests/bindings")
    if ($text -notmatch '(?m)^Ran (\d+) tests?' -or [int]$Matches[1] -lt (Floor 'bindings_tests') -or $text -notmatch '(?m)^OK\s*$') {
        throw "tests/bindings: want >= $(Floor 'bindings_tests') tests run, OK:`n$($text.Trim())"
    }
}
Step 'kernel32 externs match SDK (cl kernel32_check.c)' 120 {
    $exe = Build-Cl 'kernel32_check' 'kernel32_check.c' @('/MT') @()
    Assert-Run $exe 'kernel32_check: '
}
# H.1 D1: RQ-13 shader tool gate (unit tests with run floor + skip ceiling, pinned tools verify, committed GPU test
# shaders byte-identical to a fresh build; H.2e: S1 mutation walk). Tools required: unfetched is red here (no -AllowUnfetched).
Step 'shader tool + GPU test shaders (tools/check-shaders.ps1)' 600 {
    $text = Invoke-Tool $pwsh @('-NoProfile', '-File', "$root/tools/check-shaders.ps1")
    foreach ($want in 'PASS shader unit tests', 'PASS S1 mutation walk', 'PASS verify-tools', 'PASS GPU test shaders --check') {
        if ($text -notmatch "(?m)^$([regex]::Escape($want))") { throw "check-shaders.ps1 output lacks '$want':`n$((($text -split "`r?`n") -match '^(PASS|FAIL|SKIP|\*)') -join "`n")" }
    }
}
# H.1 D1: the committed GPU test blobs hash to gpu_shaders.h's generated table (the GPU tests load through the same
# tests/c/gpu/gpu_blob.h check); SHA-256 vectors + tamper cases. Exit = failed-check count.
Step 'GPU test shader blobs match gpu_shaders.h sha256 (cl blob_check.c)' 60 {
    $exe = Build-Cl 'blob_check' 'blob_check.c' @('/MT') @()
    $text = Invoke-Tool $exe @() (Split-Path $exe) @(0..255)
    if ($script:exitCode -or $text -notmatch 'blob_check: (\d+) checks, 0 failed' -or [int]$Matches[1] -lt (Floor 'blob_check')) {
        throw "blob_check exit $($script:exitCode), want >= $(Floor 'blob_check') checks, 0 failed:`n$((($text -split "`r?`n") -match 'FAIL|blob_check:') -join "`n")"
    }
}
# rhift.h <-> C3 mirror (tools/bindings/abi.py): the header as cl compiles it has the layout + values the generated
# src/rhift/abi_layout.c3 asserts on the C3 side (that half fails the C3 builds below).
Step 'rhift.h layout matches generated pins (cl layout_abi.c)' 60 {
    $exe = Build-Cl 'layout_abi' 'layout_abi.c' @('/MT') @()
    $text = Invoke-Tool $exe @() (Split-Path $exe)
    if ($text -notmatch 'layout_abi: (\d+) static checks match rhift.h \((\d+) structs, (\d+) defines\)' -or
        [int]$Matches[1] -lt (Floor 'layout_abi_checks') -or [int]$Matches[2] -lt (Floor 'layout_abi_structs') -or [int]$Matches[3] -lt (Floor 'layout_abi_defines')) {
        throw "layout_abi output not understood or below tools/floors.json layout_abi_* floors: $($text.Trim())"
    }
}
# Generated COM bindings (tools/bindings/d3d12.py): every struct / enum / #define / vtable slot / signature / GUID
# cl-checked against the pinned SDK headers. Floors on the printed counts: a gutted check cannot pass.
Step 'D3D12 / DXGI / DComp bindings match SDK (cl layout_d3d12.c, cl /TP layout_dcomp.cpp)' 180 {
    $exe = Build-Cl 'layout_d3d12' 'layout_d3d12.c' @('/MT') @('dxguid.lib')
    $text = Invoke-Tool $exe @() (Split-Path $exe)
    if ($text -notmatch 'layout_d3d12: (\d+) static checks, (\d+) GUIDs match SDK' -or [int]$Matches[1] -lt 8270 -or [int]$Matches[2] -lt 100) {
        throw "layout_d3d12 output not understood or below floor (8270 static checks, 100 GUIDs): $($text.Trim())"
    }
    $exe = Build-Cl 'layout_dcomp' 'layout_dcomp.cpp' @('/MT') @() @('/TP', '/std:c++17', '/EHsc')
    $text = Invoke-Tool $exe @() (Split-Path $exe)
    if ($text -notmatch 'layout_dcomp: (\d+) slots dispatched, (\d+) static checks match SDK' -or [int]$Matches[1] -lt 50 -or [int]$Matches[2] -lt 100) {
        throw "layout_dcomp output not understood or below floor (50 slots, 100 static checks): $($text.Trim())"
    }
}
# Generated Vulkan bindings (tools/bindings/vulkan.py): struct layouts, enum / constant values, PFN signatures and
# type kinds cl-checked against the pinned SDK headers. H.3h: cl reads a private snapshot of exactly the pinned
# Include/ headers (sha256 checked on the copy), never the SDK dir, so a header swapped there mid-compile is never read;
# H.2c closure over the snapshot: every header cl opened under it is a pin, no vulkan/ header from elsewhere.
Step 'Vulkan bindings match SDK (cl layout_vulkan.c)' 180 {
    $vkSdk = if ($env:VULKAN_SDK) { $env:VULKAN_SDK } else { (Get-Content -LiteralPath "$root/dependencies.json" -Raw | ConvertFrom-Json).vulkan_sdk.root }
    $clArgs = Get-ClArgs 'layout_vulkan' 'layout_vulkan.c' @('/MT', '/showIncludes', '/I@SDK@/Include') @()
    $closure = Invoke-Tool $python (@('-I', "$root/tools/bindings/sdk_snapshot.py", '--src', $vkSdk, '--format', 'msvc', '--', $msvc.Cl) + $clArgs) $root @(0, 1)
    if ($script:exitCode -or $closure -notmatch 'include_closure: (\d+) SDK headers opened, all pinned' -or [int]$Matches[1] -lt (Floor 'layout_vulkan_sdk_headers')) {
        throw "layout_vulkan snapshot compile / include closure: $($closure.Trim())"
    }
    $exe = "$out/layout_vulkan/layout_vulkan.exe"
    $text = Invoke-Tool $exe @() (Split-Path $exe)
    if ($text -notmatch 'layout_vulkan: (\d+) static \+ (\d+) runtime checks match SDK \((\d+) structs, (\d+) signatures\)' -or
        [int]$Matches[1] -lt (Floor 'layout_vulkan_static') -or [int]$Matches[2] -lt (Floor 'layout_vulkan_runtime') -or
        [int]$Matches[3] -lt (Floor 'layout_vulkan_structs') -or [int]$Matches[4] -lt (Floor 'layout_vulkan_signatures')) {
        throw "layout_vulkan output not understood or below tools/floors.json layout_vulkan_* floors: $($text.Trim())"
    }
}
Step 'src/** no-stdlib rules (imports, externs, OS modules)' 30 {
    # Whole-file scan (constructs may span lines) over code with `//` + `/* */` comments and string literals blanked
    # (newlines kept for line numbers). `<* *>` contracts are code (@require compiles) and stay. Externs live only in
    # the two OS binding files: kernel32.c3 is generated + cl-checked, posix/os.c3 is the POSIX module; any other
    # extern would bypass both. Regexes leak; the isolation step (IR symbols per module) is the backstop.
    $externFiles = @('src/pal/win32/kernel32.c3', 'src/pal/posix/os.c3')
    $inPal = { $rel -like 'src/pal/*' }
    $rules = @(
        @{ Why = 'std/stdx'; Re = '(?<![\w:])(std|stdx)\s*::|\bimport\b[^;]*(?<![\w:])(std|stdx)\s*[;,]'; Allowed = { $false } },
        @{ Why = 'extern / @cname / @extern outside the OS binding files'; Re = '\bextern\b|@cname\b|@extern\b'; Allowed = { $externFiles -contains $rel } },
        @{ Why = 'OS module use outside src/pal/'; Re = '\b(os|kernel32)\s*::|::\s*(os|kernel32)\b'; Allowed = $inPal },
        @{ Why = 'rhift::pal module outside src/pal/'; Re = '\bmodule\s+rhift\s*::\s*pal\b'; Allowed = $inPal },
        @{ Why = 'OS module outside src/pal/<os>/'; Re = '\bmodule\s+rhift\s*::\s*pal\s*::\s*(os|kernel32)\b'; Allowed = { $rel -like 'src/pal/win32/*' -or $rel -like 'src/pal/posix/*' } },
        @{ Why = 'compile-time source / exec / name splicing'; Re = '\$(include|exec|embed|eval|evaltype)\b'; Allowed = { $false } },
        @{ Why = 'compiler builtin outside src/pal/'; Re = '\$\$'; Allowed = $inPal },
        # Generated API bindings (COM slots / Vulkan PFNs) are backend-private: declared only in the API's own backend
        # dir, imported only by backend code.
        @{ Why = 'rhift::backend::d3d12 module outside src/backend/d3d12/'; Re = '\bmodule\s+rhift\s*::\s*backend\s*::\s*d3d12\b'; Allowed = { $rel -like 'src/backend/d3d12/*' } },
        @{ Why = 'rhift::backend::vulkan module outside src/backend/vulkan/'; Re = '\bmodule\s+rhift\s*::\s*backend\s*::\s*vulkan\b'; Allowed = { $rel -like 'src/backend/vulkan/*' } },
        @{ Why = 'generated binding module imported outside src/backend/'; Re = '\bimport\b[^;]*\bbackend\s*::\s*(d3d12|vulkan)\s*::\s*gen\b'; Allowed = { $rel -like 'src/backend/*' } },
        # ABI paths validate host input with explicit code: contracts trap in safe builds and vanish under --safe=no.
        # H.2e: every src/ file (src/core + src/pal are reached from ABI entries too).
        @{ Why = 'contract / `!!` (explicit checks only: never-abort.md)'; Re = '@require\b|@ensure\b|\[&(in|out|inout)\]|!!'; Allowed = { $false } }
    )
    # H.2e ratchet (docs/architecture/never-abort.md): an int -> enum cast (traps on an out-of-range value in safe
    # builds) or `unreachable` (trap / UB) only with an entry in tools/never-abort-allow.txt. Enum names are
    # harvested from src/ itself, so a new enum is covered without editing this list.
    $listRules = @(
        @{ Id = 'enum-cast'; Why = 'int -> enum cast'; Re = $null },
        @{ Id = 'unreachable'; Why = '`unreachable`'; Re = '\bunreachable\b' }
    )
    $bad = [System.Collections.Generic.List[string]]::new()
    # Every file under src/, any extension: c3c compiles .c3i (and $include reads anything), so only .c3 sources and
    # the DLL's .def may exist there.
    $files = @(Get-ChildItem -LiteralPath "$root/src" -Recurse -File -Force)
    foreach ($f in $files) {
        if ($f.Extension -cnotin '.c3', '.def') { $bad.Add("$([System.IO.Path]::GetRelativePath($root, $f.FullName)): not a .c3 / .def file") }
    }
    $files = @($files | Where-Object Extension -ceq '.c3')
    if ($files.Count -lt 6) { throw "only $($files.Count) .c3 files under src/ (scan not understood)" }
    $blank = { param($m) [regex]::Replace($m.Value, '[^\n]', ' ') }
    $scan = foreach ($f in $files) {
        $raw = [System.IO.File]::ReadAllText($f.FullName)
        @{ Rel = [System.IO.Path]::GetRelativePath($root, $f.FullName).Replace('\', '/'); Raw = $raw
           Code = [regex]::Replace($raw, '/\*.*?\*/|//[^\n]*|"(?:\\.|[^"\\\n])*"|''(?:\\.|[^''\\\n])*''|`[^`]*`', $blank, 'Singleline') }
    }
    $enums = @($scan | ForEach-Object { [regex]::Matches($_.Code, '\benum\s+(\w+)') | ForEach-Object { $_.Groups[1].Value } } | Sort-Object -Unique)
    if ($enums.Count -lt 3) { throw "only $($enums.Count) enums harvested from src/ (scan not understood)" }
    $listRules[0].Re = '\(\s*(?:\w+\s*::\s*)*(?:' + ($enums -join '|') + ')\s*\)'
    # Allowlist: `path | rule | trimmed source line | reason` per line ('#' comments); reason required, every entry
    # must match a site (a stale entry is red, so the list only shrinks with the code).
    $allow = @{}
    foreach ($ln in [System.IO.File]::ReadAllLines("$root/tools/never-abort-allow.txt")) {
        if ($ln -match '^\s*(#|$)') { continue }
        $parts = @($ln -split ' \| ', 4)
        if ($parts.Count -ne 4 -or $parts[1] -notin $listRules.Id -or !$parts[3].Trim()) { $bad.Add("tools/never-abort-allow.txt: malformed entry (want 'path | rule | line | reason'): $ln"); continue }
        $allow["$($parts[0])|$($parts[1])|$($parts[2].Trim())"] = 0
    }
    foreach ($s in $scan) {
        $rel = $s.Rel; $raw = $s.Raw; $code = $s.Code
        foreach ($r in $rules) {
            if (& $r.Allowed) { continue }
            foreach ($m in [regex]::Matches($code, $r.Re)) {
                $line = $code.Substring(0, $m.Index).Split("`n").Count
                $bad.Add("${rel}:${line}: $($r.Why): $(($raw.Split("`n")[$line - 1]).Trim())")
            }
        }
        foreach ($r in $listRules) {
            foreach ($m in [regex]::Matches($code, $r.Re)) {
                $line = $code.Substring(0, $m.Index).Split("`n").Count
                $src = ($raw.Split("`n")[$line - 1]).Trim()
                $key = "$rel|$($r.Id)|$src"
                if ($allow.ContainsKey($key)) { $allow[$key]++ } else { $bad.Add("${rel}:${line}: $($r.Why) without a tools/never-abort-allow.txt entry: $src") }
            }
        }
    }
    foreach ($k in @($allow.Keys)) { if (!$allow[$k]) { $bad.Add("tools/never-abort-allow.txt: stale entry (no such site): $k") } }
    if ($bad) { throw "src/** rule violations:`n$($bad -join "`n")" }
}
Step 'build rhift static-lib + dll (no stdlib)' 300 {
    $start = [DateTime]::UtcNow
    $a = Get-Artifacts
    # Clean build: remove every gated artifact location first (Get-Artifacts contained each: under build/, or a
    # stray file directly in the repo root).
    foreach ($d in $a.Dirs) { if (Test-Path -LiteralPath $d) { Remove-Item -LiteralPath $d -Recurse -Force } }
    foreach ($f in $a.Strays) { if (Test-Path -LiteralPath $f) { Remove-Item -LiteralPath $f -Force } }
    C3 @('build', 'rhift'); C3 @('build', 'rhift-dll')
    Assert-Fresh @($a.Lib, $a.Dll, $a.ImpLib) $start
    foreach ($f in $a.Strays) { if (Test-Path -LiteralPath $f) { throw "build left stray $f (implib not redirected)" } }
    $script:dllName = $a.DllName; $script:impLib = $a.ImpLib; $script:dll = $a.Dll
    $lib = $a.Lib
    # Static lib must not embed /EXPORT (a host exe would re-export it); only the DLL exports, via rhift.def.
    $dirs = Invoke-Tool $msvc.Dumpbin @('/nologo', '/directives', $lib)
    # Positive control: the lib always carries /INCLUDE: directives (llvm.used: the panicfn global), so an empty
    # dump cannot pass.
    if ($dirs -notmatch '/INCLUDE:') { throw 'rhift.lib /directives shows no /INCLUDE: (dump not understood)' }
    if ($dirs -match '(?i)/EXPORT') { throw "rhift.lib embeds /EXPORT:`n$(($dirs -split "`n") -match '(?i)/EXPORT' -join "`n")" }
    Assert-Undef $lib
    $exports = Get-Exports $dll
    if (($exports -join ',') -ne 'rhift_get_api') { throw "rhift.dll exports [$($exports -join ', ')]; want [rhift_get_api]" }
    # No stdlib → no dbghelp (0.2's stdlib @init crash handler), no delay-load: kernel32 only.
    Assert-Imports $dll @('kernel32.dll')
    $script:lib = $lib
}
Step 'no-stdlib harness (PAL + language checks, safe + --safe=no -O3, own panic)' 300 {
    $a = Get-Artifacts
    foreach ($mode in @(@(), @('--safe=no', '-O3'))) {
        Remove-Artifacts @($a.NostdExe)
        $start = [DateTime]::UtcNow
        C3 (@('build', 'nostd') + $mode)
        Assert-Fresh @($a.NostdExe) $start
        Assert-Imports $a.NostdExe @('kernel32.dll')
        # Exit = failed-check count: accept any code here, then report the harness's own FAIL lines.
        $text = Invoke-Tool $a.NostdExe @() (Split-Path $a.NostdExe) @(0..255)
        if ($script:exitCode -or $text -notmatch 'nostd selftest: (\d+) checks, 0 failed' -or [int]$Matches[1] -lt (Floor 'nostd')) {
            $fails = @(($text -split "`r?`n") -match 'nostd FAIL|nostd selftest' | Select-Object -First 10)
            throw "nostd ($($mode -join ' ')) exit $($script:exitCode), want >= $(Floor 'nostd') checks, 0 failed:`n$($fails -join "`n")"
        }
    }
    # No-cwd DLL search: a loadable DLL planted in the cwd (cwd != exe dir) must not resolve by bare name.
    if (!$script:dll) { throw 'no rhift.dll to plant: build step failed' }
    $plant = Join-Path (Split-Path $a.NostdExe) 'cwdplant'
    Remove-Item -Recurse -Force $plant -ErrorAction SilentlyContinue
    New-Item -ItemType Directory -Force $plant | Out-Null
    Copy-Item $script:dll "$plant/rhift_planted.dll"
    $text = Invoke-Tool $a.NostdExe @((Resolve-Path "$plant/rhift_planted.dll").Path) $plant @(0..255)
    if ($script:exitCode -or $text -notmatch 'nostd cwd: 5 checks, 0 failed') {
        $fails = @(($text -split "`r?`n") -match 'nostd FAIL|nostd cwd' | Select-Object -First 5)
        throw "nostd cwd-plant exit $($script:exitCode):`n$($fails -join "`n")"
    }
    # Own panic (safe build): compiler-generated panics reach rhift::pal::panic::panic_fn, which logs then traps.
    Remove-Artifacts @($a.PanicExe)
    $start = [DateTime]::UtcNow
    C3 @('build', 'nostd-panic')
    Assert-Fresh @($a.PanicExe) $start
    foreach ($case in @(@{ Arg = 'c'; Want = 'rhift panic: @require "x > 0" violated' }, @{ Arg = 'b'; Want = 'rhift panic: Array index out of bounds' })) {
        $text = Invoke-Tool $a.PanicExe @($case.Arg) (Split-Path $a.PanicExe) @($trapExit)
        if ($text -notmatch [regex]::Escape($case.Want)) { throw "nostd-panic $($case.Arg) output lacks '$($case.Want)'" }
        $n = ([regex]::Matches($text, 'rhift panic:')).Count
        if ($n -ne 1) { throw "nostd-panic $($case.Arg): $n 'rhift panic:' messages, want exactly 1" }
    }
    # H.2c: a panic while one is in progress (in_panic set) traps at once, printing nothing.
    $text = Invoke-Tool $a.PanicExe @('r') (Split-Path $a.PanicExe) @($trapExit)
    if ($text -match 'rhift panic') { throw "nostd-panic r (re-entry) printed a message, want a silent trap: $($text.Trim())" }
    Remove-Artifacts @($a.NostdLib)
    $start = [DateTime]::UtcNow
    C3 @('build', 'nostd-lib')
    Assert-Fresh @($a.NostdLib) $start
    Assert-Undef $a.NostdLib  # whole PAL is live here (exported selftest), so this is the full kernel32 surface
    $script:nostdLib = $a.NostdLib
}
Step 'POSIX PAL cross-compiles (linux-x64, compile-only)' 180 {
    $dir = "$out/posix"; New-Item -ItemType Directory -Force -Path $dir | Out-Null
    # checks.c3 exports the selftest, which reaches every PAL function: without it c3c emits only what the
    # panic path uses, and most of the POSIX module would never be compiled to code.
    $src = @(Get-ChildItem -LiteralPath "$root/src" -Recurse -File -Filter '*.c3' | ForEach-Object FullName) +
        @("$root/tests/nostd/checks.c3")
    C3 (@('compile-only') + $src + @('--use-stdlib=no', '--panicfn', 'rhift::pal::panic::panic_fn', '--target',
        'linux-x64', '--emit-llvm')) $dir
    $os = "$dir/obj/linux-x64/rhift.pal.os.o"; $ir = "$dir/llvm/linux-x64/rhift.pal.os.ll"
    foreach ($f in $os, $ir) { if (!(Test-Path -LiteralPath $f -PathType Leaf)) { throw "no ${f}: POSIX os module not compiled" } }
    # IR, not the ELF string table (tail-merged: `write` hides inside `stderr_write`): every POSIX extern the
    # module declares must be called, i.e. the whole module was code-generated for linux-x64.
    $declared = @([regex]::Matches((Get-Content -LiteralPath $ir -Raw), '(?m)^declare [^@]*@(\w+)\(') | ForEach-Object { $_.Groups[1].Value })
    $want = @([regex]::Matches((Get-Content -LiteralPath "$root/src/pal/posix/os.c3" -Raw), '@cname\("(\w+)"\)') |
        ForEach-Object { $_.Groups[1].Value })
    if ($want.Count -lt 10) { throw "src/pal/posix/os.c3: only $($want.Count) @cname externs parsed" }
    $missing = @($want | Where-Object { $declared -cnotcontains $_ })
    if ($missing) { throw "rhift.pal.os.ll (linux-x64) does not call POSIX extern(s): $($missing -join ', ')" }
    if ($declared -ccontains 'QueryPerformanceCounter') { throw 'rhift.pal.os (linux-x64) is the Win32 module' }
    if (Test-Path -LiteralPath "$dir/obj/linux-x64/rhift.pal.kernel32.o") { throw 'kernel32 module compiled for linux-x64' }
}
Step 'module isolation backstop (windows-x64 IR: non-PAL modules reach no OS symbol)' 180 {
    # Structural, not textual: compile src/** exactly as rhift.lib does (every file c3c would take, so .c3i too)
    # to per-module IR, then every symbol a non-PAL module references (declare / external global) must be an LLVM
    # intrinsic or defined by a Rhift module other than the OS ones (rhift.pal.os / rhift.pal.kernel32). An OS
    # call smuggled past the src scan ($include, .c3i, alias, contract, ...) shows up here as a declare.
    $dir = "$out/isolation"; New-Item -ItemType Directory -Force -Path $dir | Out-Null
    $src = @(Get-ChildItem -LiteralPath "$root/src" -Recurse -File -Force | Where-Object Extension -cin '.c3', '.c3i' |
        ForEach-Object FullName)
    C3 (@('compile-only') + $src + @('--use-stdlib=no', '--panicfn', 'rhift::pal::panic::panic_fn', '--target',
        'windows-x64', '--emit-llvm')) $dir
    $irDir = "$dir/llvm/windows-x64"
    $ir = @{}
    foreach ($f in @(Get-ChildItem -LiteralPath $irDir -File -Filter '*.ll')) { $ir[$f.BaseName] = [System.IO.File]::ReadAllText($f.FullName) }
    # Modules declared by src/pal files = the PAL; a module name also declared outside src/pal would hide there.
    $palMods = @{}; $otherMods = @{}
    foreach ($f in @(Get-ChildItem -LiteralPath "$root/src" -Recurse -File -Force | Where-Object Extension -cin '.c3', '.c3i')) {
        $rel = [System.IO.Path]::GetRelativePath($root, $f.FullName).Replace('\', '/')
        $code = [regex]::Replace([System.IO.File]::ReadAllText($f.FullName), '/\*.*?\*/|//[^\n]*', ' ', 'Singleline')
        foreach ($m in [regex]::Matches($code, '\bmodule\s+([\w:\s]+?)\s*(?:@|<|;)')) {
            $name = ($m.Groups[1].Value -replace '\s', '') -replace '::', '.'
            if ($rel -like 'src/pal/*') { $palMods[$name] = 1 } else { $otherMods[$name] = 1 }
        }
    }
    $mixed = @($otherMods.Keys | Where-Object { $palMods.ContainsKey($_) })
    if ($mixed) { throw "module(s) declared both in and outside src/pal/: $($mixed -join ', ')" }
    foreach ($want in 'rhift', 'rhift.core.text', 'rhift.core.handle', 'rhift.backend.none', 'rhift.pal', 'rhift.pal.os') {
        if (!$ir.ContainsKey($want)) { throw "no $want.ll in $irDir (isolation compile not understood)" }
    }
    $osMods = @('rhift.pal.os', 'rhift.pal.kernel32')
    $defined = @{}
    foreach ($mod in $ir.Keys) {
        if ($osMods -ccontains $mod) { continue }
        foreach ($m in [regex]::Matches($ir[$mod], '(?m)^define [^@]*@("[^"]+"|[\w.$]+)\(|^@("[^"]+"|[\w.$]+) = (?!external)')) {
            $defined["$($m.Groups[1].Value)$($m.Groups[2].Value)".Trim('"')] = $mod
        }
    }
    $bad = [System.Collections.Generic.List[string]]::new()
    $checked = 0
    foreach ($mod in $ir.Keys) {
        if ($palMods.ContainsKey($mod)) { continue }
        if (!$otherMods.ContainsKey($mod)) { $bad.Add("$mod.ll: module not declared by any src/ file outside src/pal/"); continue }
        $checked++
        foreach ($m in [regex]::Matches($ir[$mod], '(?m)^declare [^@]*@("[^"]+"|[\w.$]+)\(|^@("[^"]+"|[\w.$]+) = external ')) {
            $sym = "$($m.Groups[1].Value)$($m.Groups[2].Value)".Trim('"')
            if ($sym -clike 'llvm.*' -or $defined.ContainsKey($sym)) { continue }
            $bad.Add("${mod}: references $sym (not a non-OS Rhift symbol)")
        }
    }
    if ($checked -lt 2) { throw "only $checked non-PAL module(s) in the IR (rhift, rhift.core.text expected)" }
    if ($bad) { throw "module isolation:`n$($bad -join "`n")" }
}
foreach ($mode in @(@{ Name = 'safe'; Args = @() }, @{ Name = '--safe=no -O3'; Args = @('--safe=no', '-O3') })) {
    Step "C3 tests, stdlib runner over no-stdlib src ($($mode.Name))" 300 {
        Get-Artifacts | Out-Null  # contains every project.json output (test target included) before building
        $text = C3 (@('test', 'test') + $mode.Args)
        if ($text -notmatch 'Test Result: PASSED: (\d+) passed, 0 failed' -or [int]$Matches[1] -lt (Floor 'c3_unit_tests')) {
            throw "test runner did not report PASSED with >= $(Floor 'c3_unit_tests') tests (H.1 D3 floor)"
        }
    }
}
Step 'C ABI test via rhift.h (cl /std:c11 /W4 /WX /MT, no extra libs): static + DLL' 180 {
    Assert-Built
    # Static host, documented link line: rhift.lib only.
    $exe = Build-Cl 'abi_test_mt' 'abi_test.c' @('/MT') @($lib)
    Assert-AbiTest $exe
    Assert-Imports $exe @('kernel32.dll')
    $e = Get-Exports $exe
    if ($e) { throw "static host exe re-exports [$($e -join ', ')]; want none" }
    # DLL host: imports rhift.dll + kernel32 only.
    $exe = Build-Cl 'abi_test_dll' 'abi_test.c' @('/MT', '/DRHIFT_DLL') @($impLib)
    Copy-Item -LiteralPath $dll -Destination (Split-Path $exe) -Force
    Assert-AbiTest $exe
    Assert-Imports $exe @('kernel32.dll', $dllName)
}
# H.2e never-abort: host-allocator failure sweep (RHIFT_TEST_ALLOC_SWEEP=1; docs/architecture/never-abort.md). Every
# allocation call of each scenario fails once alone and once with all later calls: status only (first deviation =
# OUT_OF_MEMORY), no trap, allocs == frees. abi_test (NONE) on the safe lib and on a --safe=no -O3 lib (UB instead of
# traps); gpu resource + command + queue on D3D12 WARP (live-object check clean per run); -Sweep adds gpu pipeline +
# present (own Win32 window; no interactive desktop: the test's SKIP line, reported). Floors = run counts.
function Assert-Sweep([string]$exe, [string]$test, [string]$key) {
    $text = Invoke-Tool $exe @() (Split-Path $exe) @(0..255)
    if ($test -eq 'gpu_present' -and !$script:exitCode -and $text -match 'SKIP present: no interactive desktop' -and $text -notmatch 'alloc sweep') {
        Write-Host "       SKIP $test alloc sweep: no interactive desktop"
        return
    }
    if ($script:exitCode -or $text -notmatch "$test alloc sweep: (\d+) runs, 0 failed" -or [int]$Matches[1] -lt (Floor $key)) {
        $fails = @(($text -split "`r?`n") -match 'FAIL|alloc sweep' | Select-Object -First 15)
        throw "$(Split-Path $exe -Leaf) exit $($script:exitCode), want '$test alloc sweep: >= $(Floor $key) runs, 0 failed':`n$($fails -join "`n")"
    }
    Write-Host "       $test alloc sweep ($(Split-Path $exe -Leaf)): $($Matches[1]) runs, 0 failed"
}
$sweepWhat = if ($Sweep) { 'full: abi_test safe + --safe=no -O3; gpu resource + command + queue + pipeline + present on D3D12 WARP' }
             else { 'subset: abi_test safe + --safe=no -O3; gpu resource + command + queue on D3D12 WARP; -Sweep: + pipeline + present' }
Step "host-allocator failure sweep ($sweepWhat)" $(if ($Sweep) { 1500 } else { 900 }) {
    Assert-Built
    $saved = @{}; foreach ($n in 'RHIFT_TEST_ALLOC_SWEEP', 'RHIFT_TEST_SWEEP_VERBOSE', 'RHIFT_TEST_ADAPTER', 'RHIFT_TEST_BACKEND', 'RHIFT_TEST_INSTANCE_FLAGS', 'RHIFT_TEST_DEVICE_FLAGS') { $saved[$n] = [Environment]::GetEnvironmentVariable($n) }
    try {
        $env:RHIFT_TEST_ALLOC_SWEEP = '1'; $env:RHIFT_TEST_SWEEP_VERBOSE = $null
        $env:RHIFT_TEST_INSTANCE_FLAGS = $null; $env:RHIFT_TEST_DEVICE_FLAGS = $null
        Assert-Sweep (Build-Cl 'abi_sweep_mt' 'abi_test.c' @('/MT') @($lib)) 'abi_test' 'alloc_sweep_abi'
        $unsafeDir = "$out/unsafe"
        $start = [DateTime]::UtcNow
        C3 @('build', 'rhift', '--safe=no', '-O3', '--output-dir', $unsafeDir)
        $unsafeLib = "$unsafeDir/$(Split-Path $lib -Leaf)"
        Assert-Fresh @($unsafeLib) $start
        Assert-Sweep (Build-Cl 'abi_sweep_unsafe' 'abi_test.c' @('/MT') @($unsafeLib)) 'abi_test' 'alloc_sweep_abi'
        $env:RHIFT_TEST_BACKEND = 'd3d12'; $env:RHIFT_TEST_ADAPTER = 'warp'
        $gpu = @('resource', 'command', 'queue') + $(if ($Sweep) { @('pipeline', 'present') } else { @() })
        foreach ($t in $gpu) {
            $libs = @($lib) + $(if ($t -eq 'present') { @('user32.lib') } else { @() })
            Assert-Sweep (Build-Cl "gpu_sweep_$t" "gpu/$t.c" @('/MT') $libs) "gpu_$t" "alloc_sweep_gpu_$t"
        }
    } finally {
        foreach ($n in $saved.Keys) { [Environment]::SetEnvironmentVariable($n, $saved[$n]) }
    }
}
# M1 1.1: rhift.h as C++ (Vortex). RHIFT_STATIC_ASSERT / RHIFT_ALIGNOF pick static_assert / alignof under C++.
Step 'rhift.h as C++ (cl /TP /std:c++17 + /std:c++20 /W4 /WX, static lib)' 180 {
    Assert-Built
    foreach ($std in 'c++17', 'c++20') {
        $tag = $std -replace '\+', 'p'
        $exe = Build-Cl "abi_cpp_$tag" 'abi_cpp.cpp' @('/MT') @($lib) @('/TP', "/std:$std", '/EHsc', '/Zc:__cplusplus')
        $text = Invoke-Tool $exe @() (Split-Path $exe) @(0..255)
        $want = $std.Substring(3)
        if ($script:exitCode -or $text -notmatch "abi_cpp: C\+\+$want, (\d+) checks, 0 failed" -or [int]$Matches[1] -lt 9) {
            throw "abi_cpp ($std) exit $($script:exitCode), want C++$want >= 9 checks, 0 failed: $($text.Trim())"
        }
    }
}
# M1 1.1: GPU suite on WARP (software adapter: same results on every Windows box; instance_create still probes the
# hardware adapters' type). RHIFT_TEST_ADAPTER pinned for the run only. DEBUG must be on when the debug layer
# (Graphics Tools, System32 d3d12SDKLayers.dll) is installed, so the live-object check is proven; without it the suite
# runs non-DEBUG and the step prints SKIP (doc Verification plan). -Hardware: same suite again on the first hardware
# adapter (local opt-in, RTX 5090 here). H0b barrier models: device / command / golden / present print the run's model;
# default runs must be enhanced (WARP: enhanced, or legacy + SKIP line when the adapter lacks it); command + golden +
# present (static) run again under RHIFT_TEST_DEVICE_FLAGS=legacy_barriers and must be legacy (same floors + goldens).
Step 'GPU device + queue + resource + pipeline + command + golden + limits + present tests on D3D12 WARP (+ -Hardware: first hw adapter), debug layer when installed: static + DLL, enhanced + legacy barriers' 360 {
    Assert-Built
    $layer = Test-Path -LiteralPath "$env:SystemRoot/System32/d3d12SDKLayers.dll" -PathType Leaf
    $adapters = @('warp') + $(if ($Hardware) { @('hw') } else { @() })
    $saved = @{}; foreach ($n in 'RHIFT_TEST_ADAPTER', 'RHIFT_TEST_BACKEND', 'RHIFT_GOLDEN_RECORD', 'RHIFT_TEST_INSTANCE_FLAGS', 'RHIFT_TEST_DEVICE_FLAGS') { $saved[$n] = [Environment]::GetEnvironmentVariable($n) }
    try {
        $env:RHIFT_TEST_BACKEND = 'd3d12'; $env:RHIFT_TEST_INSTANCE_FLAGS = $null # H0e toggles: own step below
        $env:RHIFT_GOLDEN_RECORD = $null # 1.11: record mode never runs in the gate (it would let a missing golden pass)
        # Per-test floors (checks per adapter run) so a gutted test cannot pass; tests are tests/c/gpu/<Test>.c.
        # 1.10 present: the test makes its own Win32 window (user32, test code only); without an interactive desktop
        # it prints SKIP + "device skipped", accepted for present alone (and reported).
        foreach ($tst in @(@{ Test = 'device'; Floor = 210; Model = $true }, @{ Test = 'queue'; Floor = 580 }, @{ Test = 'resource'; Floor = 191 }, @{ Test = 'pipeline'; Floor = 140 },
                           @{ Test = 'command'; Floor = 279; Model = $true; Legacy = $true }, @{ Test = 'golden'; Floor = 646; Model = $true; Legacy = $true }, @{ Test = 'limits'; Floor = 204 },
                           @{ Test = 'present'; Floor = 3331; Model = $true; Legacy = $true; Libs = @('user32.lib'); Imports = @('user32.dll') })) {
            $extraLibs = @($tst.Libs | Where-Object { $_ }); $extraImports = @($tst.Imports | Where-Object { $_ })
            foreach ($v in @(@{ Name = "gpu_$($tst.Test)_mt"; Cl = @('/MT'); Link = @($lib) + $extraLibs },
                             @{ Name = "gpu_$($tst.Test)_dll"; Cl = @('/MT', '/DRHIFT_DLL'); Link = @($impLib) + $extraLibs })) {
                $exe = Build-Cl $v.Name "gpu/$($tst.Test).c" $v.Cl $v.Link
                if ($v.Name -like '*_dll') { Copy-Item -LiteralPath $dll -Destination (Split-Path $exe) -Force }
                $runs = @(foreach ($a in $adapters) {
                    @{ A = $a; Flags = '' }
                    if ($tst.Legacy -and $v.Name -like '*_mt') { @{ A = $a; Flags = 'legacy_barriers' } }
                })
                foreach ($r in $runs) {
                    $a = $r.A
                    $env:RHIFT_TEST_ADAPTER = $a; $env:RHIFT_TEST_DEVICE_FLAGS = $(if ($r.Flags) { $r.Flags } else { $null })
                    $runName = "$($v.Name), $a$(if ($r.Flags) { ", $($r.Flags)" })"
                    $text = Invoke-Tool $exe @() (Split-Path $exe) @(0..255)
                    if ($tst.Test -eq 'present' -and !$script:exitCode -and $text -match 'SKIP present: no interactive desktop' -and
                        $text -match "gpu_present: \d+ checks, 0 failed \(backend d3d12, adapter $a, debug (on|off), device skipped, 0 errors") {
                        Write-Host "       SKIP present ($runName): no interactive desktop"
                        continue
                    }
                    $ok = !$script:exitCode -and
                        $text -match "gpu_$($tst.Test): (\d+) checks, 0 failed \(backend d3d12, adapter $a, debug (on|off), device ran, 0 errors" -and
                        [int]$Matches[1] -ge $tst.Floor
                    $debug = $ok -and $Matches[2] -eq 'on'
                    if ($ok -and $layer -and !$debug) { $ok = $false }
                    if ($ok -and $debug -and $text -notmatch 'live-object check: 0 leaked') { $ok = $false }
                    if ($ok -and $tst.Test -eq 'golden' -and $text -notmatch 'goldens 17 compared, 0 recorded') { $ok = $false }
                    if ($ok -and $tst.Test -eq 'present' -and $text -notmatch 'goldens 1 compared') { $ok = $false }
                    # H0b: the run's barrier model (else both runs could silently be one model).
                    $model = if ($text -match 'barrier model: (enhanced|legacy)') { $Matches[1] } else { 'none' }
                    $wantModel = if ($r.Flags) { 'legacy' } else { 'enhanced' }
                    $warpSkip = !$r.Flags -and $a -eq 'warp' -and $model -eq 'legacy' -and $text -match 'SKIP enhanced barriers'
                    if ($ok -and $tst.Model -and $model -ne $wantModel -and !$warpSkip) { $ok = $false }
                    if (!$ok) {
                        $lines = @(($text -split "`r?`n") -match "FAIL|ERROR|SKIP|barrier model|gpu_$($tst.Test)" | Select-Object -First 15)
                        throw "$runName exit $($script:exitCode), want >= $($tst.Floor) checks, 0 failed, 0 errors, device ran, debug on when the layer is installed (layer: $layer), live check clean$(if ($tst.Model) { ", barrier model $wantModel" }):`n$($lines -join "`n")"
                    }
                    if ($tst.Model -and $warpSkip) { Write-Host "       SKIP enhanced barriers ($runName): WARP lacks OPTIONS12.EnhancedBarriersSupported" }
                    if (!$debug) { Write-Host "       SKIP debug checks ($runName): debug layer not installed" }
                }
                if ($v.Name -like '*_mt') { Assert-Imports $exe (@('kernel32.dll') + $extraImports) }
                else { Assert-Imports $exe (@('kernel32.dll', $dllName) + $extraImports) }
            }
        }
        # 1.10 manual demo (tests/c/demo/triangle_window.c, run by tools/demo.ps1): compiled + import-checked, never run.
        $exe = Build-Cl 'demo_triangle_window' 'demo/triangle_window.c' @('/MT') @($lib, 'user32.lib')
        Assert-Imports $exe @('kernel32.dll', 'user32.dll')
        # H.2c (R135): the demo loads blobs through gpu_blob.h (sha256 vs gpu_shaders.h). `blobs` mode: committed
        # blobs verify; a copy of tests/c + the blob dir with every blob byte-flipped (gpu_blob.h finds blobs next
        # to its own __FILE__) is refused with gpu_blob's sha256 FAIL line, exit 1.
        $text = Invoke-Tool $exe @('blobs') (Split-Path $exe)
        if ($text -notmatch 'demo blobs: 4 of 4 verified') { throw "demo blobs: committed blobs not verified:`n$($text.Trim())" }
        $tamper = "$out/demo_tamper"
        foreach ($d in 'tests/c/demo', 'tests/c/gpu', 'tests/gpu/shaders/out') {
            New-Item -ItemType Directory -Force -Path "$tamper/$d" | Out-Null
            Copy-Item -Path "$root/$d/*" -Destination "$tamper/$d" -Force
        }
        $blobs = @(Get-ChildItem -LiteralPath "$tamper/tests/gpu/shaders/out" -File | Where-Object Extension -cin '.dxil', '.spv')
        if ($blobs.Count -lt 4) { throw "demo tamper: only $($blobs.Count) blobs copied" }
        foreach ($b in $blobs) {
            $bytes = [System.IO.File]::ReadAllBytes($b.FullName); $bytes[[int]($bytes.Length / 2)] = $bytes[[int]($bytes.Length / 2)] -bxor 1
            [System.IO.File]::WriteAllBytes($b.FullName, $bytes)
        }
        $dir = "$tamper/build"; New-Item -ItemType Directory -Force -Path $dir | Out-Null
        Invoke-Tool $msvc.Cl (@('/nologo', '/std:c11', '/W4', '/WX', "/I$root/include", '/MT', "/Fo$dir/", "/Fe$dir/demo_tamper.exe",
            "$tamper/tests/c/demo/triangle_window.c", '/link') + $msvc.LibPaths + @($lib, 'user32.lib')) | Out-Null
        $text = Invoke-Tool "$dir/demo_tamper.exe" @('blobs') $dir @(0..255)
        if ($script:exitCode -ne 1 -or $text -notmatch 'gpu_blob: FAIL .* sha256' -or $text -notmatch 'demo blobs: 0 of 4 verified') {
            throw "demo blobs: tampered copy not refused (exit $($script:exitCode)):`n$($text.Trim())"
        }
    } finally {
        foreach ($n in $saved.Keys) { [Environment]::SetEnvironmentVariable($n, $saved[$n]) }
    }
}
# V trailing lane VK-1.1 / VK-1.2 / VK-1.5a / VK-1.7 / VK-1.8 / VK-1.10: the same GPU suite (device + queue + resource + pipeline + command + golden + present) on Vulkan. Windows has no software Vulkan ICD (no lavapipe build), so it
# runs only under -Hardware (first hardware device; RTX 5090 here); the gate's software Vulkan coverage is the Linux
# suite's lavapipe step. DEBUG must be on when the SDK registers VK_LAYER_KHRONOS_validation (HKLM ExplicitLayers);
# without the layer the suite runs non-DEBUG (own-count leak check only) and the step prints SKIP for debug.
if (!$Hardware) { Write-Host 'SKIP        GPU device + queue + resource + pipeline + command + golden + limits + present tests on Vulkan (Windows): no software Vulkan ICD; runs under -Hardware' }
else {
    Step 'GPU device + queue + resource + pipeline + command + golden + limits + present tests on Vulkan, first hw adapter (validation layer when installed): static + DLL' 180 {
        Assert-Built
        if (!(Test-Path -LiteralPath "$env:SystemRoot/System32/vulkan-1.dll" -PathType Leaf)) { throw 'no System32 vulkan-1.dll (Vulkan loader): -Hardware needs a Vulkan driver' }
        $key = 'HKLM:\SOFTWARE\Khronos\Vulkan\ExplicitLayers'
        $layer = (Test-Path -LiteralPath $key) -and [bool](@((Get-Item -LiteralPath $key).GetValueNames()) |
            Where-Object { $_ -like '*VkLayer_khronos_validation.json' -and (Test-Path -LiteralPath $_ -PathType Leaf) })
        $saved = @{}; foreach ($n in 'RHIFT_TEST_ADAPTER', 'RHIFT_TEST_BACKEND', 'VK_KHRONOS_VALIDATION_VALIDATE_SYNC', 'RHIFT_GOLDEN_RECORD', 'RHIFT_TEST_INSTANCE_FLAGS', 'RHIFT_TEST_DEVICE_FLAGS') { $saved[$n] = [Environment]::GetEnvironmentVariable($n) }
        try {
            $env:RHIFT_TEST_DEVICE_FLAGS = $null # H0b: LEGACY_BARRIERS has no Vulkan effect (abi + device tests cover acceptance)
            # VK-1.8 synchronization validation on too; H0e: through RHIFT_INSTANCE_FLAG_SYNC_VALIDATION (the tests OR it
            # into every DEBUG instance), never the layer's env form (cleared so it cannot stand in for the flag).
            $env:RHIFT_TEST_BACKEND = 'vulkan'; $env:RHIFT_TEST_ADAPTER = 'hw'; $env:VK_KHRONOS_VALIDATION_VALIDATE_SYNC = $null
            $env:RHIFT_TEST_INSTANCE_FLAGS = $(if ($layer) { 'sync_validation' } else { $null })
            $env:RHIFT_GOLDEN_RECORD = $null # record mode never runs in the gate (it would let a missing golden pass)
            # Per-test floors (checks per run), as the D3D12 step; VK-1.2 added queue.c, VK-1.5a resource.c, VK-1.7 pipeline.c, VK-1.8 command.c + golden.c (the D3D12 goldens),
            # VK-1.10 present.c (own Win32 window, same golden as D3D12; SKIP without an interactive desktop, as the D3D12 step).
            foreach ($tst in @(@{ Test = 'device'; Floor = 142 }, @{ Test = 'queue'; Floor = 581 }, @{ Test = 'resource'; Floor = 192 }, @{ Test = 'pipeline'; Floor = 140 }, @{ Test = 'command'; Floor = 279 }, @{ Test = 'golden'; Floor = 645 }, @{ Test = 'limits'; Floor = 204 },
                               @{ Test = 'present'; Floor = 2328; Libs = @('user32.lib'); Imports = @('user32.dll') })) {
                $extraLibs = @($tst.Libs | Where-Object { $_ }); $extraImports = @($tst.Imports | Where-Object { $_ })
                foreach ($v in @(@{ Name = "gpu_$($tst.Test)_vk_mt"; Cl = @('/MT'); Link = @($lib) + $extraLibs },
                                 @{ Name = "gpu_$($tst.Test)_vk_dll"; Cl = @('/MT', '/DRHIFT_DLL'); Link = @($impLib) + $extraLibs })) {
                    $exe = Build-Cl $v.Name "gpu/$($tst.Test).c" $v.Cl $v.Link
                    if ($v.Name -like '*_dll') { Copy-Item -LiteralPath $dll -Destination (Split-Path $exe) -Force }
                    $text = Invoke-Tool $exe @() (Split-Path $exe) @(0..255)
                    if ($tst.Test -eq 'present' -and !$script:exitCode -and $text -match 'SKIP present: no interactive desktop' -and
                        $text -match 'gpu_present: \d+ checks, 0 failed \(backend vulkan, adapter hw, debug (on|off), device skipped, 0 errors') {
                        Write-Host "       SKIP present ($($v.Name)): no interactive desktop"
                        continue
                    }
                    $ok = !$script:exitCode -and
                        $text -match "gpu_$($tst.Test): (\d+) checks, 0 failed \(backend vulkan, adapter hw, debug (on|off), device ran, 0 errors" -and
                        [int]$Matches[1] -ge $tst.Floor
                    $debug = $ok -and $Matches[2] -eq 'on'
                    if ($ok -and $layer -and !$debug) { $ok = $false }
                    if ($ok -and $text -notmatch 'live-object check: 0 leaked \(own counts') { $ok = $false }
                    if ($ok -and $tst.Test -eq 'golden' -and $text -notmatch 'goldens 17 compared, 0 recorded') { $ok = $false }
                    if ($ok -and $tst.Test -eq 'present' -and $text -notmatch 'goldens 1 compared') { $ok = $false }
                    if ($ok -and $text -notmatch 'live-object check: 0 leaked \(own counts \+ validation layer\)' -and $debug) { $ok = $false }
                    if ($ok -and $debug -and $text -notmatch 'rhift vulkan: synchronization validation on') { $ok = $false }
                    if (!$ok) {
                        $lines = @(($text -split "`r?`n") -match "FAIL|ERROR|SKIP|gpu_$($tst.Test)" | Select-Object -First 15)
                        throw "$($v.Name) exit $($script:exitCode), want >= $($tst.Floor) checks, 0 failed, 0 errors, device ran, debug on when the layer is registered (layer: $layer), live check clean:`n$($lines -join "`n")"
                    }
                    if (!$debug) { Write-Host "       SKIP debug checks ($($v.Name)): validation layer not registered" }
                    if ($v.Name -like '*_mt') { Assert-Imports $exe (@('kernel32.dll') + $extraImports) }
                    else { Assert-Imports $exe (@('kernel32.dll', $dllName) + $extraImports) }
                }
            }
        } finally {
            foreach ($n in $saved.Keys) { [Environment]::SetEnvironmentVariable($n, $saved[$n]) }
        }
    }
}
# H0e: one small test (command.c: copies, barriers, draws) under RHIFT_INSTANCE_FLAG_GPU_VALIDATION: D3D12 GPU-based
# validation, Vulkan GPU-AV (+ sync validation). Needs the debug / validation layer (else SKIP); the toggle's INFO line
# proves the flag reached the backend. H.2f: D3D12 WARP runs GBV too (~2 s: every gate); -Hardware adds the first
# hardware adapter on both backends.
$script:gbvSkipped = $false
Step "GPU validation (D3D12 GBV on WARP$(if ($Hardware) { ' + hw, Vulkan GPU-AV on hw' })) run of tests/c/gpu/command.c: static$(if ($AllowNoDebugLayer) { ' [-AllowNoDebugLayer: rows may SKIP]' })" 300 {
    Assert-Built
    $saved = @{}; foreach ($n in 'RHIFT_TEST_ADAPTER', 'RHIFT_TEST_BACKEND', 'VK_KHRONOS_VALIDATION_VALIDATE_SYNC', 'RHIFT_GOLDEN_RECORD', 'RHIFT_TEST_INSTANCE_FLAGS', 'RHIFT_TEST_DEVICE_FLAGS') { $saved[$n] = [Environment]::GetEnvironmentVariable($n) }
    try {
        $exe = Build-Cl 'gpu_command_gpuval_mt' 'gpu/command.c' @('/MT') @($lib)
        $env:VK_KHRONOS_VALIDATION_VALIDATE_SYNC = $null; $env:RHIFT_GOLDEN_RECORD = $null
        $key = 'HKLM:\SOFTWARE\Khronos\Vulkan\ExplicitLayers'
        $d3dLayer = Test-Path -LiteralPath "$env:SystemRoot/System32/d3d12SDKLayers.dll" -PathType Leaf
        # H0b: D3D12 GBV under both barrier models (enhanced = hw default; legacy = LEGACY_BARRIERS). WARP's default
        # model is not pinned (a WARP without enhanced barriers runs legacy: the D3D12 step's SKIP rule).
        $gbv = 'rhift d3d12: GPU-based validation on'
        $runs = @(
            @{ Adapter = 'warp'; Backend = 'd3d12'; Flags = 'gpu_validation'; Line = $gbv; Layer = $d3dLayer; DevFlags = $null },
            @{ Adapter = 'warp'; Backend = 'd3d12'; Flags = 'gpu_validation'; Line = $gbv; Layer = $d3dLayer;
               DevFlags = 'legacy_barriers'; Model = 'barrier model: legacy' })
        if ($Hardware) {
            $runs += @(
                @{ Adapter = 'hw'; Backend = 'd3d12'; Flags = 'gpu_validation'; Line = $gbv; Layer = $d3dLayer;
                   DevFlags = $null; Model = 'barrier model: enhanced' },
                @{ Adapter = 'hw'; Backend = 'd3d12'; Flags = 'gpu_validation'; Line = $gbv; Layer = $d3dLayer;
                   DevFlags = 'legacy_barriers'; Model = 'barrier model: legacy' },
                @{ Adapter = 'hw'; Backend = 'vulkan'; Flags = 'gpu_validation,sync_validation'; Line = 'rhift vulkan: GPU-assisted validation on';
                   Layer = (Test-Path -LiteralPath $key) -and [bool](@((Get-Item -LiteralPath $key).GetValueNames()) |
                       Where-Object { $_ -like '*VkLayer_khronos_validation.json' -and (Test-Path -LiteralPath $_ -PathType Leaf) }) })
        }
        $ran = @{ d3d12 = 0; vulkan = 0 }
        foreach ($r in $runs) {
            if (!$r.Layer) { Write-Host "       SKIP GPU validation ($($r.Backend), $($r.Adapter)): debug / validation layer not installed"; continue }
            $ran[$r.Backend]++
            $env:RHIFT_TEST_ADAPTER = $r.Adapter
            $env:RHIFT_TEST_BACKEND = $r.Backend; $env:RHIFT_TEST_INSTANCE_FLAGS = $r.Flags; $env:RHIFT_TEST_DEVICE_FLAGS = $r.DevFlags
            $text = Invoke-Tool $exe @() (Split-Path $exe) @(0..255)
            $ok = !$script:exitCode -and
                $text -match "gpu_command: (\d+) checks, 0 failed \(backend $($r.Backend), adapter $($r.Adapter), debug on, device ran, 0 errors" -and
                [int]$Matches[1] -ge 279 -and $text -match [regex]::Escape($r.Line) -and $text -match 'live-object check: 0 leaked' -and
                (!$r.Model -or $text -match [regex]::Escape($r.Model))
            if (!$ok) {
                $lines = @(($text -split "`r?`n") -match 'FAIL|ERROR|SKIP|gpu_command|validation|barrier model' | Select-Object -First 15)
                throw "gpu_command ($($r.Backend), $($r.Adapter), $($r.Flags), device flags '$($r.DevFlags)') exit $($script:exitCode), want >= 279 checks, 0 failed, 0 errors, debug on, '$($r.Line)', live check clean$(if ($r.Model) { ", '$($r.Model)'" }):`n$($lines -join "`n")"
            }
        }
        # H.3i (h1 D2 pattern): a backend whose every row SKIPs proved nothing: red unless the caller opts in. At
        # least one D3D12 row must run; under -Hardware the Vulkan row too (review: a Vulkan-only run went green).
        $missing = @(@('d3d12') + @(if ($Hardware) { 'vulkan' }) | Where-Object { !$ran[$_] })
        if ($missing) {
            $what = "no $($missing -join ' / ') GPU validation row ran (every row SKIPped: no D3D12 debug layer d3d12SDKLayers.dll / Vulkan validation layer)"
            if (!$AllowNoDebugLayer) { throw "${what}: install Graphics Tools (Windows optional feature) / the Vulkan SDK layer, or pass -AllowNoDebugLayer" }
            $script:gbvSkipped = $true
            Write-Host "       SKIP GPU validation: $what, accepted by -AllowNoDebugLayer"
        }
    } finally {
        foreach ($n in $saved.Keys) { [Environment]::SetEnvironmentVariable($n, $saved[$n]) }
    }
}
Step 'no process-wide handler (SetUnhandledExceptionFilter before/after: static, PAL lib, DLL)' 180 {
    Assert-Built; Assert-Nostd
    $exe = Build-Cl 'filter_static' 'filter_check.c' @('/MT') @($lib)
    Assert-Run $exe 'filter_check: static link + calls leave the unhandled-exception filter untouched'
    # Whole PAL + no-stdlib checks linked into a plain /MT C host, no extra libs, run from C.
    $exe = Build-Cl 'filter_selftest' 'filter_check.c' @('/MT', '/DRHIFT_SELFTEST') @($nostdLib)
    Assert-Run $exe 'filter_check: static link + calls leave the unhandled-exception filter untouched'
    Assert-Imports $exe @('kernel32.dll')
    $exe = Build-Cl 'filter_dll' 'filter_check.c' @('/MT', '/DRHIFT_DLL') @()
    Copy-Item -LiteralPath $dll -Destination (Split-Path $exe) -Force
    Assert-Run $exe 'filter_check: dll load + call leave the unhandled-exception filter untouched'
}
Step 'C3-host link (C3 program + own stdlib + rhift_nostd.lib)' 180 {
    Assert-Nostd
    $dir = "$out/c3host"; New-Item -ItemType Directory -Force -Path $dir | Out-Null
    C3 @('compile', "$root/tests/c3host/main.c3", '-o', "$dir/c3host", '--wincrt=static', '--no-headers',
        '-z', $nostdLib)
    # Linked by full path (no -L/-l search); still assert it bound the static lib, never the DLL import lib.
    $d = Get-Dependents-Bounded "$dir/c3host.exe"
    if ($d.Load -contains $dllName) { throw 'c3host.exe imports rhift.dll: linked the DLL import lib, not the static lib' }
    Assert-Run "$dir/c3host.exe" 'c3host: rhift_get_api table + instance round trip + no-stdlib selftest OK via static lib'
}
Step 'feasibility probes (probes/feasibility/run.ps1)' 300 {
    Invoke-Tool $pwsh @('-NoProfile', '-File', "$root/probes/feasibility/run.ps1")
}
# Linux suite (tools/check-linux.sh) in WSL Ubuntu 24.04; SKIP (not a failed step) only when WSL / the distro is
# absent. Writes only build/linux/ + .local/c3-linux/ (pinned, hashed Linux c3c).
$linux = Find-LinuxDistro
if ($linux.Skip) { Write-Host "SKIP        Linux suite (WSL): $($linux.Skip)" }
else {
    Step "Linux suite (WSL $($linux.Distro): tools/check-linux.sh$(if ($Sweep) { ' --sweep' }))" $(if ($Sweep) { 1800 } else { 900 }) {
        $text = Invoke-Tool 'wsl.exe' (@('-d', $linux.Distro, '--cd', $root, '-e', 'bash', 'tools/check-linux.sh') + $(if ($Sweep) { @('--sweep') } else { @() })) $root @(0, 1)
        if ($script:exitCode -or $text -notmatch 'check-linux: GREEN (\d+)/\1' -or [int]$Matches[1] -lt 15) {
            $script:toolFailed = $true
            throw "check-linux.sh exit $($script:exitCode): $((($text -split "`r?`n") -match '^(FAIL|check-linux:)') -join '; ')"
        }
        foreach ($s in (($text -split "`r?`n") -match '^SKIP ')) { Write-Host "            linux: $s" }  # optional sub-checks
    }
}

$failed = @($results | Where-Object { !$_.Ok })
Write-Host ('{0}: {1}/{2} steps passed in {3:N1}s' -f $(if ($failed) { 'GATE RED' } elseif ($script:gbvSkipped) {
        'GATE GREEN (GBV skipped: -AllowNoDebugLayer)' } else { 'GATE GREEN' }),
    ($results.Count - $failed.Count), $results.Count, $total.Elapsed.TotalSeconds)
exit [int]($failed.Count -ne 0)
