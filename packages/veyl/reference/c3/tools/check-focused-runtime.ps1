# Focused native entry; no project window or GPU smoke unless authored by entry.
[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidatePattern('^tests/focused/[A-Za-z0-9_-]+\.c3$')][string]$Entry,
    [string[]]$Include=@(), [switch]$Fast, [switch]$Unchecked, [string]$Wave
)
. "$PSScriptRoot/lib/quiet-gate.ps1"
if (Invoke-QuietGate $PSCommandPath $MyInvocation.PSCommandPath $PSBoundParameters) { return }
$VerbosePreference = 'SilentlyContinue'  # here -Verbose only means "show the full output"
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot -Parent
. "$PSScriptRoot/lib/verification-wave.ps1"
. "$PSScriptRoot/lib/project.ps1"
$waveState=Get-VerificationWave $root $Wave
# Frozen waves were layer-gated at freeze (manifest stamp checked above).
if(!$waveState){Invoke-LayerBoundaryCheck $root}
$config=if($waveState){$waveState.Config}else{Get-Content "$root/config/targets.json" -Raw|ConvertFrom-Json}
$backend=Get-VerificationBackend $root $waveState $config.targets.'windows-x64'
. "$PSScriptRoot/build/windows.ps1"
$mode=if($Unchecked){'unchecked'}else{'checked'}
$optimization=if($Fast){'-O0'}else{'-O1'}
$name=[IO.Path]::GetFileNameWithoutExtension($Entry)
$case="focused-$name"
if($waveState){$case+='-'+$optimization.TrimStart('-').ToLowerInvariant()}
$output=Get-VerificationOutput $root $waveState $case $mode "build/focused-$name/$mode-$($optimization.TrimStart('-'))"
New-Item -ItemType Directory -Path $output -Force|Out-Null
$inputRoot=if($waveState){$waveState.InputRoot}else{$root}
$focused=@(foreach($path in @($Include)+@($Entry)){
    if($path -notmatch '^(tests|src/testing)/[A-Za-z0-9_/-]+\.c3$'){throw "Invalid focused test input: $path"}
    Resolve-VerificationInput $root $waveState $path -Relative
})
$native=Build-WindowsNative $root $output $backend $false $false $inputRoot
$sources=if($waveState){@(Get-VerificationSources $root $waveState 'runtime' -Relative)}else{
    @(Get-ProjectSources $root $config $backend|ForEach-Object{Get-VerificationRelativePath $root $_})
}
$safety=if($Unchecked){'--safe=no'}else{'--safe=yes'}
# BEGIN SCOPED VERIFICATION COMPILE
Push-Location -LiteralPath $inputRoot
try{
    & "$root/$($backend.compiler)" compile @(Get-C3InputArguments $sources) @focused $optimization $safety @($native.CompilerOptions) -o "$output/focused" @($native.Link)
}finally{Pop-Location}
# END SCOPED VERIFICATION COMPILE
if($LASTEXITCODE){throw 'Focused runtime compilation failed.'}
foreach($file in $native.RuntimeFiles){Copy-Item -LiteralPath $file -Destination $output}
& "$output/focused.exe"
if($LASTEXITCODE){throw 'Focused runtime checks failed.'}
Write-Host "Focused native entry passed: $Entry ($optimization $safety); full-suite qualification is separate."
