$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$deps = Get-Content (Join-Path $root 'dependencies.json') -Raw | ConvertFrom-Json
$local = Join-Path $root '.local'
New-Item -ItemType Directory -Path $local -Force | Out-Null
$ProgressPreference = 'SilentlyContinue'
foreach ($name in @('c3', 'wgpu')) {
    $dep = $deps.$name
    $archive = Join-Path $local "$name.zip"
    if (!(Test-Path -LiteralPath $archive)) {
        Write-Host "Fetching $name $($dep.version) (development setup only)"
        Invoke-WebRequest -Uri $dep.url -OutFile $archive
    }
    if ((Get-FileHash -LiteralPath $archive -Algorithm SHA256).Hash.ToLowerInvariant() -ne $dep.sha256) {
        throw "$name archive does not match dependencies.json"
    }
    $destination = if ($name -eq 'c3') { Join-Path $local 'toolchain' } else { Join-Path $local 'wgpu' }
    Expand-Archive -LiteralPath $archive -DestinationPath $destination -Force
}
Write-Host 'Pinned local C3 and wgpu-native are ready. No global installation changed.'
