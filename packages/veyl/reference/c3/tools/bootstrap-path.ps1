$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
. "$PSScriptRoot/build/path.ps1"
$pathKernel = Build-PathNative $root $true
Write-Host "Pinned path kernel ready under $($pathKernel.Output)."
