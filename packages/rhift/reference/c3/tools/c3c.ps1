# Pinned C3 compiler wrapper. Resolves $env:C3C, else dependencies.json local_exe; refuses any other version.
# PATH c3c (0.7.10) is never used. All arguments pass through; exit code propagates.
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$pin = (Get-Content -LiteralPath "$root/dependencies.json" -Raw | ConvertFrom-Json).c3
$want = $pin.version -replace '^v', ''
$exe = if ($env:C3C) { $env:C3C } else { $pin.local_exe }
if (!(Test-Path -LiteralPath $exe -PathType Leaf)) { throw "C3 compiler not found: $exe (set `$env:C3C)." }
if (!$env:C3C) {
    # Pinned local exe: identity by hash, not just by --version text.
    $hash = (Get-FileHash -LiteralPath $exe -Algorithm SHA256).Hash.ToLowerInvariant()
    if ($hash -ne $pin.local_exe_sha256.ToLowerInvariant()) {
        throw "C3 compiler $exe sha256 $hash does not match dependencies.json local_exe_sha256."
    }
}
$line = (& $exe --version 2>&1 | Out-String) -split "`n" | Where-Object { $_ -match '^C3 Compiler Version:' } | Select-Object -First 1
$have = if ($line -match ':\s*(\S+)') { $Matches[1] } else { '<unknown>' }
if ($have -ne $want) { throw "C3 compiler $exe is $have; pinned $want (dependencies.json)." }
& $exe @args
exit $LASTEXITCODE
