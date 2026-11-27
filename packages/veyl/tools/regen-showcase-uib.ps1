param(
    [string]$CruxBin = 'C:/repos/cairn/.claude/worktrees/rhift-cc/build-release/crux.exe'
)
$ErrorActionPreference = 'Stop'

& $CruxBin build --offline --release --manifest-path (Join-Path $PSScriptRoot '../tools/ptah-showcase/crux.toml')
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

& (Join-Path $PSScriptRoot '../tools/ptah-showcase/.crux/build/release/ptah_showcase.exe') --emit-uib
exit $LASTEXITCODE
