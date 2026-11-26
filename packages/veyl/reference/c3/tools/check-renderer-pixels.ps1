# Explicit headless GPU rendering/readback; no window, surface or presentation.
[CmdletBinding()]
param([switch]$Unchecked)
. "$PSScriptRoot/lib/quiet-gate.ps1"
if (Invoke-QuietGate $PSCommandPath $MyInvocation.PSCommandPath $PSBoundParameters) { return }
$VerbosePreference = 'SilentlyContinue'  # here -Verbose only means "show the full output"
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$config = Get-Content "$root/config/targets.json" -Raw | ConvertFrom-Json
$backend = $config.targets.'windows-x64'
. "$PSScriptRoot/lib/project.ps1"
. "$PSScriptRoot/build/windows.ps1"
$output = "$root/build/renderer-pixels"
New-Item -ItemType Directory -Path $output -Force | Out-Null
$native = Build-WindowsNative $root $output $backend $false $false
# Root-relative sources keep the compile below the Windows command-line limit.
$sources = @(Get-ProjectSources $root $config $backend | ForEach-Object { [IO.Path]::GetRelativePath($root,$_).Replace('\','/') })
$link = $native.Link
$options = $native.CompilerOptions
$safety = if ($Unchecked) { '--safe=no' } else { '--safe=yes' }
Push-Location -LiteralPath $root
try {
    & "$root/$($backend.compiler)" compile @(Get-C3InputArguments $sources) "$root/tests/data/font_fixture.c3" "$root/tests/renderer/pixels.c3" -O1 $safety @options -o "$output/renderer-pixels" @link
} finally { Pop-Location }
if ($LASTEXITCODE) { throw 'Offscreen pixel check compilation failed.' }
foreach ($file in $native.RuntimeFiles) { Copy-Item -LiteralPath $file -Destination $output }
& "$output/renderer-pixels.exe"
if ($LASTEXITCODE) { throw 'Actual offscreen GPU pixel comparison failed.' }
