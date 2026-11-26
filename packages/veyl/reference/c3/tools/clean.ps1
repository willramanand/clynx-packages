# Remove reproducible output after verification; preserve source and pinned caches.
[CmdletBinding(SupportsShouldProcess)]
param([ValidateRange(1,20)][int]$KeepWaves=2,[switch]$WavesOnly,[datetime]$Before=[datetime]::MaxValue,[switch]$LegacyOutputs,
    [ValidatePattern('^[A-Za-z0-9][A-Za-z0-9_-]{0,63}$')][string[]]$PreserveWaves=@())
$ErrorActionPreference='Stop'
$workspace=[IO.Path]::GetFullPath((Split-Path $PSScriptRoot -Parent))
$build=[IO.Path]::GetFullPath((Join-Path $workspace 'build'))
if(!(Test-Path -LiteralPath $build -PathType Container)){return}
$prefix=$build+[IO.Path]::DirectorySeparatorChar
function Assert-BuildDirectory([IO.DirectoryInfo]$Directory) {
    $resolved=[IO.Path]::GetFullPath($Directory.FullName)
    if(!$resolved.StartsWith($prefix,[StringComparison]::OrdinalIgnoreCase)) {throw "Cleanup target escapes build: $resolved"}
    if($Directory.Attributes -band [IO.FileAttributes]::ReparsePoint) {throw "Cleanup refuses redirected directory: $resolved"}
    # Refuse junctions anywhere beneath the target rather than following them.
    foreach($child in Get-ChildItem -LiteralPath $resolved -Directory -Recurse -Force) {
        if($child.Attributes -band [IO.FileAttributes]::ReparsePoint){throw "Cleanup refuses redirected child: $($child.FullName)"}
    }
    return $resolved
}
if((Get-Item -LiteralPath $build).Attributes -band [IO.FileAttributes]::ReparsePoint){throw 'Build directory must not be redirected.'}
$candidates=[Collections.Generic.List[IO.DirectoryInfo]]::new()
$waves=Join-Path $build 'verification-waves'
if(Test-Path -LiteralPath $waves -PathType Container) {
    if((Get-Item -LiteralPath $waves).Attributes -band [IO.FileAttributes]::ReparsePoint){throw 'Wave directory must not be redirected.'}
    $ordered=@(Get-ChildItem -LiteralPath $waves -Directory | Sort-Object LastWriteTime -Descending)
    foreach($directory in $ordered | Select-Object -Skip $KeepWaves){if($directory.Name -in $PreserveWaves){continue};if($directory.LastWriteTime -lt $Before){$candidates.Add($directory)}}
}
if(!$WavesOnly) {
    $keep=@('verification-waves','windows-prototype','windows-x64','prototype-preview','design-reference-review',
        'layout-native','path-native','svg-native','text-native','image-native','accessibility-native')
    # Known generated test/build families only. Unknown folders remain untouched.
    foreach($directory in Get-ChildItem -LiteralPath $build -Directory) {
        if($directory.Name -in $keep){continue}
        if($directory.LastWriteTime -ge $Before){continue}
        $historical='^t[0-9]+-(?:native|portable|checked|unchecked|inputs|oracle|pixels|draft[0-9]*|profile|prep|checks|rejections?|focus|O[01])(?:-(?:native|portable|checked|unchecked|inputs|oracle|pixels|draft[0-9]*|profile|prep|checks|rejections?|focus|O[01]))*$'
        if($directory.Name -match $historical -or $directory.Name -match '^(?:focused-|portable-|runtime-|windows-prototype-|verified-|native-provider-|prototype-|subpixel-pixels-).+$' -or
           $directory.Name -in @('backend-pixels','background-pixels','color-text','context-facade','app-default-control',
               'displays','font-fallbacks','glyph-public-checks','grayscale-sdk','native-idle','paragraph-asan',
               'path-shader','taffy-probe','text-system','typography','window-action-compile-fail','cleartype-native',
               'action-payload-compile-fail','app-action-compile-fail','automatic-native-focused','context-facade-negative',
               'core-counter-compile','focus-scope-focused','font-names-negative','font-set-negative','line-cache-negative',
               'text-line-negative','renderer-pixels','background-pixels','color-pixels','force-width-pixels',
               'styled-wrapped-pixels','subpixel-glyph-pixels','subpixel-pixels','subpixel-tree','window-text-pixels')) {
            $candidates.Add($directory)
        }
    }
}
$removed=0
foreach($directory in $candidates) {
    $target=Assert-BuildDirectory $directory
    if($PSCmdlet.ShouldProcess($target,'Remove stale generated build directory')) {
        Remove-Item -LiteralPath $target -Recurse -Force
        $removed++
    }
}
Write-Host "Cleanup: $($candidates.Count) stale directories selected; $removed removed. Kept $KeepWaves latest waves, $($PreserveWaves.Count) named wave exceptions, canonical builds and dependency caches."
if($LegacyOutputs -and !$WavesOnly) {
    # Older numbered experiments predate build/. Remove compiled artifacts only;
    # their source probes, upstream references, logs and manifests remain intact.
    $legacy=Join-Path $workspace '.local'
    if(Test-Path -LiteralPath $legacy -PathType Container) {
        if((Get-Item -LiteralPath $legacy).Attributes -band [IO.FileAttributes]::ReparsePoint){throw 'Legacy output root must not be redirected.'}
        $legacyPrefix=[IO.Path]::GetFullPath($legacy)+[IO.Path]::DirectorySeparatorChar
        $artifacts=[Collections.Generic.List[string]]::new()
        foreach($directory in Get-ChildItem -LiteralPath $legacy -Directory) {
            if($directory.Name -notmatch '^t[0-9]+-[A-Za-z0-9_-]+$'){continue}
            $target=[IO.Path]::GetFullPath($directory.FullName)
            if(!$target.StartsWith($legacyPrefix,[StringComparison]::OrdinalIgnoreCase)){throw "Legacy target escapes root: $target"}
            if($directory.Attributes -band [IO.FileAttributes]::ReparsePoint){throw "Legacy output is redirected: $target"}
            foreach($child in Get-ChildItem -LiteralPath $target -Directory -Recurse -Force) {
                if($child.Attributes -band [IO.FileAttributes]::ReparsePoint){throw "Legacy output contains redirected child: $($child.FullName)"}
            }
            foreach($file in Get-ChildItem -LiteralPath $target -File -Recurse -Force) {
                if($file.LastWriteTime -ge $Before){continue}
                if($file.Attributes -band [IO.FileAttributes]::ReparsePoint){throw "Legacy artifact is redirected: $($file.FullName)"}
                if($file.Extension -in @('.exe','.dll','.pdb','.obj','.lib','.exp','.rlib','.rmeta','.o','.a')) {
                    $artifact=[IO.Path]::GetFullPath($file.FullName)
                    if(!$artifact.StartsWith($target+[IO.Path]::DirectorySeparatorChar,[StringComparison]::OrdinalIgnoreCase)){throw "Legacy artifact escapes target: $artifact"}
                    $artifacts.Add($artifact)
                }
            }
        }
        $retired=0
        foreach($artifact in $artifacts) {
            if($PSCmdlet.ShouldProcess($artifact,'Remove historical compiled artifact')) {Remove-Item -LiteralPath $artifact -Force;$retired++}
        }
        Write-Host "Legacy cleanup: $($artifacts.Count) compiled artifacts selected; $retired removed. Preserved sources, logs and pinned dependency directories."
    }
}
