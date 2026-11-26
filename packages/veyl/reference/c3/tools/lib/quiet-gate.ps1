# Quiet-by-default wrapper for the gate scripts (tools/check*.ps1). Each gate starts with
#   [CmdletBinding()] param(...)
#   . "$PSScriptRoot/lib/quiet-gate.ps1"
#   if (Invoke-QuietGate $PSCommandPath $MyInvocation.PSCommandPath $PSBoundParameters) { return }
# so a top-level run re-runs the same script in a child pwsh, keeps its output (c3c, cargo, unit tests, Write-Host)
# in build/gate-logs/<script>.log (ANSI colour codes stripped) and prints one summary line on success. On failure it
# replays the tail of the output on the streams it came from. Under `pwsh -File` it then exits with the child's own
# exit code; called in-process it throws a terminating error instead (an in-process call has no exit code to forward,
# and `exit` would close the caller's shell), and on success it leaves $LASTEXITCODE at 0. What a gate checks is
# untouched: the child runs the unmodified script.
# Runs raw (full output, no child) when: -Verbose is passed, PTAH_GATE_VERBOSE is set, the script is called from
# another script (the outer gate summarises), or this is already the child (PTAH_GATE_CHILD).

function Invoke-QuietGate {
    param([string]$Script, [string]$Caller, [hashtable]$Bound)
    if ($Caller -or $env:PTAH_GATE_CHILD -or $env:PTAH_GATE_VERBOSE) { return $false }
    if ($Bound.ContainsKey('Verbose') -and [bool]$Bound['Verbose']) { return $false }
    $arguments = [System.Collections.Generic.List[string]]::new()
    foreach ($key in $Bound.Keys) {
        $value = $Bound[$key]
        if ($value -is [switch]) { if ($value.IsPresent) { $arguments.Add("-$key") } }
        elseif ($value -is [System.Collections.IEnumerable] -and $value -isnot [string]) { return $false }  # unsupported shape: run raw
        elseif ($null -ne $value) { $arguments.Add("-$key"); $arguments.Add([string]$value) }
    }
    $name = [IO.Path]::GetFileNameWithoutExtension($Script)
    $lines = [System.Collections.Generic.List[string]]::new()
    $errors = [System.Collections.Generic.HashSet[int]]::new()  # indexes of lines that came from stderr
    $timer = [Diagnostics.Stopwatch]::StartNew()
    $savedChild = $env:PTAH_GATE_CHILD
    $env:PTAH_GATE_CHILD = '1'
    try {
        & (Get-Process -Id $PID).Path -NoProfile -NonInteractive -File $Script @arguments 2>&1 | ForEach-Object { if ($_ -is [System.Management.Automation.ErrorRecord]) { [void]$errors.Add($lines.Count) }; $lines.Add(("$_" -replace '\x1b\[[0-9;]*m', '')) }
        $code = $LASTEXITCODE
    } finally {
        $env:PTAH_GATE_CHILD = $savedChild
    }
    $seconds = '{0:N1}' -f $timer.Elapsed.TotalSeconds
    $where = ''
    try {
        $directory = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../../build/gate-logs'))
        New-Item -ItemType Directory -Path $directory -Force | Out-Null
        Set-Content -LiteralPath (Join-Path $directory "$name.log") -Value $lines
        $where = "; full log build/gate-logs/$name.log"
    } catch { }
    if ($code -eq 0) {
        $last = @($lines | Where-Object { $_.Trim() })[-1]
        if ($last -and $last.Length -gt 110) { $last = $last.Substring(0, 107) + '...' }
        $note = if ($last) { ": $last" } else { '' }
        Write-Host "PASS $name ($seconds s, $($lines.Count) output lines hidden; -Verbose shows all$where)$note"
        $global:LASTEXITCODE = 0
        return $true
    }
    # Replay the tail on the stream each line came from (stderr text stays on stderr, as in a raw run), then a one-line
    # terminating error so `pwsh -File` exits non-zero and in-process catch blocks see the failure.
    $tailCount = 60
    $hidden = if ($lines.Count -gt $tailCount) { "$($lines.Count - $tailCount) earlier lines hidden; " } else { '' }
    $header = "FAIL $name (exit $code, $seconds s; ${hidden}-Verbose shows all$where)"
    Write-Host $header
    for ($i = [Math]::Max(0, $lines.Count - $tailCount); $i -lt $lines.Count; $i++) {
        if ($errors.Contains($i)) { [Console]::Error.WriteLine($lines[$i]) } else { Write-Host $lines[$i] }
    }
    $summary = (@($lines | Where-Object { $_.Trim() } | Select-Object -Last 6) | ForEach-Object { $_.Trim() }) -join ' | '
    if ($summary.Length -gt 600) { $summary = $summary.Substring($summary.Length - 600) }
    if ([Environment]::CommandLine -match '(?i)\s-(f|file)\s') { exit $code }  # `pwsh -File gate.ps1`: same exit code as a raw run
    throw "FAIL $name (exit $code): $summary"
}
