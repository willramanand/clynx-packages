param([switch]$Fast, [switch]$Unchecked, [switch]$Mutation)
# fw::bundle container checks (framework-bundle.md step 1). Framework layer only: compiles framework/bundle +
# tests/framework/bundle with the C3 stdlib; no engine source, no native libs. Source roots + output name come from
# config/targets.json frameworkTargets.bundle-checks (R9 keeps that list inside framework/ and tests/framework/).
#   -Fast      -O0 (development preflight); default -O1 (optimized milestone check)
#   -Unchecked --safe=no; default --safe=yes (runtime lifetime/bounds checks stay on in optimized builds)
#   -Mutation  build with -D FW_BUNDLE_MUTATION: every corrupt fixture re-run with its own check disabled must change
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
. "$PSScriptRoot/lib/project.ps1"
$compiler = "$root/.local/toolchain/c3/c3c.exe"
$target = (Get-Content "$root/config/targets.json" -Raw | ConvertFrom-Json).frameworkTargets.'bundle-checks'
if (!$target) { throw 'config/targets.json has no frameworkTargets.bundle-checks entry.' }
$roots = @($target.sourceDirectories)
$optimization = if ($Fast) { '-O0' } else { '-O1' }
$safety = if ($Unchecked) { '--safe=no' } else { '--safe=yes' }
$case = $target.output + $(if ($Mutation) { '-mutation' } else { '' }) + $(if ($Fast) { '-fast' } else { '' }) + $(if ($Unchecked) { '-unchecked' } else { '-checked' })
$output = "$root/build/$case"
New-Item -ItemType Directory -Path $output -Force | Out-Null
$sources = foreach ($dir in $roots) { Get-ChildItem "$root/$dir" -Filter *.c3 -Recurse | Sort-Object FullName | ForEach-Object { [IO.Path]::GetRelativePath($root, $_.FullName) -replace '\\', '/' } }
$defines = if ($Mutation) { @('-D', 'FW_BUNDLE_MUTATION') } else { @() }
Push-Location -LiteralPath $root
try {
    & $compiler compile @(Get-C3InputArguments $sources) $optimization $safety --fp-math=strict @defines -o "$output/fw-bundle-checks"
    if ($LASTEXITCODE) { throw 'fw::bundle check compilation failed.' }
    & "$output/fw-bundle-checks.exe"
    if ($LASTEXITCODE) { throw "fw::bundle checks failed ($case)." }
} finally { Pop-Location }
Write-Host "fw::bundle checks passed ($optimization $safety$(if ($Mutation) { ' mutation' }))."
