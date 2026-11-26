[CmdletBinding()]
param([switch]$Bootstrap, [switch]$Unchecked)
. "$PSScriptRoot/lib/quiet-gate.ps1"
if (Invoke-QuietGate $PSCommandPath $MyInvocation.PSCommandPath $PSBoundParameters) { return }
$VerbosePreference = 'SilentlyContinue'  # here -Verbose only means "show the full output"
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$probe = Join-Path $root 'experiments/taffy-bridge'
$output = Join-Path $root 'build/taffy-probe/release'
. "$PSScriptRoot/build/layout.ps1"
$layout = Build-LayoutNative $root ([bool]$Bootstrap)
New-Item -ItemType Directory -Path $output -Force | Out-Null
foreach ($file in $layout.RuntimeFiles) { Copy-Item -LiteralPath $file -Destination $output }
$safety = if ($Unchecked) { '--safe=no' } else { '--safe=yes' }
$compiler = Join-Path $root '.local/toolchain/c3/c3c.exe'
$sources = @(Get-ChildItem "$probe/c3" -Filter *.c3 | Sort-Object FullName | ForEach-Object FullName)
$sources += "$root/src/ui/layout/measurement.c3"
$link = $layout.Link
& $compiler compile @sources -O1 $safety --wincrt=dynamic --fp-math=strict -o "$output/taffy-checks" @link
if ($LASTEXITCODE) { throw 'Taffy C3 bridge compilation failed.' }
& "$output/taffy-checks.exe"
if ($LASTEXITCODE) { throw 'Taffy C3 bridge checks failed.' }
