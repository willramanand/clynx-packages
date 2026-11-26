# Explicit setup only: fetch the exact locked public codec archives locally.
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot -Parent
$savedCargo=$env:CARGO_HOME;$savedTarget=$env:CARGO_TARGET_DIR;$savedInstall=$env:RUSTUP_AUTO_INSTALL
try {
    $env:CARGO_HOME=Join-Path $root '.local/cargo-probe';$env:CARGO_TARGET_DIR=Join-Path $root 'build/image-native';$env:RUSTUP_AUTO_INSTALL='0'
    & (Join-Path $env:USERPROFILE '.cargo/bin/cargo.exe') fetch --manifest-path "$root/native/image/Cargo.toml" --locked
    if($LASTEXITCODE){throw 'Pinned image dependency setup failed.'}
    . "$PSScriptRoot/build/image.ps1"
    $null=Build-ImageNative $root
} finally {$env:CARGO_HOME=$savedCargo;$env:CARGO_TARGET_DIR=$savedTarget;$env:RUSTUP_AUTO_INSTALL=$savedInstall}
