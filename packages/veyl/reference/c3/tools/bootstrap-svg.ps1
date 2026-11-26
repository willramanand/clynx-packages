$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
. "$PSScriptRoot/build/svg.ps1"
$svgKernel = Build-SvgNative $root $true
Write-Host "Pinned SVG kernel ready under $($svgKernel.Output)."
