function Build-WindowsNative($Root, $Output, $Backend, [bool]$Checks, [bool]$CheckWindow, $ProjectSourceRoot=$Root) {
    . "$Root/tools/build/layout.ps1"
    $layout = Build-LayoutNative $Root -ProjectSourceRoot $ProjectSourceRoot
    . "$Root/tools/build/path.ps1"
    $pathKernel = Build-PathNative $Root -ProjectSourceRoot $ProjectSourceRoot
    . "$Root/tools/build/svg.ps1"
    $svgKernel = Build-SvgNative $Root -ProjectSourceRoot $ProjectSourceRoot
    . "$Root/tools/build/image.ps1"
    $imageKernel = Build-ImageNative $Root -ProjectSourceRoot $ProjectSourceRoot
    . "$Root/tools/build/text.ps1"
    $textKernel = Build-TextNative $Root
    . "$Root/tools/build/accessibility.ps1"
    $accessibility = Build-AccessibilityNative $Root -ProjectSourceRoot $ProjectSourceRoot
    $cl = Get-ChildItem 'C:/Program Files/Microsoft Visual Studio/*/*/VC/Tools/MSVC/*/bin/Hostx64/x64/cl.exe' -File |
        Sort-Object FullName -Descending | Select-Object -First 1
    if (!$cl) { throw 'Visual Studio C++ x64 build tools are required.' }
    $msvc = Split-Path (Split-Path (Split-Path (Split-Path $cl.FullName -Parent) -Parent) -Parent) -Parent
    $sdk = 'C:\Program Files (x86)\Windows Kits\10'
    $version = '10.0.26100.0'
    if (!(Test-Path "$sdk/Include/$version/um/dwrite.h")) { throw "Pinned Windows SDK $version is required." }
    $env:INCLUDE = "$msvc/include;$sdk/Include/$version/ucrt;$sdk/Include/$version/shared;$sdk/Include/$version/um;$sdk/Include/$version/winrt"
    $objects = @()
    foreach ($file in $Backend.nativeSources) {
        $name = [IO.Path]::GetFileNameWithoutExtension($file)
        $object = Join-Path $Output "$name.obj"
        & $cl.FullName /nologo /c /std:c11 /W4 /WX /O2 /MD "/Fo$object" (Join-Path $Root $file) | Out-Host
        if ($LASTEXITCODE) { throw "Native adapter compilation failed: $file" }
        $objects += @('-z', $object)
    }
    $verification = @()
    if ($Checks) {
        foreach ($packet in @(
            @{Name='path-aa';File='path_aa_packets.c';Kernel=$pathKernel;Library='gpui_c3_path'},
            @{Name='grid';File='grid_packets.c';Kernel=$layout;Library='gpui_c3_layout'},
            @{Name='accessibility-abi';File='accessibility_abi.c';Kernel=$accessibility;Library='gpui_c3_accessibility'}
        )) {
            $packetSource=Join-Path $ProjectSourceRoot "tests/platform/windows/$($packet.File)"
            if (!(Test-Path -LiteralPath $packetSource)) { continue } # Older captured waves do not contain later fixtures.
            foreach ($runtime in $packet.Kernel.RuntimeFiles) { Copy-Item -LiteralPath $runtime -Destination $Output }
            & $cl.FullName /nologo /std:c11 /W4 /WX /O2 /MD "/Fo$Output/$($packet.Name)-check.obj" "/Fe$Output/$($packet.Name)-check.exe" $packetSource /link "/LIBPATH:$msvc/lib/x64" "/LIBPATH:$sdk/Lib/$version/um/x64" "/LIBPATH:$sdk/Lib/$version/ucrt/x64" "$($packet.Kernel.Output)/release/$($packet.Library).dll.lib" | Out-Host
            if ($LASTEXITCODE) { throw "Native packet compilation failed: $($packet.Name)" }
            & "$Output/$($packet.Name)-check.exe" | Out-Host
            if ($LASTEXITCODE) { throw "Native packet checks failed: $($packet.Name)" }
        }
        foreach ($chromeTest in @('window_auxiliary_adapter','window_session_adapter','window_power_adapter','async_prompt_adapter','async_paths_adapter','window_chrome_packets','window_chrome_adapter','window_background_packets','window_background_adapter','window_placement_adapter','window_modal_packets','window_modal_adapter','window_drop_packets','window_drop_adapter','preferences_packets','preferences_adapter','clipboard_images_packets','cursor_visibility_adapter','wheel_scaled_adapter','display_refresh_adapter')) {
            $chromeSource=Join-Path $ProjectSourceRoot "tests/platform/windows/$chromeTest.c"
            if (!(Test-Path -LiteralPath $chromeSource)) { continue }
            & $cl.FullName /nologo /std:c11 /W4 /WX /O2 /MD "/Fo$Output/$chromeTest.obj" "/Fe$Output/$chromeTest.exe" $chromeSource /link "/LIBPATH:$msvc/lib/x64" "/LIBPATH:$sdk/Lib/$version/um/x64" "/LIBPATH:$sdk/Lib/$version/ucrt/x64" user32.lib gdi32.lib imm32.lib ole32.lib shell32.lib uuid.lib runtimeobject.lib windowscodecs.lib comctl32.lib | Out-Host
            if ($LASTEXITCODE) { throw "Window SDK adapter compilation failed: $chromeTest" }
            & "$Output/$chromeTest.exe" | Out-Host
            if ($LASTEXITCODE) { throw "Window SDK adapter checks failed: $chromeTest" }
        }
        $clipboardSdk=Join-Path $ProjectSourceRoot 'tests/platform/windows/clipboard_items_sdk.cpp'
        if (Test-Path -LiteralPath $clipboardSdk) {
            & $cl.FullName /nologo /std:c++17 /W4 /WX /O2 /MD "/Fo$Output/clipboard-sdk.obj" "/Fe$Output/clipboard-sdk.exe" $clipboardSdk "$Output/clipboard_images.obj" /link "/LIBPATH:$msvc/lib/x64" "/LIBPATH:$sdk/Lib/$version/um/x64" "/LIBPATH:$sdk/Lib/$version/ucrt/x64" ole32.lib windowscodecs.lib uuid.lib shell32.lib | Out-Host
            if ($LASTEXITCODE) { throw 'Clipboard memory SDK compilation failed.' }
            & "$Output/clipboard-sdk.exe" | Out-Host
            if ($LASTEXITCODE) { throw 'Clipboard memory SDK checks failed.' }
        }
        $preferencesSdk=Join-Path $ProjectSourceRoot 'tests/platform/windows/preferences_sdk.cpp'
        if (Test-Path -LiteralPath $preferencesSdk) {
            & $cl.FullName /nologo /std:c++17 /W4 /WX /O2 /MD "/Fo$Output/preferences-sdk.obj" "/Fe$Output/preferences-sdk.exe" $preferencesSdk "$Output/preferences.obj" /link "/LIBPATH:$msvc/lib/x64" "/LIBPATH:$sdk/Lib/$version/um/x64" "/LIBPATH:$sdk/Lib/$version/ucrt/x64" runtimeobject.lib ole32.lib user32.lib uuid.lib | Out-Host
            if ($LASTEXITCODE) { throw 'Preferences readonly SDK compilation failed.' }
            & "$Output/preferences-sdk.exe" | Out-Host
            if ($LASTEXITCODE) { throw 'Preferences readonly SDK checks failed.' }
        }
        $grayscaleSdk=Join-Path $ProjectSourceRoot 'tests/platform/windows/grayscale_params_sdk.cpp'
        if (Test-Path -LiteralPath $grayscaleSdk) {
            & $cl.FullName /nologo /std:c++17 /W4 /WX /O2 /MD "/Fo$Output/grayscale-sdk.obj" "/Fe$Output/grayscale-sdk.exe" $grayscaleSdk /link "/LIBPATH:$msvc/lib/x64" "/LIBPATH:$sdk/Lib/$version/um/x64" "/LIBPATH:$sdk/Lib/$version/ucrt/x64" | Out-Host
            if ($LASTEXITCODE) { throw 'Grayscale rendering parameters SDK compilation failed.' }
            & "$Output/grayscale-sdk.exe" | Out-Host
            if ($LASTEXITCODE) { throw 'Grayscale rendering parameters SDK checks failed.' }
        }
        $accessibilityPacket=Join-Path $ProjectSourceRoot 'tests/platform/windows/accessibility_packets.c'
        if (Test-Path -LiteralPath $accessibilityPacket) {
            & $cl.FullName /nologo /std:c11 /W4 /WX /O2 /MD "/Fo$Output/accessibility-window-check.obj" "/Fe$Output/accessibility-window-check.exe" $accessibilityPacket /link "/LIBPATH:$msvc/lib/x64" "/LIBPATH:$sdk/Lib/$version/um/x64" "/LIBPATH:$sdk/Lib/$version/ucrt/x64" user32.lib gdi32.lib imm32.lib ole32.lib shell32.lib uuid.lib runtimeobject.lib windowscodecs.lib | Out-Host
            if ($LASTEXITCODE) { throw 'Native accessibility window packet compilation failed.' }
            & "$Output/accessibility-window-check.exe" | Out-Host
            if ($LASTEXITCODE) { throw 'Native accessibility window packet checks failed.' }
        }
        foreach ($runtime in $pathKernel.RuntimeFiles) { Copy-Item -LiteralPath $runtime -Destination $Output }
        & $cl.FullName /nologo /std:c11 /W4 /WX /O2 /MD "/Fo$Output/path-packet-check.obj" "/Fe$Output/path-packet-check.exe" "$ProjectSourceRoot/tests/platform/windows/path_packets.c" /link "/LIBPATH:$msvc/lib/x64" "/LIBPATH:$sdk/Lib/$version/um/x64" "/LIBPATH:$sdk/Lib/$version/ucrt/x64" "$($pathKernel.Output)/release/gpui_c3_path.dll.lib" | Out-Host
        if ($LASTEXITCODE) { throw 'Native path packet check compilation failed.' }
        & "$Output/path-packet-check.exe" | Out-Host
        if ($LASTEXITCODE) { throw 'Native path packet ABI/version checks failed.' }
        & $cl.FullName /nologo /std:c11 /W4 /WX /O2 /MD "/Fo$Output/pointer-check.obj" "/Fe$Output/pointer-check.exe" "$ProjectSourceRoot/tests/platform/windows/pointer_packets.c" /link "/LIBPATH:$msvc/lib/x64" "/LIBPATH:$sdk/Lib/$version/um/x64" "/LIBPATH:$sdk/Lib/$version/ucrt/x64" user32.lib gdi32.lib imm32.lib ole32.lib shell32.lib uuid.lib runtimeobject.lib windowscodecs.lib | Out-Host
        if ($LASTEXITCODE) { throw 'Native pointer check compilation failed.' }
        & "$Output/pointer-check.exe" | Out-Host
        if ($LASTEXITCODE) { throw 'Native pointer fake API checks failed.' }
        & $cl.FullName /nologo /std:c11 /W4 /WX /O2 /MD "/Fo$Output/window-controls-check.obj" "/Fe$Output/window-controls-check.exe" "$ProjectSourceRoot/tests/platform/windows/window_controls_packets.c" /link "/LIBPATH:$msvc/lib/x64" "/LIBPATH:$sdk/Lib/$version/um/x64" "/LIBPATH:$sdk/Lib/$version/ucrt/x64" user32.lib gdi32.lib imm32.lib ole32.lib shell32.lib uuid.lib runtimeobject.lib windowscodecs.lib | Out-Host
        if ($LASTEXITCODE) { throw 'Native window-control check compilation failed.' }
        & "$Output/window-controls-check.exe" | Out-Host
        if ($LASTEXITCODE) { throw 'Native window-control fake API checks failed.' }
        & $cl.FullName /nologo /std:c11 /W4 /WX /O2 /MD "/Fo$Output/multi-window-check.obj" "/Fe$Output/multi-window-check.exe" "$ProjectSourceRoot/tests/platform/windows/multi_window_packets.c" /link "/LIBPATH:$msvc/lib/x64" "/LIBPATH:$sdk/Lib/$version/um/x64" "/LIBPATH:$sdk/Lib/$version/ucrt/x64" user32.lib gdi32.lib imm32.lib ole32.lib shell32.lib uuid.lib runtimeobject.lib windowscodecs.lib | Out-Host
        if ($LASTEXITCODE) { throw 'Native multi-window packet compilation failed.' }
        & "$Output/multi-window-check.exe" | Out-Host
        if ($LASTEXITCODE) { throw 'Native multi-window packet check failed.' }
        # Compile the live-window regression without running it in headless mode.
        & $cl.FullName /nologo /c /std:c11 /W4 /WX /O2 /MD "/Fo$Output/window-input-check.obj" "$ProjectSourceRoot/tests/platform/windows/window_input.c" | Out-Host
        if ($LASTEXITCODE) { throw 'Native input regression compilation failed.' }
        & $cl.FullName /nologo /std:c11 /W4 /WX /O2 /MD "/Fo$Output/text-packet-check.obj" "/Fe$Output/text-packet-check.exe" "$ProjectSourceRoot/tests/platform/windows/text_packets.c" /link "/LIBPATH:$msvc/lib/x64" "/LIBPATH:$sdk/Lib/$version/um/x64" "/LIBPATH:$sdk/Lib/$version/ucrt/x64" | Out-Host
        if ($LASTEXITCODE) { throw 'Native text decoder check compilation failed.' }
        & "$Output/text-packet-check.exe" | Out-Host
        if ($LASTEXITCODE) { throw 'Native text decoder check failed.' }
        & $cl.FullName /nologo /std:c11 /W4 /WX /O2 /MD "/Fo$Output/ime-packet-check.obj" "/Fe$Output/ime-packet-check.exe" "$ProjectSourceRoot/tests/platform/windows/ime_packets.c" /link "/LIBPATH:$msvc/lib/x64" "/LIBPATH:$sdk/Lib/$version/um/x64" "/LIBPATH:$sdk/Lib/$version/ucrt/x64" | Out-Host
        if ($LASTEXITCODE) { throw 'Native IME packet check compilation failed.' }
        & "$Output/ime-packet-check.exe" | Out-Host
        if ($LASTEXITCODE) { throw 'Native IME packet check failed.' }
        & $cl.FullName /nologo /std:c11 /W4 /WX /O2 /MD "/Fo$Output/wait-packet-check.obj" "/Fe$Output/wait-packet-check.exe" "$ProjectSourceRoot/tests/platform/windows/wait_packets.c" /link "/LIBPATH:$msvc/lib/x64" "/LIBPATH:$sdk/Lib/$version/um/x64" "/LIBPATH:$sdk/Lib/$version/ucrt/x64" | Out-Host
        if ($LASTEXITCODE) { throw 'Native wait contract compilation failed.' }
        & "$Output/wait-packet-check.exe" | Out-Host
        if ($LASTEXITCODE) { throw 'Native wait contract check failed.' }
        & $cl.FullName /nologo /std:c11 /W4 /WX /O2 /MD "/Fo$Output/key-text-check.obj" "/Fe$Output/key-text-check.exe" "$ProjectSourceRoot/tests/platform/windows/key_text_packets.c" /link "/LIBPATH:$msvc/lib/x64" "/LIBPATH:$sdk/Lib/$version/um/x64" "/LIBPATH:$sdk/Lib/$version/ucrt/x64" | Out-Host
        if ($LASTEXITCODE) { throw 'Native key preview check compilation failed.' }
        & "$Output/key-text-check.exe" | Out-Host
        if ($LASTEXITCODE) { throw 'Native key preview check failed.' }
        & $cl.FullName /nologo /std:c11 /W4 /WX /O2 /MD "/Fo$Output/keyboard-map-check.obj" "/Fe$Output/keyboard-map-check.exe" "$ProjectSourceRoot/tests/platform/windows/keyboard_packets.c" /link "/LIBPATH:$msvc/lib/x64" "/LIBPATH:$sdk/Lib/$version/um/x64" "/LIBPATH:$sdk/Lib/$version/ucrt/x64" | Out-Host
        if ($LASTEXITCODE) { throw 'Native keyboard snapshot check compilation failed.' }
        & "$Output/keyboard-map-check.exe" | Out-Host
        if ($LASTEXITCODE) { throw 'Native keyboard snapshot check failed.' }
        & $cl.FullName /nologo /std:c11 /W4 /WX /O2 /MD "/Fo$Output/modifier-packet-check.obj" "/Fe$Output/modifier-packet-check.exe" "$ProjectSourceRoot/tests/platform/windows/modifier_packets.c" /link "/LIBPATH:$msvc/lib/x64" "/LIBPATH:$sdk/Lib/$version/um/x64" "/LIBPATH:$sdk/Lib/$version/ucrt/x64" | Out-Host
        if ($LASTEXITCODE) { throw 'Native modifier packet check compilation failed.' }
        & "$Output/modifier-packet-check.exe" | Out-Host
        if ($LASTEXITCODE) { throw 'Native modifier packet check failed.' }
        & $cl.FullName /nologo /std:c11 /W4 /WX /O2 /MD "/Fo$Output/wheel-packet-check.obj" "/Fe$Output/wheel-packet-check.exe" "$ProjectSourceRoot/tests/platform/windows/wheel_packets.c" /link "/LIBPATH:$msvc/lib/x64" "/LIBPATH:$sdk/Lib/$version/um/x64" "/LIBPATH:$sdk/Lib/$version/ucrt/x64" | Out-Host
        if ($LASTEXITCODE) { throw 'Native wheel packet compilation failed.' }
        & "$Output/wheel-packet-check.exe" | Out-Host
        if ($LASTEXITCODE) { throw 'Native wheel packet check failed.' }
        foreach ($file in $Backend.verificationSources) {
            $name = [IO.Path]::GetFileNameWithoutExtension($file)
            $object = Join-Path $Output "$name.obj"
            $standard = if ($file.EndsWith('.cpp')) { '/std:c++17' } else { '/std:c11' }
            & $cl.FullName /nologo /c $standard /W4 /WX /O2 /MD "/I$Root/.local/wgpu/include" "/Fo$object" (Join-Path $Root $file) | Out-Host
            if ($LASTEXITCODE) { throw "ABI verification compilation failed: $file" }
            $verification += @('-z', $object)
        }
    }
    if ($CheckWindow) {
        & $cl.FullName /nologo /std:c11 /W4 /WX /O2 /MD "/Fo$Output/window-input-check.obj" "/Fe$Output/window-input-check.exe" "$ProjectSourceRoot/tests/platform/windows/window_input.c" "$Output/window.obj" /link "/LIBPATH:$msvc/lib/x64" "/LIBPATH:$sdk/Lib/$version/um/x64" "/LIBPATH:$sdk/Lib/$version/ucrt/x64" user32.lib gdi32.lib imm32.lib ole32.lib shell32.lib uuid.lib runtimeobject.lib windowscodecs.lib | Out-Host
        if ($LASTEXITCODE) { throw 'Native input check compilation failed.' }
        & "$Output/window-input-check.exe" | Out-Host
        if ($LASTEXITCODE) { throw 'Native input check failed.' }
    }
    return @{ Link = $objects + @('-z', "$Root/.local/wgpu/lib/wgpu_native.dll.lib", '-l', 'user32', '-l', 'dwrite', '-l', 'gdi32', '-l', 'imm32', '-l', 'ole32', '-l', 'windowscodecs', '-l', 'uuid', '-l', 'shcore', '-l', 'shell32', '-l', 'comctl32', '-l', 'runtimeobject', '-l', 'advapi32') + $layout.Link + $pathKernel.Link + $svgKernel.Link + $textKernel.Link + $imageKernel.Link + $accessibility.Link; Verification = $verification; CompilerOptions = @('--wincrt=dynamic', '--fp-math=strict'); RuntimeFiles = @("$Root/.local/wgpu/lib/wgpu_native.dll") + $layout.RuntimeFiles + $pathKernel.RuntimeFiles + $svgKernel.RuntimeFiles + $textKernel.RuntimeFiles + $imageKernel.RuntimeFiles + $accessibility.RuntimeFiles }
}
