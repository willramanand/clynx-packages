param([switch]$Headless)
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot -Parent
$binary=Join-Path $root 'build/windows-prototype/ptah-prototype.exe'
if(!(Test-Path -LiteralPath $binary)){throw 'Build the prototype first: ./tools/build-prototype.ps1'}
Push-Location -LiteralPath (Split-Path $binary -Parent)
try {
    if($Headless){& $binary --headless | Tee-Object -FilePath 'headless-report.txt'}
    else {& $binary}
    if($LASTEXITCODE){throw "Windows prototype exited with code $LASTEXITCODE"}
} finally {Pop-Location}
