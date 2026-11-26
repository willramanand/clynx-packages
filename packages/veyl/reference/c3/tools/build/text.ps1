. "$PSScriptRoot/../lib/cargo-shared.ps1"
function Build-TextNative($Root, [bool]$Bootstrap = $false) {
    $dependency = Join-Path $Root 'native/text'
    $output = Join-Path $Root 'build/text-native'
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
        Invoke-SharedCargoBuild -Cargo $cargo -ManifestDir $dependency -SharedTarget (Join-Path $Root '.local/cargo-target/text') -OutputRoot $output -CargoArgs $arguments[3..($arguments.Count - 1)] | Out-Null
        if ($LASTEXITCODE) { throw 'Pinned text kernel build failed; use tools/bootstrap-text.ps1 for explicit setup.' }
        $pin = Get-Content "$dependency/pin.json" -Raw | ConvertFrom-Json
        foreach ($package in $pin.compiled_registry_packages) {
            $archive = @(Get-ChildItem "$cargoHome/registry/cache" -Recurse -Filter "$($package.name)-$($package.version).crate")
            if ($archive.Count -ne 1) { throw "Missing/ambiguous text package: $($package.name)." }
            if ((Get-FileHash -Algorithm SHA256 -LiteralPath $archive[0].FullName).Hash.ToLowerInvariant() -ne $package.checksum) { throw "Text package checksum mismatch: $($package.name)." }
        }
        return @{ Link = @('-z', "$output/release/ptah_text.dll.lib"); RuntimeFiles = @("$output/release/ptah_text.dll"); Output = $output }
    } finally {
        $env:CARGO_HOME = $savedCargoHome
        $env:CARGO_TARGET_DIR = $savedTarget
        $env:RUSTUP_AUTO_INSTALL = $savedInstall
    }
}
