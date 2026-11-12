function Build-PathNative($Root, [bool]$Bootstrap = $false, [string]$ProjectSourceRoot = $Root) {
    $workspace=[IO.Path]::GetFullPath($Root).TrimEnd([IO.Path]::DirectorySeparatorChar,[IO.Path]::AltDirectorySeparatorChar)
    $sourceRoot=[IO.Path]::GetFullPath($ProjectSourceRoot).TrimEnd([IO.Path]::DirectorySeparatorChar,[IO.Path]::AltDirectorySeparatorChar)
    if ($sourceRoot -ne $workspace -and !$sourceRoot.StartsWith($workspace+[IO.Path]::DirectorySeparatorChar,[StringComparison]::OrdinalIgnoreCase)) { throw 'Path source root escapes workspace.' }
    $captured=$sourceRoot -ne $workspace -and (Test-Path -LiteralPath (Join-Path $sourceRoot 'native/path/Cargo.toml'))
    $dependency=Join-Path $(if ($captured) { $sourceRoot } else { $workspace }) 'native/path'
    $output=if ($captured) { Join-Path (Split-Path $sourceRoot -Parent) 'results/native-deps/path' } else { Join-Path $workspace 'build/path-native' }
    $cargoHome = Join-Path $Root '.local/cargo-probe'
    $savedCargoHome = $env:CARGO_HOME
    $savedTarget = $env:CARGO_TARGET_DIR
    $savedInstall = $env:RUSTUP_AUTO_INSTALL
    New-Item -ItemType Directory -Path $output, $cargoHome -Force | Out-Null
    try {
        $env:CARGO_HOME = $cargoHome
        $env:CARGO_TARGET_DIR = $output
        $env:RUSTUP_AUTO_INSTALL = '0'
        $cargo = Join-Path $env:USERPROFILE '.cargo/bin/cargo.exe'
        if (!(Test-Path $cargo)) { throw 'An installed Rust MSVC toolchain is required.' }
        $arguments = @('build', '--manifest-path', "$dependency/Cargo.toml", '--release', '--locked')
        if (!$Bootstrap) { $arguments += '--offline' }
        & $cargo @arguments | Out-Host
        if ($LASTEXITCODE) { throw 'Pinned path kernel build failed; use tools/bootstrap-path.ps1 for explicit setup.' }
        $pin = Get-Content "$dependency/pin.json" -Raw | ConvertFrom-Json
        foreach ($package in $pin.compiled_registry_packages) {
            $archive = @(Get-ChildItem "$cargoHome/registry/cache" -Recurse -Filter "$($package.name)-$($package.version).crate")
            if ($archive.Count -ne 1) { throw "Missing/ambiguous path package: $($package.name)." }
            if ((Get-FileHash -Algorithm SHA256 -LiteralPath $archive[0].FullName).Hash.ToLowerInvariant() -ne $package.checksum) { throw "Path package checksum mismatch: $($package.name)." }
        }
        return @{ Link = @('-z', "$output/release/gpui_c3_path.dll.lib"); RuntimeFiles = @("$output/release/gpui_c3_path.dll"); Output = $output; Source = $dependency; Captured = $captured }
    } finally {
        $env:CARGO_HOME = $savedCargoHome
        $env:CARGO_TARGET_DIR = $savedTarget
        $env:RUSTUP_AUTO_INSTALL = $savedInstall
    }
}
