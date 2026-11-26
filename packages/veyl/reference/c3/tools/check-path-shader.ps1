# Explicit headless GPU-device check; no native window or surface is created.
[CmdletBinding()]
param()
. "$PSScriptRoot/lib/quiet-gate.ps1"
if (Invoke-QuietGate $PSCommandPath $MyInvocation.PSCommandPath $PSBoundParameters) { return }
$VerbosePreference = 'SilentlyContinue'  # here -Verbose only means "show the full output"
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$config = Get-Content "$root/config/targets.json" -Raw | ConvertFrom-Json
$backend = $config.targets.'windows-x64'
. "$PSScriptRoot/lib/project.ps1"
. "$PSScriptRoot/build/windows.ps1"
$output = "$root/build/path-shader"
New-Item -ItemType Directory -Path $output -Force | Out-Null
$native = Build-WindowsNative $root $output $backend $false $false
# Root-relative sources keep the compile below the Windows command-line limit.
$sources = @(Get-ProjectSources $root $config $backend | ForEach-Object { [IO.Path]::GetRelativePath($root,$_).Replace('\','/') })
$link = $native.Link
$options = $native.CompilerOptions
Push-Location -LiteralPath $root
try {
    & "$root/$($backend.compiler)" compile @(Get-C3InputArguments $sources) "$root/tests/renderer/path_shader.c3" -O1 --safe=yes @options -o "$output/path-shader" @link
} finally { Pop-Location }
if ($LASTEXITCODE) { throw 'Headless shader check compilation failed.' }
foreach ($file in $native.RuntimeFiles) { Copy-Item -LiteralPath $file -Destination $output }
& "$output/path-shader.exe"
if ($LASTEXITCODE) { throw 'Actual headless wgpu shader/pipeline validation failed.' }
