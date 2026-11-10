param([switch]$Bootstrap, [switch]$Unchecked)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$probe = Join-Path $root 'experiments/taffy-bridge'
$output = Join-Path $root 'build/taffy-probe'
$cargoHome = Join-Path $root '.local/cargo-probe'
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
    $arguments = @('build', '--manifest-path', "$probe/Cargo.toml", '--release')
    if (Test-Path "$probe/Cargo.lock") { $arguments += '--locked' }
    elseif (!$Bootstrap) { throw 'Missing lockfile. Run the explicit -Bootstrap dependency setup.' }
    if (!$Bootstrap) { $arguments += '--offline' }
    & $cargo @arguments
    if ($LASTEXITCODE) { throw 'Taffy dependency build failed. For first setup use -Bootstrap.' }
    $pin = Get-Content "$probe/pin.json" -Raw | ConvertFrom-Json
    foreach ($package in $pin.compiled_registry_packages) {
        $archive = @(Get-ChildItem "$cargoHome/registry/cache" -Recurse -Filter "$($package.name)-$($package.version).crate")
        if ($archive.Count -ne 1) { throw "Missing or ambiguous pinned archive for $($package.name)." }
        $hash = (Get-FileHash -Algorithm SHA256 -LiteralPath $archive[0].FullName).Hash.ToLowerInvariant()
        if ($hash -ne $package.checksum) { throw "Pinned archive checksum mismatch for $($package.name)." }
    }
    $safety = if ($Unchecked) { '--safe=no' } else { '--safe=yes' }
    $compiler = Join-Path $root '.local/toolchain/c3/c3c.exe'
    $sources = Get-ChildItem "$probe/c3" -Filter *.c3 | Sort-Object FullName | ForEach-Object FullName
    $sources += "$root/src/ui/layout/measurement.c3"
    & $compiler compile @sources -O1 $safety --wincrt=dynamic -o "$output/release/taffy-checks" -z "$output/release/gpui_c3_taffy_probe.dll.lib"
    if ($LASTEXITCODE) { throw 'Taffy C3 bridge compilation failed.' }
    & "$output/release/taffy-checks.exe"
    if ($LASTEXITCODE) { throw 'Taffy C3 bridge checks failed.' }
} finally {
    $env:CARGO_HOME = $savedCargoHome
    $env:CARGO_TARGET_DIR = $savedTarget
    $env:RUSTUP_AUTO_INSTALL = $savedRustupInstall
}
