# Locate MSVC x64 tools via vswhere + the pinned Windows SDK (dependencies.json windows_sdk). Dot-source, then
# call Get-Msvc.
$script:SdkPin = (Get-Content -LiteralPath "$(Split-Path (Split-Path $PSScriptRoot -Parent) -Parent)/dependencies.json" -Raw |
    ConvertFrom-Json).windows_sdk
$script:SdkRoot = $script:SdkPin.root
$script:SdkVersion = $script:SdkPin.version
function Get-Msvc {
    $vswhere = "${env:ProgramFiles(x86)}/Microsoft Visual Studio/Installer/vswhere.exe"
    if (!(Test-Path -LiteralPath $vswhere)) { throw 'vswhere.exe not found; Visual Studio is required.' }
    $vs = & $vswhere -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
    if (!$vs) { throw 'Visual Studio with x64 C tools is required.' }
    $ver = (Get-Content -LiteralPath "$vs/VC/Auxiliary/Build/Microsoft.VCToolsVersion.default.txt").Trim()
    $msvc = "$vs/VC/Tools/MSVC/$ver"
    $sdk = $script:SdkRoot; $v = $script:SdkVersion
    if (!(Test-Path -LiteralPath "$sdk/Include/$v/um/d3d12.h")) { throw "Pinned Windows SDK $v is required." }
    foreach ($tool in 'cl.exe', 'dumpbin.exe') {
        if (!(Test-Path -LiteralPath "$msvc/bin/Hostx64/x64/$tool" -PathType Leaf)) {
            throw "MSVC $ver x64 $tool not found under $msvc/bin/Hostx64/x64 (install the VC x64 tools)."
        }
    }
    $env:INCLUDE ="$msvc/include;$sdk/Include/$v/ucrt;$sdk/Include/$v/shared;$sdk/Include/$v/um"
    [pscustomobject]@{
        Cl = "$msvc/bin/Hostx64/x64/cl.exe"
        Dumpbin = "$msvc/bin/Hostx64/x64/dumpbin.exe"
        LibPaths = @("/LIBPATH:$msvc/lib/x64", "/LIBPATH:$sdk/Lib/$v/um/x64", "/LIBPATH:$sdk/Lib/$v/ucrt/x64")
        Version = $ver
    }
}
