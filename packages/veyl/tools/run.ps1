param([switch]$Smoke)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
& "$PSScriptRoot/build.ps1"
if ($Smoke) { & "$root/build/gpui-c3.exe" --smoke }
else { & "$root/build/gpui-c3.exe" }
if ($LASTEXITCODE) { throw "Demo exited $LASTEXITCODE" }
