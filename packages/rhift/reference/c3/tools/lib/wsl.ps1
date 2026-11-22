# Linux suite host (M0 step 0.2c). Dot-source; Find-LinuxDistro returns @{ Distro = <name> } or @{ Skip = <reason> }.
# Picks the WSL distro that runs tools/check-linux.sh: $env:RHIFT_WSL_DISTRO if set (must exist), else the first
# distro whose /etc/os-release says Ubuntu 24.04 (the pinned Linux baseline; docker-desktop* is never started).
# SKIP only when WSL or such a distro is absent; anything wrong inside the distro is the suite's FAIL, not a SKIP.
function Invoke-WslBounded([string[]]$arguments, [int]$seconds = 60) {
    $psi = [System.Diagnostics.ProcessStartInfo]::new('wsl.exe')
    foreach ($a in $arguments) { $psi.ArgumentList.Add($a) }
    $psi.UseShellExecute = $false
    $psi.RedirectStandardOutput = $true; $psi.RedirectStandardError = $true
    $psi.Environment['WSL_UTF8'] = '1'  # wsl.exe's own messages / -l output in UTF-8, not UTF-16
    $p = [System.Diagnostics.Process]::Start($psi)
    $so = $p.StandardOutput.ReadToEndAsync(); $se = $p.StandardError.ReadToEndAsync()
    if (!$p.WaitForExit($seconds * 1000)) { try { $p.Kill($true) } catch {}; return @{ Code = -1; Text = '' } }
    [void][System.Threading.Tasks.Task]::WaitAll(@($so, $se), 2000)
    @{ Code = $p.ExitCode; Text = (($so.Result + $se.Result) -replace "`0", '') }
}

function Find-LinuxDistro {
    if (!(Get-Command wsl.exe -ErrorAction SilentlyContinue)) { return @{ Skip = 'wsl.exe not found (no WSL)' } }
    $list = Invoke-WslBounded @('--list', '--quiet')
    if ($list.Code -ne 0) { return @{ Skip = "wsl --list failed (exit $($list.Code)): no WSL distro installed?" } }
    $names = @(($list.Text -split "`r?`n") | ForEach-Object { $_.Trim() } | Where-Object { $_ })
    if ($env:RHIFT_WSL_DISTRO) {
        if ($names -notcontains $env:RHIFT_WSL_DISTRO) { return @{ Skip = "RHIFT_WSL_DISTRO '$env:RHIFT_WSL_DISTRO' not installed ($($names -join ', '))" } }
        return @{ Distro = $env:RHIFT_WSL_DISTRO }
    }
    foreach ($n in $names | Where-Object { $_ -notlike 'docker-desktop*' }) {
        $rel = Invoke-WslBounded @('-d', $n, '-e', 'cat', '/etc/os-release')
        if ($rel.Code -eq 0 -and $rel.Text -match '(?m)^ID=ubuntu\s*$' -and $rel.Text -match '(?m)^VERSION_ID="24\.04"\s*$') {
            return @{ Distro = $n }
        }
    }
    @{ Skip = "no Ubuntu 24.04 WSL distro (have: $($names -join ', '); set RHIFT_WSL_DISTRO to pick one)" }
}
