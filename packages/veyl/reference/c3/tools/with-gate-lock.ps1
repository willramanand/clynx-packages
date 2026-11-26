# Runs one heavy gate command while holding a machine-wide named mutex, so parallel build lanes run full test
# suites, optimized checks and pixel checks one at a time instead of thrashing each other. Fast edit-loop checks
# (-Fast, single test modules) do not need it. -Run is one PowerShell command line (trusted, from the lane itself).
#   pwsh tools/with-gate-lock.ps1 -Run 'pwsh -NoProfile -File tools/check-framework-bundle.ps1'
#   pwsh tools/with-gate-lock.ps1 -TimeoutMinutes 90 -Run 'python -m unittest discover -s tests/tools'
param(
    [Parameter(Mandatory = $true)][string]$Run,
    [int]$TimeoutMinutes = 60
)
$ErrorActionPreference = 'Stop'

$mutex = [System.Threading.Mutex]::new($false, 'Global\ptah-heavy-gate')
$held = $false
$code = 1
try {
    $waited = [System.Diagnostics.Stopwatch]::StartNew()
    try {
        $held = $mutex.WaitOne([TimeSpan]::FromMinutes($TimeoutMinutes))
    } catch [System.Threading.AbandonedMutexException] {
        $held = $true  # previous holder died; the lock is ours now
    }
    if (-not $held) { throw "with-gate-lock: waited $TimeoutMinutes min for the heavy-gate lock" }
    if ($waited.Elapsed.TotalSeconds -ge 5) {
        Write-Host ("with-gate-lock: waited {0:N0} s" -f $waited.Elapsed.TotalSeconds)
    }
    $global:LASTEXITCODE = 0
    $ErrorActionPreference = 'Continue'
    & ([scriptblock]::Create($Run))
    $code = if ($?) { $global:LASTEXITCODE } else { if ($global:LASTEXITCODE) { $global:LASTEXITCODE } else { 1 } }
} finally {
    if ($held) { $mutex.ReleaseMutex() }
    $mutex.Dispose()
}
exit $code
