# dumpbin-based import checks. Dot-source after tools/lib/msvc.ps1; pass the Get-Msvc result.
function Get-Dependents($Msvc, [string]$Image) {
    if (!(Test-Path -LiteralPath $Image -PathType Leaf)) { throw "dumpbin target not found: $Image" }
    $lines = & $Msvc.Dumpbin /nologo /dependents $Image 2>&1
    if ($LASTEXITCODE) { throw "dumpbin /dependents failed (exit $LASTEXITCODE) for ${Image}:`n$($lines | Out-String)" }
    ConvertFrom-Dependents $Image $lines
}

# Parse `dumpbin /dependents` output (callers that bound the dumpbin run themselves, e.g. tools/check.ps1).
function ConvertFrom-Dependents([string]$Image, [string[]]$lines) {
    $deps = @(); $delay = @(); $section = $null
    foreach ($line in $lines) {
        if ($line -match 'Image has the following dependencies') { $section = 'deps'; continue }
        if ($line -match 'Image has the following delay load dependencies') { $section = 'delay'; continue }
        if ($line -match 'Summary') { break }
        if ($section -and $line -match '^\s+(\S+\.dll)\s*$') {
            if ($section -eq 'delay') { $delay += $Matches[1] } else { $deps += $Matches[1] }
        }
    }
    # Every Win32 image imports kernel32; an empty or kernel32-less list means the parse or dumpbin went wrong.
    if (!$deps) { throw "no load-time imports parsed for $Image (dumpbin output not understood)" }
    if ($deps.ToLowerInvariant() -notcontains 'kernel32.dll') { throw "kernel32.dll missing from imports of $Image" }
    [pscustomobject]@{ Load = $deps; Delay = $delay }
}

function Assert-Dependents($Msvc, [string]$Image, [string[]]$Allowed) {
    $d = Get-Dependents $Msvc $Image
    $bad = @($d.Load | Where-Object { $Allowed -notcontains $_.ToLowerInvariant() })
    Write-Host "    $(Split-Path $Image -Leaf) load: $($d.Load -join ', ')$(if ($d.Delay) { "; delay: $($d.Delay -join ', ')" })"
    if ($bad) { throw "$(Split-Path $Image -Leaf) depends on non-allowlisted DLL(s): $($bad -join ', ')" }
}
