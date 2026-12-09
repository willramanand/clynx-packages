# Explicit development setup only. Normal builds remain locked and offline.
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot -Parent
. "$PSScriptRoot/build/accessibility.ps1"
$result=Build-AccessibilityNative $root -Bootstrap $true
Write-Host "Pinned accessibility bridge ready at $($result.Output)"
