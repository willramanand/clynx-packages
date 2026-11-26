# Focused actual DirectWrite CPU execution, no window or GPU-device request.
[CmdletBinding()]
param([switch]$Unchecked)
. "$PSScriptRoot/lib/quiet-gate.ps1"
if (Invoke-QuietGate $PSCommandPath $MyInvocation.PSCommandPath $PSBoundParameters) { return }
$VerbosePreference = 'SilentlyContinue'  # here -Verbose only means "show the full output"
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$config = Get-Content "$root/config/targets.json" -Raw | ConvertFrom-Json
$backend = $config.targets.'windows-x64'
. "$PSScriptRoot/lib/project.ps1"
. "$PSScriptRoot/build/windows.ps1"
$output = "$root/build/typography"
New-Item -ItemType Directory -Path $output -Force | Out-Null
$native = Build-WindowsNative $root $output $backend $false $false
# Root-relative sources keep the compile below the Windows command-line limit.
$sources = @(Get-ProjectSources $root $config $backend | ForEach-Object { [IO.Path]::GetRelativePath($root,$_).Replace('\','/') })
$link = $native.Link
$options = $native.CompilerOptions
$safety = if ($Unchecked) { '--safe=no' } else { '--safe=yes' }
$fixtures = @("$root/tests/unit/text_system.c3", "$root/tests/platform/windows/text_system.c3", "$root/tests/unit/font_fallbacks.c3", "$root/tests/platform/windows/font_fallbacks.c3", "$root/tests/unit/color_text.c3", "$root/tests/platform/windows/color_text.c3", "$root/tests/unit/text_overflow.c3", "$root/tests/platform/windows/text_overflow.c3", "$root/tests/unit/wrapped_truncation.c3", "$root/tests/platform/windows/wrapped_truncation.c3", "$root/tests/unit/truncation.c3", "$root/tests/platform/windows/truncation.c3", "$root/tests/unit/paragraph.c3", "$root/tests/platform/windows/paragraph.c3", "$root/tests/unit/rich_wrap.c3", "$root/tests/platform/windows/rich_wrap.c3", "$root/tests/unit/wrapped_label.c3", "$root/tests/platform/windows/wrapped_label.c3", "$root/tests/unit/wrapped_text.c3", "$root/tests/platform/windows/wrapped_text.c3", "$root/tests/unit/text_wrap_plan.c3", "$root/tests/platform/windows/text_wrap_plan.c3", "$root/tests/data/font_fixture.c3", "$root/tests/unit/font_features.c3", "$root/tests/platform/windows/font_features.c3", "$root/tests/unit/font_runs.c3", "$root/tests/platform/windows/font_runs.c3", "$root/tests/unit/styled_text.c3", "$root/tests/platform/windows/styled_text.c3", "$root/tests/unit/line_options.c3", "$root/tests/platform/windows/line_options.c3", "$root/tests/unit/underlines.c3", "$root/tests/renderer/typography.c3")
Push-Location -LiteralPath $root
try {
    & "$root/$($backend.compiler)" compile @(Get-C3InputArguments $sources) @fixtures -O1 $safety @options -o "$output/typography" @link
} finally { Pop-Location }
if ($LASTEXITCODE) { throw 'Typography check compilation failed.' }
foreach ($file in $native.RuntimeFiles) { Copy-Item -LiteralPath $file -Destination $output }
& "$output/typography.exe"
if ($LASTEXITCODE) { throw 'Actual DirectWrite typography checks failed.' }
