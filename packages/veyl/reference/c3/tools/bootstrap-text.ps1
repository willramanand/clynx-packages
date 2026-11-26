$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
. "$PSScriptRoot/build/text.ps1"
$textKernel = Build-TextNative $root $true
Write-Host "Pinned text kernel ready under $($textKernel.Output)."
