# Focused native font-fallbacks/SDK probe; no window, surface or GPU device.
[CmdletBinding()]
param([switch]$Unchecked)
. "$PSScriptRoot/lib/quiet-gate.ps1"
if (Invoke-QuietGate $PSCommandPath $MyInvocation.PSCommandPath $PSBoundParameters) { return }
$VerbosePreference = 'SilentlyContinue'  # here -Verbose only means "show the full output"
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot -Parent
$config=Get-Content "$root/config/targets.json" -Raw | ConvertFrom-Json
$backend=$config.targets.'windows-x64'
. "$PSScriptRoot/lib/project.ps1"
. "$PSScriptRoot/build/windows.ps1"
$output="$root/build/font-fallbacks"
New-Item -ItemType Directory -Path $output -Force | Out-Null
$native=Build-WindowsNative $root $output $backend $false $false
$cl=Get-ChildItem 'C:/Program Files/Microsoft Visual Studio' -Filter cl.exe -Recurse |
    Where-Object { $_.FullName -match '\\bin\\Hostx64\\x64\\cl.exe$' } |
    Sort-Object FullName -Descending | Select-Object -First 1
& $cl.FullName /nologo /c /std:c++17 /W4 /WX /O2 /MD "/Fo$output/dwrite.obj" "$root/tests/abi/dwrite.cpp"
if ($LASTEXITCODE) { throw 'Independent font fallback ABI compilation failed.' }
# Root-relative sources keep the compile below the Windows command-line limit.
$sources=@(Get-ProjectSources $root $config $backend | ForEach-Object { [IO.Path]::GetRelativePath($root,$_).Replace('\','/') })
$safety=if ($Unchecked) { '--safe=no' } else { '--safe=yes' }
Push-Location -LiteralPath $root
try {
    & "$root/$($backend.compiler)" compile @(Get-C3InputArguments $sources) "$root/tests/data/font_fixture.c3" "$root/tests/platform/windows/dwrite_abi.c3" "$root/tests/unit/font_fallbacks.c3" "$root/tests/platform/windows/font_fallbacks.c3" "$root/tests/renderer/font_fallbacks.c3" -O1 $safety @($native.CompilerOptions) -o "$output/font-fallbacks" @($native.Link) -z "$output/dwrite.obj"
} finally { Pop-Location }
if ($LASTEXITCODE) { throw 'Font fallback check compilation failed.' }
foreach ($file in $native.RuntimeFiles) { Copy-Item -LiteralPath $file -Destination $output }
& "$output/font-fallbacks.exe"
if ($LASTEXITCODE) { throw 'Actual DirectWrite font fallback checks failed.' }
