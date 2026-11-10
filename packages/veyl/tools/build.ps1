param([switch]$Unchecked, [switch]$CheckWindow)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
Push-Location $root
try {
    $compiler = Join-Path $root '.local/toolchain/c3/c3c.exe'
    if (!(Test-Path $compiler)) { throw 'Run ./tools/bootstrap.ps1 first.' }
    $cl = Get-ChildItem 'C:\Program Files\Microsoft Visual Studio' -Filter cl.exe -Recurse |
        Where-Object { $_.FullName -match '\\bin\\Hostx64\\x64\\cl.exe$' } |
        Sort-Object FullName -Descending | Select-Object -First 1
    if (!$cl) { throw 'Visual Studio C++ x64 build tools are required.' }
    $msvc = Split-Path (Split-Path (Split-Path (Split-Path $cl.FullName -Parent) -Parent) -Parent) -Parent
    $sdk = 'C:\Program Files (x86)\Windows Kits\10'
    $version = (Get-ChildItem "$sdk/Lib" -Directory | Sort-Object Name -Descending | Select-Object -First 1).Name
    $env:INCLUDE = "$msvc/include;$sdk/Include/$version/ucrt;$sdk/Include/$version/shared;$sdk/Include/$version/um"
    New-Item -ItemType Directory -Path build -Force | Out-Null
    & $cl.FullName /nologo /c /std:c11 /W4 /WX /O2 /MD /Fobuild/window.obj native/window.c
    if ($LASTEXITCODE) { throw 'Native window adapter compilation failed.' }
    if ($CheckWindow) {
        & $cl.FullName /nologo /std:c11 /W4 /WX /O2 /MD /Fobuild/window-input-check.obj /Febuild/window-input-check.exe tests/window-input-check.c build/window.obj /link "/LIBPATH:$msvc/lib/x64" "/LIBPATH:$sdk/Lib/$version/um/x64" "/LIBPATH:$sdk/Lib/$version/ucrt/x64" user32.lib gdi32.lib
        if ($LASTEXITCODE) { throw 'Native input check compilation failed.' }
        & ./build/window-input-check.exe
        if ($LASTEXITCODE) { throw 'Native input check failed.' }
    }
    & $cl.FullName /nologo /c /std:c11 /W4 /WX /O2 /MD /I.local/wgpu/include /Fobuild/wgpu_abi.obj native/generated_wgpu_abi.c
    if ($LASTEXITCODE) { throw 'C ABI verification compilation failed.' }
    & $cl.FullName /nologo /c /std:c++17 /W4 /WX /O2 /MD /Fobuild/text_abi.obj native/text_abi.cpp
    if ($LASTEXITCODE) { throw 'Text SDK verification compilation failed.' }
    $sources = @(Get-ChildItem src -Filter *.c3 -Recurse | ForEach-Object FullName)
    $safety = if ($Unchecked) { '--safe=no' } else { '--safe=yes' }
    & $compiler compile @sources -O1 $safety --wincrt=dynamic -o build/gpui-c3 -z build/window.obj -z build/wgpu_abi.obj -z build/text_abi.obj -z .local/wgpu/lib/wgpu_native.dll.lib -l user32 -l dwrite -l gdi32
    if ($LASTEXITCODE) { throw 'C3 compilation failed.' }
    Copy-Item -LiteralPath .local/wgpu/lib/wgpu_native.dll -Destination build/wgpu_native.dll
    Write-Host 'Built build/gpui-c3.exe'
} finally { Pop-Location }
