param([switch]$Smoke, [string]$Target = 'windows-x64')
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
& "$PSScriptRoot/build.ps1" -Target $Target
if ($Smoke) { & "$root/build/$Target/gpui-c3.exe" --smoke }
else { & "$root/build/$Target/gpui-c3.exe" }
if ($LASTEXITCODE) { throw "Demo exited $LASTEXITCODE" }
