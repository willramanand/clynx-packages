param([switch]$Unchecked)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$compiler = "$root/.local/toolchain/c3/c3c.exe"
. "$PSScriptRoot/build/layout.ps1"
$layout = Build-LayoutNative $root
. "$PSScriptRoot/build/path.ps1"
$pathKernel = Build-PathNative $root
. "$PSScriptRoot/build/svg.ps1"
$svgKernel = Build-SvgNative $root
. "$root/tools/build/text.ps1"
$textKernel = Build-TextNative $root
$config = Get-Content "$root/config/targets.json" -Raw | ConvertFrom-Json
$sources = @()
foreach ($directory in $config.portableCheckDirectories) { $sources += Get-ChildItem "$root/$directory" -Filter *.c3 -Recurse | Sort-Object FullName | ForEach-Object FullName }
foreach ($file in $config.portableCheckFiles) { $sources += "$root/$file" }
$sources += Get-ChildItem "$root/tests/unit" -Filter *.c3 | Where-Object Name -ne runner.c3 | Sort-Object FullName | ForEach-Object FullName
$safety = if ($Unchecked) { '--safe=no' } else { '--safe=yes' }
$output = "$root/build/portable-checks"
New-Item -ItemType Directory -Path $output -Force | Out-Null
$link = $layout.Link + $pathKernel.Link + $svgKernel.Link + $textKernel.Link
& $compiler compile @sources -O1 $safety --wincrt=dynamic -o "$output/core-ui-checks" @link
if ($LASTEXITCODE) { throw 'Portable core/UI compilation failed.' }
foreach ($file in ($layout.RuntimeFiles + $pathKernel.RuntimeFiles + $svgKernel.RuntimeFiles + $textKernel.RuntimeFiles)) { Copy-Item -LiteralPath $file -Destination $output }
& "$output/core-ui-checks.exe"
if ($LASTEXITCODE) { throw 'Portable core/UI checks failed.' }
