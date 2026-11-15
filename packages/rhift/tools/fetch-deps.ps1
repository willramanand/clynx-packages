# Fetch + verify pinned C3 library deps (dependencies.json). stdx → .local/stdx at the pinned commit.
# Source: stdx.local_repo if present, else stdx.repo. -Verify only checks (no clone/checkout); any mismatch exits 1.
# Never resets or deletes an existing checkout: wrong commit / dirty tree → error, user decides.
param([switch]$Verify)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$pin = (Get-Content -LiteralPath "$root/dependencies.json" -Raw | ConvertFrom-Json).stdx
$dest = "$root/.local/stdx"
if ($pin.commit -notmatch '^[0-9a-f]{40}$') { throw "dependencies.json stdx.commit is not a full 40-hex sha: $($pin.commit)" }

function Invoke-Git([string[]]$gitArgs) {
    $out = & git -c core.autocrlf=false @gitArgs 2>&1
    if ($LASTEXITCODE) { throw "git $($gitArgs -join ' ') failed (exit $LASTEXITCODE): $($out | Out-String)" }
    $out
}

function Test-Checkout {
    if (!(Test-Path -LiteralPath "$dest/.git")) { throw "stdx missing at .local/stdx (run tools/fetch-deps.ps1)" }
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
if (!$Verify -and !(Test-Path -LiteralPath $dest)) {
    $src = if ($pin.local_repo -and (Test-Path -LiteralPath "$($pin.local_repo)/.git")) { $pin.local_repo } else { $pin.repo }
    New-Item -ItemType Directory -Force -Path (Split-Path $dest) | Out-Null
    Write-Host "cloning stdx from $src"
    Invoke-Git @('clone', '--quiet', '--no-hardlinks', '--no-checkout', $src, $dest) | Out-Null
    Invoke-Git @('-C', $dest, 'config', 'core.autocrlf', 'false') | Out-Null
    Invoke-Git @('-C', $dest, 'checkout', '--quiet', '--detach', $pin.commit) | Out-Null
} elseif (!$Verify) {
    # Existing checkout on another commit: move it only if clean (checkout refuses to clobber tracked edits).
    $head = (Invoke-Git @('-C', $dest, 'rev-parse', 'HEAD') | Out-String).Trim()
    $dirty = @(Invoke-Git @('-C', $dest, 'status', '--porcelain', '--untracked-files=all', '--ignored'))
    if ($head -ne $pin.commit -and !$dirty) {
        & git -C $dest cat-file -e "$($pin.commit)^{commit}" 2>$null
        if ($LASTEXITCODE) { Invoke-Git @('-C', $dest, 'fetch', '--quiet', 'origin') | Out-Null }
        Invoke-Git @('-C', $dest, 'checkout', '--quiet', '--detach', $pin.commit) | Out-Null
    }
}
Test-Checkout
} catch { Write-Host "fetch-deps: $($_.Exception.Message)"; exit 1 }
