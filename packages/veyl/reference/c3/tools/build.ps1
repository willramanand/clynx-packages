param([switch]$Unchecked, [switch]$Checks, [switch]$CheckWindow, [string]$Target = 'windows-x64')
$ErrorActionPreference = 'Stop'
& "$PSScriptRoot/build-project.ps1" @PSBoundParameters
