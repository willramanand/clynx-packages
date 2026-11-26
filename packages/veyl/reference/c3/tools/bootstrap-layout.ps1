$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
. "$PSScriptRoot/build/layout.ps1"
$layout = Build-LayoutNative $root $true
Write-Host "Pinned layout dependency ready under $($layout.Output)."
