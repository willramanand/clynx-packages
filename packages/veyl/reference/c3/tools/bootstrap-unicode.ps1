$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/lib/python.ps1"
$python = Get-ProjectPython
& $python "$PSScriptRoot/bindings/unicode.py" --fetch
if ($LASTEXITCODE) { throw 'Pinned Unicode development data setup failed.' }
