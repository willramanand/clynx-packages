# Explicit offscreen unequal-channel coverage readback; no window or surface.
[CmdletBinding()]
param([switch]$Unchecked,[string]$Wave,[ValidateSet('Auto','DX12','Vulkan')][string]$Backend='Auto')
. "$PSScriptRoot/lib/quiet-gate.ps1"
if (Invoke-QuietGate $PSCommandPath $MyInvocation.PSCommandPath $PSBoundParameters) { return }
$VerbosePreference = 'SilentlyContinue'  # here -Verbose only means "show the full output"
$ErrorActionPreference='Stop'
$Backend=@{auto='Auto';dx12='DX12';vulkan='Vulkan'}[$Backend.ToLowerInvariant()]
$root=Split-Path $PSScriptRoot -Parent
. "$PSScriptRoot/lib/verification-wave.ps1"
$waveState=Get-VerificationWave $root $Wave
$config=if($waveState){$waveState.Config}else{Get-Content "$root/config/targets.json" -Raw|ConvertFrom-Json}
$target=Get-VerificationBackend $root $waveState $config.targets.'windows-x64'
. "$PSScriptRoot/lib/project.ps1"
. "$PSScriptRoot/build/windows.ps1"
$mode=if($Unchecked){'unchecked'}else{'checked'}
$case='subpixel-pixels-'+$Backend.ToLowerInvariant()
$output=Get-VerificationOutput $root $waveState $case $mode "build/$case-$mode"
New-Item -ItemType Directory -Path $output -Force|Out-Null
$compileRoot=if($waveState){$waveState.InputRoot}else{$root}
$native=Build-WindowsNative $root $output $target $false $false $compileRoot
$sources=if($waveState){@(Get-VerificationSources $root $waveState 'runtime' -Relative)}else{
    @(Get-ProjectSources $root $config $target|ForEach-Object{Get-VerificationRelativePath $root $_})
}
$focused=@(foreach($path in @('tests/data/font_fixture.c3','tests/renderer/subpixel_pixels.c3')){
    Resolve-VerificationInput $root $waveState $path -Relative
})
$safety=if($Unchecked){'--safe=no'}else{'--safe=yes'}
Push-Location -LiteralPath $compileRoot
try{
    & "$root/$($target.compiler)" compile @(Get-C3InputArguments $sources) @focused -O1 $safety @($native.CompilerOptions) -o "$output/subpixel-pixels" @($native.Link)
}finally{Pop-Location}
if($LASTEXITCODE){throw 'Subpixel pixel compilation failed.'}
foreach($file in $native.RuntimeFiles){Copy-Item -LiteralPath $file -Destination $output}
& "$output/subpixel-pixels.exe" $Backend
if($LASTEXITCODE){throw 'Actual per-channel GPU comparison failed.'}
