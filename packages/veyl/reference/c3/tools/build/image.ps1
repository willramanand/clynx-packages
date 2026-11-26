. "$PSScriptRoot/../lib/cargo-shared.ps1"
# Exact local codec archives; ordinary builds never fetch or install globally.
function Build-ImageNative($Root,[string]$ProjectSourceRoot=$Root) {
    $workspace=[IO.Path]::GetFullPath($Root).TrimEnd([IO.Path]::DirectorySeparatorChar)
    $source=[IO.Path]::GetFullPath($ProjectSourceRoot).TrimEnd([IO.Path]::DirectorySeparatorChar)
    if($source -ne $workspace -and !$source.StartsWith($workspace+[IO.Path]::DirectorySeparatorChar,[StringComparison]::OrdinalIgnoreCase)){throw 'Image source root escapes workspace.'}
    $dependency=Join-Path $source 'native/image'
    $output=if($source -eq $workspace){Join-Path $workspace 'build/image-native'}else{Join-Path (Split-Path $source -Parent) 'results/native-deps/image'}
    $savedCargo=$env:CARGO_HOME;$savedTarget=$env:CARGO_TARGET_DIR;$savedInstall=$env:RUSTUP_AUTO_INSTALL
    try {
        $env:CARGO_HOME=Join-Path $workspace '.local/cargo-probe';$env:CARGO_TARGET_DIR=$output;$env:RUSTUP_AUTO_INSTALL='0'
        $pin=Get-Content (Join-Path $dependency 'pin.json') -Raw | ConvertFrom-Json
        foreach($package in $pin.compiled_registry_packages){
            $archive=@(Get-ChildItem (Join-Path $env:CARGO_HOME 'registry/cache') -Recurse -Filter "$($package.name)-$($package.version).crate")
            if($archive.Count -ne 1 -or (Get-FileHash $archive[0].FullName -Algorithm SHA256).Hash.ToLowerInvariant() -ne $package.checksum){throw "Pinned image archive mismatch: $($package.name)"}
        }
        $cargo=Join-Path $env:USERPROFILE '.cargo/bin/cargo.exe'
        if($source -ne $workspace){& $cargo build --manifest-path (Join-Path $dependency 'Cargo.toml') --release --locked --offline | Out-Host}
        else{Invoke-SharedCargoBuild -Cargo $cargo -ManifestDir $dependency -SharedTarget (Join-Path $Root '.local/cargo-target/image') -OutputRoot $output -CargoArgs @('--release','--locked','--offline') | Out-Null}
        if($LASTEXITCODE){throw 'Pinned image codec build failed.'}
        return @{Link=@('-z',"$output/release/ptah_image.dll.lib");RuntimeFiles=@("$output/release/ptah_image.dll");Output=$output}
    } finally {$env:CARGO_HOME=$savedCargo;$env:CARGO_TARGET_DIR=$savedTarget;$env:RUSTUP_AUTO_INSTALL=$savedInstall}
}
