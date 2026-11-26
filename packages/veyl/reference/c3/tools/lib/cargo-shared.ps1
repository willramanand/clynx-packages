# Shared cargo target for the workspace-path native builds (tools/build/*.ps1).
#
# Why: every worktree used to build into <wt>/build/<crate>-native, so each new worktree recompiled all crates.io
# dependencies. Now the workspace path builds into <root>/.local/cargo-target/<crate> (.local is a junction to the main
# tree's .local in every worktree) and copies the produced files into the worktree's own <wt>/build/<crate>-native/release,
# so callers keep their paths and no worktree ever links or loads another worktree's output.
#
# Two hazards a plain shared CARGO_TARGET_DIR has, and how this handles them:
#  1. Output race: cargo drops its target-dir lock when it exits, before any copy-out, so a second worktree could
#     rebuild the DLL in between. The whole clean + build + stamp + copy-out sequence runs under a machine-wide named
#     mutex per shared dir, so each worktree always copies the DLL built from its own sources.
#  2. Stale fingerprint: cargo decides "fresh" from source mtimes, not content, and dep-info paths are package-relative.
#     A worktree whose sources differ but are older than the last shared build would silently get another worktree's DLL
#     (measured: 0.02 s "Finished", nothing compiled). A content stamp of native/<crate> is kept in the shared dir; on a
#     mismatch (or no stamp) the local path packages are cleaned (`cargo clean -p`, registry dependencies stay warm)
#     before building.
# Captured-wave builds (-ProjectSourceRoot) keep their own per-wave target and never use this file.

