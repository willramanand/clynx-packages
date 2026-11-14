[CmdletBinding()]
param([switch]$Unchecked, [switch]$Fast, [switch]$Update)
. "$PSScriptRoot/lib/quiet-gate.ps1"
if (Invoke-QuietGate $PSCommandPath $MyInvocation.PSCommandPath $PSBoundParameters) { return }
$VerbosePreference = 'SilentlyContinue'  # here -Verbose only means "show the full output"
# Framework compiler checks (FW-C): builds config/targets.json frameworkTargets.compiler-checks standalone (framework
# layer only; never engine sources, R9) and runs it against the repository root. -Update rewrites parse goldens.
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
. "$PSScriptRoot/lib/verification-wave.ps1"
. "$PSScriptRoot/lib/project.ps1"
$compiler = "$root/.local/toolchain/c3/c3c.exe"
$config = Get-Content "$root/config/targets.json" -Raw | ConvertFrom-Json
$target = $config.frameworkTargets.'compiler-checks'
if (!$target) { throw 'config/targets.json has no frameworkTargets.compiler-checks entry.' }
$sources = @()
foreach ($directory in $target.sourceDirectories) {
    $sources += Get-ChildItem "$root/$directory" -Filter *.c3 -Recurse | Sort-Object FullName | ForEach-Object FullName
}
$sources = @($sources | ForEach-Object { Get-VerificationRelativePath $root $_ })
$safety = if ($Unchecked) { '--safe=no' } else { '--safe=yes' }
$optimization = if ($Fast) { '-O0' } else { '-O1' }
$suffix = if ($Fast) { '-fast' } else { '' }
$output = "$root/build/$($target.output)$suffix"
New-Item -ItemType Directory -Path $output -Force | Out-Null
Push-Location -LiteralPath $root
try {
    & $compiler compile @(Get-C3InputArguments $sources) $optimization $safety --wincrt=dynamic --fp-math=strict -o "$output/framework-checks"
} finally { Pop-Location }
if ($LASTEXITCODE) { throw 'Framework compiler check compilation failed.' }
$arguments = @($root)
if ($Update) { $arguments += '--update' }
& "$output/framework-checks.exe" @arguments
if ($LASTEXITCODE) { throw 'Framework compiler checks failed.' }
Write-Host "Framework compiler checks passed ($optimization $safety)."
