# Capture actual prototype screens through the GPU without opening a window.
param([switch]$Unchecked)
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot -Parent
. "$PSScriptRoot/lib/project.ps1"
. "$PSScriptRoot/lib/python.ps1"
. "$PSScriptRoot/build/windows.ps1"
$config=Get-Content "$root/config/targets.json" -Raw | ConvertFrom-Json
$backend=$config.targets.'windows-x64'
$output=Join-Path $root 'build/prototype-preview'
New-Item -ItemType Directory -Path $output -Force | Out-Null
New-Item -ItemType Directory -Path (Join-Path $root 'build/windows-prototype') -Force | Out-Null
$sources=@(Get-ProjectSources $root $config $backend | ForEach-Object {[IO.Path]::GetRelativePath($root,$_).Replace('\','/')} | Where-Object {!$_.StartsWith('src/kit/')})
$examples=@('examples/windows-prototype/notes.c3','examples/windows-prototype/model.c3','examples/windows-prototype/motion.c3','examples/windows-prototype/native_modal.c3','examples/windows-prototype/screens.c3','examples/windows-prototype/app.c3','examples/windows-prototype/services.c3','tests/renderer/prototype_preview.c3')
$safety=if($Unchecked){'--safe=no'}else{'--safe=yes'}
$hashed=@($sources)+$examples+@($backend.nativeSources)+@('config/targets.json','tools/check-prototype-preview.ps1','src/render/wgpu/shaders/quad.wgsl','examples/windows-prototype/assets/sample-pack.txt')
$hashed+=@('examples/windows-prototype/assets/preview.gif','native/image/Cargo.toml','native/image/Cargo.lock','native/image/pin.json')
$hashed+=@(Get-ChildItem "$root/native/image/src","$root/native/image/tests" -File -Recurse | ForEach-Object {[IO.Path]::GetRelativePath($root,$_.FullName).Replace('\','/')})
$hashed+=@(Get-ChildItem "$root/src/platform/windows/native" -Filter '*.h' -Recurse | ForEach-Object {[IO.Path]::GetRelativePath($root,$_.FullName).Replace('\','/')})
$records=@(foreach($path in $hashed | Sort-Object -Unique){@{path=$path;sha256=(Get-FileHash "$root/$path" -Algorithm SHA256).Hash.ToLowerInvariant()}})
$nativeResult=Build-WindowsNative $root $output $backend $false $false
Push-Location -LiteralPath $root
try {
    & "$root/$($backend.compiler)" compile @(Get-C3InputArguments $sources) @examples -O1 $safety @($nativeResult.CompilerOptions) -o "$output/prototype-preview" @($nativeResult.Link)
    if($LASTEXITCODE){throw 'Prototype preview compilation failed.'}
    foreach($record in $records){if((Get-FileHash "$root/$($record.path)" -Algorithm SHA256).Hash.ToLowerInvariant() -ne $record.sha256){throw "Prototype preview input changed during compilation: $($record.path)"}}
    foreach($file in $nativeResult.RuntimeFiles){Copy-Item -LiteralPath $file -Destination $output}
    & "$output/prototype-preview.exe"
    if($LASTEXITCODE){throw 'Prototype GPU capture failed.'}
} finally {Pop-Location}
$python=Get-ProjectPython
@'
from pathlib import Path
import struct,sys,zlib,json
directory=Path(sys.argv[1])
def chunk(kind,data):
    return struct.pack('>I',len(data))+kind+data+struct.pack('>I',zlib.crc32(kind+data)&0xffffffff)
for name,width,height in [(base+suffix,width,height) for base in ['glacier-overview','copper-library'] for suffix,width,height in [('',1160,780),('-144dpi',1740,1170),('-192dpi',2320,1560)]]:
    primary=(directory/(name+'.rgba')).read_bytes()
    alternate=(directory/(name+'.rgba.tile-offset.rgba')).read_bytes()
    for suffix,raw in [('',primary),('-tile-offset',alternate)]:
        if len(raw)!=width*height*4: raise ValueError('Unexpected RGBA capture length')
        rows=b''.join(b'\0'+raw[y*width*4:(y+1)*width*4] for y in range(height))
        png=b'\x89PNG\r\n\x1a\n'+chunk(b'IHDR',struct.pack('>IIBBBBB',width,height,8,6,0,0,0))+chunk(b'IDAT',zlib.compress(rows))+chunk(b'IEND',b'')
        (directory/(name+suffix+'.png')).write_bytes(png)
    changes=[]
    for offset in range(0,len(primary),4):
        before=list(primary[offset:offset+4]);after=list(alternate[offset:offset+4])
        if max(abs(a-b) for a,b in zip(before,after))>1:
            changes.append({'x':offset//4%width,'y':offset//4//width,'primary_rgba':before,'alternate_rgba':after})
    (directory/(name+'-tile-differences.json')).write_text(json.dumps({'width':width,'height':height,'policy':'Text/geometry <=1 channel step; larger differences admitted only at actual image-quad integer UV boundaries. Float tie inference; both images and every location retained.','pixels':changes},indent=2))
    print(directory/(name+'.png'))
'@ | & $python - (Join-Path $root 'build/windows-prototype')
if($LASTEXITCODE){throw 'Prototype PNG encoding failed.'}
$captures=@(Get-ChildItem "$root/build/windows-prototype" -Filter '*.png' | Where-Object {$_.BaseName -match '^(glacier-overview|copper-library)(-144dpi|-192dpi)?$'} | ForEach-Object {@{path=[IO.Path]::GetRelativePath($root,$_.FullName).Replace('\','/');sha256=(Get-FileHash $_.FullName -Algorithm SHA256).Hash.ToLowerInvariant()}})
$tileEvidence=@(Get-ChildItem "$root/build/windows-prototype" -File | Where-Object {$_.Name -match '^(glacier-overview|copper-library)(-144dpi|-192dpi)?-tile-(offset.png|differences.json)$'} | ForEach-Object {@{path=[IO.Path]::GetRelativePath($root,$_.FullName).Replace('\','/');sha256=(Get-FileHash $_.FullName -Algorithm SHA256).Hash.ToLowerInvariant()}})
[IO.File]::WriteAllText("$output/preview-inputs.json",([ordered]@{sources=$records;optimization='-O1';safety=$safety;kit_sources=$false;scope='Production C3, native sources/project native headers, shader, configuration, capture entry and sample asset; SDK/compiler/pinned native dependency caches external.';binary_sha256=(Get-FileHash "$output/prototype-preview.exe" -Algorithm SHA256).Hash.ToLowerInvariant();captures=$captures;tile_evidence=$tileEvidence}|ConvertTo-Json -Depth 10),[Text.UTF8Encoding]::new($false))
