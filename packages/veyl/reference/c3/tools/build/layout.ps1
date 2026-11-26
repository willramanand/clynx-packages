# Explicit local dependency setup only with -Bootstrap; ordinary builds are offline.
. "$PSScriptRoot/../lib/cargo-shared.ps1"
function Build-LayoutNative($Root, [bool]$Bootstrap = $false, [string]$ProjectSourceRoot = $Root) {
    $workspace=[IO.Path]::GetFullPath($Root).TrimEnd([IO.Path]::DirectorySeparatorChar,[IO.Path]::AltDirectorySeparatorChar)
    $sourceRoot=[IO.Path]::GetFullPath($ProjectSourceRoot).TrimEnd([IO.Path]::DirectorySeparatorChar,[IO.Path]::AltDirectorySeparatorChar)
    if ($sourceRoot -ne $workspace -and !$sourceRoot.StartsWith($workspace+[IO.Path]::DirectorySeparatorChar,[StringComparison]::OrdinalIgnoreCase)) { throw 'Layout source root escapes workspace.' }
    $captured=$sourceRoot -ne $workspace -and (Test-Path -LiteralPath (Join-Path $sourceRoot 'native/layout/Cargo.toml'))
    $dependency=Join-Path $(if ($captured) { $sourceRoot } else { $workspace }) 'native/layout'
    $output=if ($captured) { Join-Path (Split-Path $sourceRoot -Parent) 'results/native-deps/layout' } else { Join-Path $workspace 'build/layout-native' }
    # Reuse the evaluation's existing project-local cache, without another fetch.
    $cargoHome = Join-Path $Root '.local/cargo-probe'
    $savedCargoHome = $env:CARGO_HOME
    $savedTarget = $env:CARGO_TARGET_DIR
    $savedRustupInstall = $env:RUSTUP_AUTO_INSTALL
    New-Item -ItemType Directory -Path $output, $cargoHome -Force | Out-Null
    try {
        $env:CARGO_HOME = $cargoHome
        $env:CARGO_TARGET_DIR = $output
        $env:RUSTUP_AUTO_INSTALL = '0'
        $cargo = Join-Path $env:USERPROFILE '.cargo/bin/cargo.exe'
        if (!(Test-Path $cargo)) { throw 'An already-installed Rust MSVC toolchain is required; no global installation is performed.' }
        if (!(Test-Path "$dependency/Cargo.lock")) { throw 'The committed layout dependency lockfile is required.' }
        $arguments = @('build', '--manifest-path', "$dependency/Cargo.toml", '--release', '--locked')
        if (!$Bootstrap) { $arguments += '--offline' }
        if ($captured) { & $cargo @arguments | Out-Host }
        else { Invoke-SharedCargoBuild -Cargo $cargo -ManifestDir $dependency -SharedTarget (Join-Path $Root '.local/cargo-target/layout') -OutputRoot $output -CargoArgs $arguments[3..($arguments.Count - 1)] | Out-Null }
        if ($LASTEXITCODE) { throw 'Layout dependency build failed. First setup: tools/bootstrap-layout.ps1.' }
        $pin = Get-Content "$dependency/pin.json" -Raw | ConvertFrom-Json
        foreach ($package in $pin.compiled_registry_packages) {
            $archive = @(Get-ChildItem "$cargoHome/registry/cache" -Recurse -Filter "$($package.name)-$($package.version).crate")
            if ($archive.Count -ne 1) { throw "Missing or ambiguous pinned archive for $($package.name)." }
            $hash = (Get-FileHash -Algorithm SHA256 -LiteralPath $archive[0].FullName).Hash.ToLowerInvariant()
            if ($hash -ne $package.checksum) { throw "Pinned archive checksum mismatch for $($package.name)." }
        }
        return @{ Link = @('-z', "$output/release/ptah_layout.dll.lib"); RuntimeFiles = @("$output/release/ptah_layout.dll"); Output = $output; Source = $dependency; Captured = $captured }
    } finally {
        $env:CARGO_HOME = $savedCargoHome
        $env:CARGO_TARGET_DIR = $savedTarget
        $env:RUSTUP_AUTO_INSTALL = $savedRustupInstall
    }
}