function Get-NativeSourceStamp {
    param([Parameter(Mandatory)][string]$Directory, [string]$Salt = '')
    $base = [IO.Path]::GetFullPath($Directory).TrimEnd('\', '/')
    $lines = [System.Collections.Generic.List[string]]::new()
    foreach ($file in Get-ChildItem -LiteralPath $base -Recurse -File -Force) {
        $relative = $file.FullName.Substring($base.Length + 1).Replace('\', '/')
        if ($relative -match '^target/') { continue }
        $hash = (Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash.ToLowerInvariant()
        $lines.Add("$relative`t$hash")
    }
    $lines.Sort([StringComparer]::Ordinal)
    $lines.Add("args`t$Salt")
    $bytes = [Text.Encoding]::UTF8.GetBytes(($lines -join "`n"))
    $sha = [Security.Cryptography.SHA256]::Create()
    try { return ([BitConverter]::ToString($sha.ComputeHash($bytes)) -replace '-', '').ToLowerInvariant() } finally { $sha.Dispose() }
}

function Resolve-RealPath {
    # Full path with every junction/symlink component replaced by its target (.local is a junction in each worktree).
    param([Parameter(Mandatory)][string]$Path)
    $full = [IO.Path]::GetFullPath($Path)
    $current = [IO.Path]::GetPathRoot($full)
    foreach ($segment in $full.Substring($current.Length).Split([char[]]@('\', '/'), [StringSplitOptions]::RemoveEmptyEntries)) {
        $current = Join-Path $current $segment
        $target = if (Test-Path -LiteralPath $current) { [IO.Directory]::ResolveLinkTarget($current, $true) } else { $null }
        if ($target) { $current = $target.FullName }
    }
    return $current
}

function Invoke-SharedCargoBuild {
    # Builds ManifestDir/Cargo.toml into SharedTarget under the per-dir lock, then copies the top-level release files
    # into OutputRoot/release. Leaves cargo's exit code in $LASTEXITCODE (callers check it) and emits nothing; a lock
    # timeout or a failed copy-out throws instead.
    param(
        [Parameter(Mandatory)][string]$Cargo,
        [Parameter(Mandatory)][string]$ManifestDir,
        [Parameter(Mandatory)][string]$SharedTarget,
        [Parameter(Mandatory)][string]$OutputRoot,
        [string[]]$CargoArgs = @('--release', '--locked', '--offline'),
        [int]$LockTimeoutMinutes = 30
    )
    $manifest = Join-Path $ManifestDir 'Cargo.toml'
    New-Item -ItemType Directory -Path $SharedTarget, (Join-Path $OutputRoot 'release') -Force | Out-Null
    # One spelling per directory: <main>/.local and <worktree>/.local (a junction) name the same dir, and the lock key,
    # CARGO_TARGET_DIR and the stamp must agree across them or two worktrees would not exclude each other.
    $shared = (Resolve-RealPath $SharedTarget).TrimEnd('\', '/')
    $key = [BitConverter]::ToString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($shared.ToLowerInvariant()))) -replace '-', ''
    $mutex = [System.Threading.Mutex]::new($false, "Global\ptah-cargo-shared-$($key.Substring(0, 16))")
    $held = $false
    $savedTarget = $env:CARGO_TARGET_DIR
    $savedHome = $env:CARGO_HOME
    $code = 1
    try {
        try {
            $held = $mutex.WaitOne([TimeSpan]::FromMinutes($LockTimeoutMinutes))
        } catch [System.Threading.AbandonedMutexException] {
            $held = $true  # previous holder died mid-build; the stamp was removed first, so the dir is re-validated below
        }
        if (-not $held) { throw "cargo-shared: waited $LockTimeoutMinutes min for the shared cargo target lock ($shared)" }
        $env:CARGO_TARGET_DIR = $shared
        # The registry path is part of every dependency's cargo fingerprint, so each worktree's own <wt>/.local/cargo-probe
        # spelling would rebuild all dependencies. Use the one real path behind the junction.
        if ($env:CARGO_HOME) { $env:CARGO_HOME = Resolve-RealPath $env:CARGO_HOME }
        $stampFile = Join-Path $shared 'ptah-source.sha256'
        $stamp = Get-NativeSourceStamp $ManifestDir ($CargoArgs -join ' ')
        $have = if (Test-Path -LiteralPath $stampFile) { (Get-Content -LiteralPath $stampFile -Raw).Trim() } else { '' }
        if ($have -ne $stamp) {
            Remove-Item -LiteralPath $stampFile -Force -ErrorAction SilentlyContinue
            if (Test-Path -LiteralPath (Join-Path $shared 'release')) {
                # Invalidate only path (workspace / vendored) packages; registry dependencies are immutable and stay warm.
                $scope = @($CargoArgs | Where-Object { $_ -in '--locked', '--offline', '--frozen' })
                $json = & $Cargo metadata --format-version 1 --manifest-path $manifest @scope 2>$null
                $cleaned = $LASTEXITCODE -eq 0
                if ($cleaned) {
                    $local = @(($json | ConvertFrom-Json).packages | Where-Object { $null -eq $_.source } | ForEach-Object { $_.name })
                    foreach ($name in $local) {
                        & $Cargo clean --release -p $name --manifest-path $manifest @scope 2>&1 | Out-Null
                        if ($LASTEXITCODE) { $cleaned = $false; break }
                    }
                }
                if (-not $cleaned) {
                    # Could not invalidate precisely: correctness over speed, drop the whole shared dir.
                    Get-ChildItem -LiteralPath $shared -Force | Remove-Item -Recurse -Force
                }
            }
        }
        $buildArgs = @('build', '--manifest-path', $manifest) + $CargoArgs
        & $Cargo @buildArgs | Out-Host
        $code = $LASTEXITCODE
        if ($code -eq 0) {
            Set-Content -LiteralPath $stampFile -Value $stamp -NoNewline
            $delay = 0
            if ([int]::TryParse($env:PTAH_CARGO_SHARED_COPY_DELAY_MS, [ref]$delay) -and $delay -gt 0) { Start-Sleep -Milliseconds $delay }  # test seam: widen the copy window
            $destination = Join-Path $OutputRoot 'release'
            foreach ($file in Get-ChildItem -LiteralPath (Join-Path $shared 'release') -File | Where-Object { -not $_.Name.StartsWith('.') }) {
                $target = Join-Path $destination $file.Name
                if ((Test-Path -LiteralPath $target) -and (Get-Item -LiteralPath $target).Length -eq $file.Length -and
                    (Get-FileHash -LiteralPath $target -Algorithm SHA256).Hash -eq (Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash) { continue }
                Copy-Item -LiteralPath $file.FullName -Destination $target -Force
            }
        }
    } finally {
        $env:CARGO_TARGET_DIR = $savedTarget
        $env:CARGO_HOME = $savedHome
        if ($held) { $mutex.ReleaseMutex() }
        $mutex.Dispose()
    }
    $global:LASTEXITCODE = $code
}
