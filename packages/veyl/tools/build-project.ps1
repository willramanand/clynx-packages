param([switch]$Unchecked, [switch]$Checks, [switch]$CheckWindow, [string]$Target = 'windows-x64')
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$config = Get-Content "$root/config/targets.json" -Raw | ConvertFrom-Json
$property = $config.targets.PSObject.Properties[$Target]
if (!$property) { throw "Unknown target '$Target'. See config/targets.json." }
$backend = $property.Value
if (!$backend.implemented) { throw "Target '$Target' is not implemented: $($backend.reason)" }
. "$PSScriptRoot/lib/project.ps1"
. (Join-Path $root $backend.builder)
Push-Location -LiteralPath $root
try {
    $compiler = Join-Path $root $backend.compiler
    if (!(Test-Path $compiler)) { throw 'Run ./tools/bootstrap.ps1 first.' }
    $output = Join-Path $root "build/$Target"
    New-Item -ItemType Directory -Path $output -Force | Out-Null
    $native = & $backend.buildFunction $root $output $backend ([bool]$Checks) ([bool]$CheckWindow)
    # Explicit relative source paths keep the growing source list below Windows'
    # command-line limit. Compiler, link inputs and output paths remain absolute.
    $sourcePrefix = $root.TrimEnd('\', '/') + [IO.Path]::DirectorySeparatorChar
    $sources = @(Get-ProjectSources $root $config $backend | ForEach-Object { $_.Substring($sourcePrefix.Length) })
    $safety = if ($Unchecked) { '--safe=no' } else { '--safe=yes' }
    $link = $native.Link
    $options = $native.CompilerOptions
    & $compiler compile @(Get-C3InputArguments $sources) $config.example -O1 $safety @options -o "$output/ptah-counter" @link
    if ($LASTEXITCODE) { throw 'C3 application compilation failed.' }
    if ($Checks) {
        $tests = @()
        foreach ($directory in @($config.testDirectories) + @($backend.testDirectories)) { $tests += Get-ChildItem "$root/$directory" -Filter *.c3 -Recurse | Sort-Object FullName | ForEach-Object FullName }
        $tests = @($tests | ForEach-Object { $_.Substring($sourcePrefix.Length) })
        $verification = $native.Verification
        & $compiler compile @(Get-C3InputArguments (@($sources)+@($tests))) $config.testEntry -O1 $safety @options -o "$output/ptah-checks" @link @verification
        if ($LASTEXITCODE) { throw 'C3 focused-check compilation failed.' }
    }
    foreach ($file in $native.RuntimeFiles) { Copy-Item -LiteralPath $file -Destination $output }
    Write-Host "Built build/$Target/ptah-counter"
} finally { Pop-Location }
