# Fetch + verify pinned C3 library deps (dependencies.json). stdx → .local/stdx at the pinned commit.
# Source: stdx.local_repo if present, else stdx.repo. -Verify only checks (no clone/checkout); any mismatch exits 1.
# Never resets or deletes an existing checkout: wrong commit / dirty tree / not a checkout → error, user decides.
param([switch]$Verify)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$dest = [System.IO.Path]::GetFullPath("$root/.local/stdx")

function Invoke-Git([string[]]$gitArgs) {
    $out = & git -c core.autocrlf=false @gitArgs 2>&1
    if ($LASTEXITCODE) { throw "git $($gitArgs -join ' ') failed (exit $LASTEXITCODE): $($out | Out-String)" }
    $out
}

# dependencies.json values reach git argv: refuse option-looking values (e.g. --upload-pack=<cmd>).
function Get-Pin {
    $pin = (Get-Content -LiteralPath "$root/dependencies.json" -Raw | ConvertFrom-Json).stdx
    if ("$($pin.commit)" -notmatch '^[0-9a-f]{40}$') { throw "dependencies.json stdx.commit is not a full 40-hex sha: $($pin.commit)" }
    foreach ($k in 'repo', 'local_repo') {
        if ("$($pin.$k)".StartsWith('-')) { throw "dependencies.json stdx.$k starts with '-': refused" }
    }
    if (!$pin.repo) { throw 'dependencies.json stdx.repo missing' }
    $pin
}

# .local/stdx must be the top level of its own repo; otherwise `git -C` walks up into the enclosing rhift repo.
function Assert-OwnCheckout {
    $top = & git -C $dest rev-parse --show-toplevel 2>$null
    $ok = !$LASTEXITCODE -and $top -and
        ([System.IO.Path]::GetFullPath("$top".Trim()).TrimEnd('\', '/') -eq $dest.TrimEnd('\', '/'))
    if (!$ok) { throw ".local/stdx exists but is not its own git checkout; move it away and rerun tools/fetch-deps.ps1" }
}

function Test-Checkout($pin) {
    if (!(Test-Path -LiteralPath $dest)) { throw "stdx missing at .local/stdx (run tools/fetch-deps.ps1)" }
    Assert-OwnCheckout
    $head = (Invoke-Git @('-C', $dest, 'rev-parse', 'HEAD') | Out-String).Trim()
    if ($head -ne $pin.commit) { throw "stdx HEAD $head != pinned $($pin.commit)" }
    # Untracked or ignored .c3 files under stdx.c3l would still be compiled → require a fully clean tree.
    $dirty = @(Invoke-Git @('-C', $dest, 'status', '--porcelain', '--untracked-files=all', '--ignored'))
    if ($dirty) { throw "stdx checkout not clean:`n$($dirty | Select-Object -First 10 | Out-String)" }
    # status trusts stat caches; re-hash the compiled library tree against the pinned commit's blobs.
    $tree = @{}
    foreach ($line in Invoke-Git @('-C', $dest, 'ls-tree', '-r', 'HEAD', '--', 'stdx.c3l')) {
        if ($line -match '^\d+ blob ([0-9a-f]{40})\t(.+)$') { $tree[$Matches[2]] = $Matches[1] }
    }
    if (!$tree.Count) { throw 'stdx pinned commit has no stdx.c3l tree' }
    $files = @(Get-ChildItem -LiteralPath "$dest/stdx.c3l" -Recurse -File -Force)
    if ($files.Count -ne $tree.Count) { throw "stdx.c3l has $($files.Count) files; pinned tree has $($tree.Count)" }
    $paths = $tree.Keys | Sort-Object
    $hashes = @(Invoke-Git (@('-C', $dest, 'hash-object', '--no-filters', '--') + $paths))
    for ($i = 0; $i -lt $paths.Count; $i++) {
        if ($hashes[$i] -ne $tree[$paths[$i]]) { throw "stdx file content differs from pin: $($paths[$i])" }
    }
    Write-Host "stdx OK: $head ($($pin.tag)), $($tree.Count) library files verified"
}

try {
    $pin = Get-Pin
    if (!$Verify -and !(Test-Path -LiteralPath $dest)) {
        $src = if ($pin.local_repo -and (Test-Path -LiteralPath "$($pin.local_repo)/.git")) { $pin.local_repo } else { $pin.repo }
        New-Item -ItemType Directory -Force -Path (Split-Path $dest) | Out-Null
        Write-Host "cloning stdx from $src"
        Invoke-Git @('clone', '--quiet', '--no-hardlinks', '--no-checkout', '--', $src, $dest) | Out-Null
        Assert-OwnCheckout
        Invoke-Git @('-C', $dest, 'config', 'core.autocrlf', 'false') | Out-Null
        Invoke-Git @('-C', $dest, 'checkout', '--quiet', '--detach', $pin.commit) | Out-Null
    } elseif (!$Verify) {
        # Existing checkout on another commit: move it only if clean (checkout refuses to clobber tracked edits).
        Assert-OwnCheckout
        $head = (Invoke-Git @('-C', $dest, 'rev-parse', 'HEAD') | Out-String).Trim()
        $dirty = @(Invoke-Git @('-C', $dest, 'status', '--porcelain', '--untracked-files=all', '--ignored'))
        if ($head -ne $pin.commit) {
            if ($dirty) { throw "stdx at $head, not moved to pin $($pin.commit): tree dirty (inspect .local/stdx)" }
            & git -C $dest cat-file -e "$($pin.commit)^{commit}" 2>$null
            if ($LASTEXITCODE) { Invoke-Git @('-C', $dest, 'fetch', '--quiet', 'origin') | Out-Null }
            Invoke-Git @('-C', $dest, 'checkout', '--quiet', '--detach', $pin.commit) | Out-Null
        }
    }
    Test-Checkout $pin
} catch { Write-Host "fetch-deps: $($_.Exception.Message)"; exit 1 }
