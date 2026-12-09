. "$PSScriptRoot/../lib/cargo-shared.ps1"
function Build-AccessibilityNative($Root, [bool]$Bootstrap = $false, [string]$ProjectSourceRoot = $Root) {
    $workspace=[IO.Path]::GetFullPath($Root).TrimEnd([IO.Path]::DirectorySeparatorChar,[IO.Path]::AltDirectorySeparatorChar)
    $sourceRoot=[IO.Path]::GetFullPath($ProjectSourceRoot).TrimEnd([IO.Path]::DirectorySeparatorChar,[IO.Path]::AltDirectorySeparatorChar)
    if ($sourceRoot -ne $workspace -and !$sourceRoot.StartsWith($workspace+[IO.Path]::DirectorySeparatorChar,[StringComparison]::OrdinalIgnoreCase)) { throw 'Accessibility source root escapes workspace.' }
    $captured=$sourceRoot -ne $workspace -and (Test-Path -LiteralPath (Join-Path $sourceRoot 'native/accessibility/Cargo.toml'))
    $dependency=Join-Path $(if ($captured) { $sourceRoot } else { $workspace }) 'native/accessibility'
    $output=if ($captured) { Join-Path (Split-Path $sourceRoot -Parent) 'results/native-deps/accessibility' } else { Join-Path $workspace 'build/accessibility-native' }
    $cargoHome=Join-Path $workspace '.local/cargo-probe'
    $savedCargoHome=$env:CARGO_HOME; $savedTarget=$env:CARGO_TARGET_DIR; $savedInstall=$env:RUSTUP_AUTO_INSTALL
    New-Item -ItemType Directory -Path $output,$cargoHome -Force | Out-Null
    try {
        $env:CARGO_HOME=$cargoHome; $env:CARGO_TARGET_DIR=$output; $env:RUSTUP_AUTO_INSTALL='0'
        $cargo=Join-Path $env:USERPROFILE '.cargo/bin/cargo.exe'
        if (!(Test-Path -LiteralPath $cargo)) { throw 'An installed Rust MSVC toolchain is required.' }
        $arguments=@('build','--manifest-path',"$dependency/Cargo.toml",'--release','--locked')
        if (!$Bootstrap) { $arguments+='--offline' }
        if ($captured) { & $cargo @arguments | Out-Host }
        else { Invoke-SharedCargoBuild -Cargo $cargo -ManifestDir $dependency -SharedTarget (Join-Path $Root '.local/cargo-target/accessibility') -OutputRoot $output -CargoArgs $arguments[3..($arguments.Count - 1)] | Out-Null }
        if ($LASTEXITCODE) { throw 'Pinned accessibility bridge build failed; use tools/bootstrap-accessibility.ps1 for explicit setup.' }
        $pin=Get-Content -LiteralPath "$dependency/pin.json" -Raw | ConvertFrom-Json
        foreach ($package in $pin.compiled_registry_packages) {
            $archive=@(Get-ChildItem "$cargoHome/registry/cache" -Recurse -Filter "$($package.name)-$($package.version).crate")
            if ($archive.Count -ne 1) { throw "Missing/ambiguous accessibility package: $($package.name)." }
            if ((Get-FileHash -LiteralPath $archive[0].FullName -Algorithm SHA256).Hash.ToLowerInvariant() -ne $package.checksum) { throw "Accessibility package checksum mismatch: $($package.name)." }
        }
        return @{Link=@('-z',"$output/release/ptah_accessibility.dll.lib");RuntimeFiles=@("$output/release/ptah_accessibility.dll");Output=$output;Source=$dependency;Captured=$captured}
    } finally {
        $env:CARGO_HOME=$savedCargoHome; $env:CARGO_TARGET_DIR=$savedTarget; $env:RUSTUP_AUTO_INSTALL=$savedInstall
    }
}
