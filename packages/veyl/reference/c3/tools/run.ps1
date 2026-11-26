param([switch]$Smoke, [string]$Target = 'windows-x64', [switch]$Multi)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
& "$PSScriptRoot/build.ps1" -Target $Target
if ($Multi -and $Smoke) { & "$root/build/$Target/ptah-counter.exe" --multi-smoke }
elseif ($Multi) { & "$root/build/$Target/ptah-counter.exe" --multi }
elseif ($Smoke) { & "$root/build/$Target/ptah-counter.exe" --smoke }
else { & "$root/build/$Target/ptah-counter.exe" }
if ($LASTEXITCODE) { throw "Demo exited $LASTEXITCODE" }
