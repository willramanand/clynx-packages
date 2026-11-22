# Test helper (RQ-13 S4): run the MSVC x64 cl found by tools/lib/msvc.ps1 (vswhere + pinned Windows SDK INCLUDE)
# with the given arguments; cl's exit code propagates. Used by tests/shaders/test_hostcode.py.
$ErrorActionPreference = 'Stop'
. "$(Split-Path (Split-Path $PSScriptRoot -Parent) -Parent)/tools/lib/msvc.ps1"
$msvc = Get-Msvc
& $msvc.Cl @args
exit $LASTEXITCODE
