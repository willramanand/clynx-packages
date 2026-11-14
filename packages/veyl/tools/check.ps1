[CmdletBinding()]
param([switch]$Headless, [string]$Target = 'windows-x64')
. "$PSScriptRoot/lib/quiet-gate.ps1"
if (Invoke-QuietGate $PSCommandPath $MyInvocation.PSCommandPath $PSBoundParameters) { return }
$VerbosePreference = 'SilentlyContinue'  # here -Verbose only means "show the full output"
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
. "$PSScriptRoot/lib/python.ps1"
. "$PSScriptRoot/lib/project.ps1"
. "$PSScriptRoot/lib/verification-wave.ps1"
$python = Get-ProjectPython
& $python "$PSScriptRoot/bindings/wgpu.py" --check
if ($LASTEXITCODE) { throw 'Generated wgpu bindings drifted from pinned headers.' }
& $python "$PSScriptRoot/bindings/dwrite.py" --check
if ($LASTEXITCODE) { throw 'DirectWrite declarations drifted from pinned SDK.' }
& $python "$PSScriptRoot/generate-context-facade.py" --check
if ($LASTEXITCODE) { throw 'Generated AppContext forwarding drifted.' }
& $python "$PSScriptRoot/bindings/wic.py" --check
if ($LASTEXITCODE) { throw 'WIC declarations drifted from pinned SDK.' }
& $python "$PSScriptRoot/fixtures/images.py" --check
if ($LASTEXITCODE) { throw 'Original image fixtures drifted.' }
& $python "$PSScriptRoot/bindings/unicode.py" --check
if ($LASTEXITCODE) { throw 'Unicode tables/fixtures drifted from pinned data.' }
& $python -I "$PSScriptRoot/check-layers.py"
if ($LASTEXITCODE) { throw 'Layer-boundary check failed (engine/framework/host).' }
& $python -m unittest discover -s "$root/tests/tools" -p 'test_*.py'
if ($LASTEXITCODE) { throw 'Tooling/architecture regression failed.' }
& "$PSScriptRoot/build.ps1" -Target $Target -Checks -CheckWindow:(!$Headless)
$output = "$root/build/$Target"
& "$output/ptah-checks.exe"
if ($LASTEXITCODE) { throw 'Focused checks failed.' }
$compiler = "$root/.local/toolchain/c3/c3c.exe"
$sourceConfig = Get-Content "$root/config/targets.json" -Raw | ConvertFrom-Json
$uiSources = Get-ProjectSources $root $sourceConfig $sourceConfig.targets.$Target
# One canonical selected project membership; new App dependencies cannot silently
# disappear from ownership fixtures as the framework grows.
$appSources = $uiSources
$testingSources = $uiSources + @(Get-ChildItem "$root/src/testing" -Filter *.c3 -Recurse | Sort-Object FullName | ForEach-Object FullName)
$fixtures = @(
    @{ File = 'quit_capture_plain.c3'; Sources = $uiSources; Diagnostic = 'Disposable quit capture requires explicit adopt' },
    @{ File = 'quit_capture_read.c3'; Sources = $uiSources; Diagnostic = 'Disposable quit capture requires explicit clone_owned' },
    @{ File = 'close_callback_capture_copy.c3'; Sources = $uiSources; Diagnostic = 'Disposable close capture requires adopt or clone' },
    @{ File = 'fixed_window_observer_copy.c3'; Sources = $uiSources; Diagnostic = 'Disposable fixed window capture requires adopt or clone_owned' },
    @{ File = 'fixed_window_subscription_copy.c3'; Sources = $uiSources; Diagnostic = 'Disposable fixed window capture requires adopt or clone_owned' },
    @{ File = 'processor_capture_read.c3'; Sources = $uiSources; Diagnostic = 'Disposable processor capture requires clone_owned' },
    @{ File = 'processor_capture_bind.c3'; Sources = $uiSources; Diagnostic = 'Disposable processor captures require explicit adopt or bind_clone' },
    @{ File = 'input_handler_capture_read.c3'; Sources = $uiSources; Diagnostic = 'Disposable text-input capture requires clone_owned' },
    @{ File = 'input_handler_capture_bind.c3'; Sources = $uiSources; Diagnostic = 'Disposable text-input captures require explicit adopt or bind_clone' },
    @{ File = 'action_payload_copy.c3'; Sources = $uiSources; Diagnostic = 'Disposable action payload requires adopt or clone_owned' },
    @{ File = 'action_payload_read.c3'; Sources = $uiSources; Diagnostic = 'Disposable action payload requires clone_owned' },
    @{ File = 'action_payload_without_clone.c3'; Sources = $uiSources; Diagnostic = 'Disposable action payload requires explicit clone' },
    @{ File = 'drag_payload_copy.c3'; Sources = $uiSources; Diagnostic = 'Disposable entity state requires explicit clone_owned or typed resource operations' },
    @{ File = 'drag_scope_read.c3'; Sources = $uiSources; Diagnostic = 'Disposable drag value requires clone_owned' },
    @{ File = 'pending_capture_plain.c3'; Sources = $uiSources; Diagnostic = 'Disposable pending capture requires adopt or clone' },
    @{ File = 'pending_capture_read.c3'; Sources = $uiSources; Diagnostic = 'Disposable lifecycle capture requires clone_owned' },
    @{ File = 'keystroke_capture_plain.c3'; Sources = $uiSources; Diagnostic = 'Disposable keystroke capture requires adopt or clone' },
    @{ File = 'missing_glyph_capture_plain.c3'; Sources = $uiSources; Diagnostic = 'Disposable missing-glyph capture requires adopt or clone' },
    @{ File = 'missing_glyph_capture_read.c3'; Sources = $uiSources; Diagnostic = 'Disposable missing-glyph capture requires explicit clone_owned' },
    @{ File = 'app_keystroke_plain.c3'; Sources = $uiSources; Diagnostic = 'Disposable App keystroke capture requires adopt or clone' },
    @{ File = 'app_keystroke_read.c3'; Sources = $uiSources; Diagnostic = 'Disposable App keystroke capture requires clone_owned' },
    @{ File = 'key_intercept_plain.c3'; Sources = $uiSources; Diagnostic = 'Disposable interceptor capture requires adopt or clone' },
    @{ File = 'key_intercept_read.c3'; Sources = $uiSources; Diagnostic = 'Disposable interceptor capture requires clone_owned' },
    @{ File = 'list_callback_registry_copy.c3'; Sources = $uiSources; Diagnostic = 'Disposable entity state requires explicit clone_owned or typed resource operations' },
    @{ File = 'list_state_copy.c3'; Sources = $uiSources; Diagnostic = 'Disposable entity state requires explicit clone_owned or typed resource operations' },
    @{ File = 'list_registry_copy.c3'; Sources = $uiSources; Diagnostic = 'Disposable entity state requires explicit clone_owned or typed resource operations' },
    @{ File = 'list_scroll_handler_copy.c3'; Sources = $uiSources; Diagnostic = 'Disposable entity state requires explicit adopt or typed resource operations' },
    @{ File = 'list_readiness_handler_copy.c3'; Sources = $uiSources; Diagnostic = 'Disposable entity state requires explicit adopt or typed resource operations' },
    @{ File = 'list_scroll_handle_copy.c3'; Sources = $uiSources; Diagnostic = 'Disposable entity state requires explicit adopt or typed resource operations' },
    @{ File = 'list_capture_read.c3'; Sources = $uiSources; Diagnostic = 'Disposable list capture requires clone_owned' },
    @{ File = 'list_capture_bind.c3'; Sources = $uiSources; Diagnostic = 'Disposable list captures require explicit adopt or bind_clone' },
    @{ File = 'focus_observer_capture_copy.c3'; Sources = $uiSources; Diagnostic = 'Disposable focus capture requires adopt or clone' },
    @{ File = 'focus_observer_capture_read.c3'; Sources = $uiSources; Diagnostic = 'Disposable lifecycle capture requires clone_owned' },
    @{ File = 'element_semantic_registry_copy.c3'; Sources = $uiSources; Diagnostic = 'Disposable entity state requires explicit clone_owned or typed resource operations' },
    @{ File = 'element_semantic_handler_copy.c3'; Sources = $uiSources; Diagnostic = 'Disposable entity state requires explicit adopt or typed resource operations' },
    @{ File = 'element_semantic_capture_read.c3'; Sources = $uiSources; Diagnostic = 'Disposable semantic capture requires clone_owned' },
    @{ File = 'element_semantic_bind.c3'; Sources = $uiSources; Diagnostic = 'Disposable semantic captures require explicit adopt or bind_clone' },
    @{ File = 'element_listener_registry_copy.c3'; Sources = $uiSources; Diagnostic = 'Disposable entity state requires explicit clone_owned or typed resource operations' },
    @{ File = 'element_listener_copy.c3'; Sources = $uiSources; Diagnostic = 'Disposable entity state requires explicit adopt or typed resource operations' },
    @{ File = 'element_listener_capture_read.c3'; Sources = $uiSources; Diagnostic = 'Disposable capture requires clone_owned' },
    @{ File = 'element_listener_bind.c3'; Sources = $uiSources; Diagnostic = 'Disposable listener captures require explicit adopt or bind_clone' },
    @{ File = 'cache_registry_copy.c3'; Sources = $uiSources; Diagnostic = 'Disposable entity state requires explicit clone_owned or typed resource operations' },
    @{ File = 'cached_view_copy.c3'; Sources = $uiSources; Diagnostic = 'Disposable entity state requires explicit clone_owned or typed resource operations' },
    @{ File = 'testing_context_copy.c3'; Sources = $testingSources; Diagnostic = 'Disposable entity state requires explicit clone_owned or typed resource operations' },
    @{ File = 'window_observer_capture_copy.c3'; Sources = $uiSources; Diagnostic = 'Disposable window observer capture requires adopt_in or clone_in' },
    @{ File = 'window_observer_capture_read.c3'; Sources = $uiSources; Diagnostic = 'Disposable window observer capture requires clone_owned or typed operations' },
    @{ File = 'released_state_copy.c3'; Sources = $uiSources; Diagnostic = 'Disposable released state requires clone_owned or typed operations' },
    @{ File = 'accessibility_store_copy.c3'; Sources = $uiSources; Diagnostic = 'Disposable entity state requires explicit clone_owned or typed resource operations' },
    @{ File = 'manual_element_copy.c3'; Sources = $uiSources; Diagnostic = 'Disposable entity state requires explicit clone_owned or typed resource operations' },
    @{ File = 'accessibility_capture_read.c3'; Sources = $uiSources; Diagnostic = 'Owned accessibility captures need explicit clone_owned or typed operations' },
    @{ File = 'accessibility_capture_listen.c3'; Sources = $uiSources; Diagnostic = 'Disposable accessibility captures require explicit adopt' },
    @{ File = 'canvas_resource_copy.c3'; Sources = $uiSources; Diagnostic = 'Disposable canvas values require explicit adopt' },
    @{ File = 'application_runtime_copy.c3'; Sources = $uiSources; Diagnostic = 'Disposable entity state requires explicit clone_owned or typed resource operations' },
    @{ File = 'application_capture_read.c3'; Sources = $uiSources; Diagnostic = 'Owned callback captures need clone_owned or typed operations' },
    @{ File = 'application_capture_subscribe.c3'; Sources = $uiSources; Diagnostic = 'Disposable captures require explicit adopt' },
    @{ File = 'app_action_capture_copy.c3'; Sources = $uiSources; Diagnostic = 'Disposable App action capture requires adopt or clone' },
    @{ File = 'typed_app_action_capture_copy.c3'; Sources = $uiSources; Diagnostic = 'Disposable action capture requires adopt' },
    @{ File = 'app_action_capture_read.c3'; Sources = $uiSources; Diagnostic = 'Disposable App action capture requires clone_owned' },
    @{ File = 'app_action_capture_set.c3'; Sources = $uiSources; Diagnostic = 'Disposable App action capture requires owned admission' },
    @{ File = 'app_action_default_control.c3'; Sources = $uiSources; Diagnostic = "There is no field or method 'AppActionControl.prevent_default'" },
    @{ File = 'window_action_capture_copy.c3'; Sources = $uiSources; Diagnostic = 'Disposable action capture requires adopt or clone' },
    @{ File = 'typed_window_action_capture_copy.c3'; Sources = $uiSources; Diagnostic = 'Disposable action capture requires adopt' },
    @{ File = 'window_action_capture_read.c3'; Sources = $uiSources; Diagnostic = 'Owned action captures require clone_owned' },
    @{ File = 'window_action_capture_set.c3'; Sources = $uiSources; Diagnostic = 'Owned action captures require explicit operations' },
    @{ File = 'frame_resource_schedule.c3'; Sources = $appSources; Diagnostic = 'Disposable frame captures require explicit adopt' },
    @{ File = 'frame_resource_read.c3'; Sources = $appSources; Diagnostic = 'Disposable frame captures require explicit clone_owned or typed access' },
    @{ File = 'frame_resource_set.c3'; Sources = $appSources; Diagnostic = 'Disposable frame captures require explicit adopt_state' },
    @{ File = 'app_context_background_spawn.c3'; Sources = $uiSources; Diagnostic = 'Disposable background input requires explicit adopt or typed operations' },
    @{ File = 'app_context_background_future.c3'; Sources = $uiSources; Diagnostic = 'Disposable background input requires explicit adopt or typed operations' },
    @{ File = 'glyph_snapshot_resource_copy.c3'; Sources = $uiSources; Diagnostic = 'Disposable entity state requires explicit clone_owned or typed resource operations' },
    @{ File = 'styled_text_line_resource_copy.c3'; Sources = $uiSources; Diagnostic = 'Disposable entity state requires explicit clone_owned or typed resource operations' },
    @{ File = 'missing_receiver_copy.c3'; Sources = $uiSources; Diagnostic = 'Disposable entity state requires explicit clone_owned or typed resource operations' },
    @{ File = 'desktop_services_copy.c3'; Sources = $uiSources; Diagnostic = 'Disposable entity state requires explicit clone_owned or typed resource operations' },
    @{ File = 'entity_borrow_set.c3'; Sources = $appSources; Diagnostic = 'Disposable mutable borrow state requires explicit adopt or typed resource operations' },
    @{ File = 'entity_borrow_read.c3'; Sources = $appSources; Diagnostic = 'Disposable mutable borrow state requires explicit clone_owned or typed resource operations' },
    @{ File = 'focus_handle_resource_copy.c3'; Sources = $uiSources; Diagnostic = 'Disposable entity state requires explicit clone_owned or typed resource operations' },
    @{ File = 'app_context_resource_copy.c3'; Sources = $uiSources; Diagnostic = 'Disposable entity state requires explicit adopt or typed resource operations' },
    @{ File = 'svg_cache_copy.c3'; Sources = $uiSources; Diagnostic = 'Disposable entity state requires explicit clone_owned or typed resource operations' },
    @{ File = 'asset_blob_copy.c3'; Sources = $uiSources; Diagnostic = 'Disposable entity state requires explicit clone_owned or typed resource operations' },
    @{ File = 'asset_source_copy.c3'; Sources = $uiSources; Diagnostic = 'Disposable entity state requires explicit clone_owned or typed resource operations' },
    @{ File = 'asset_provider_copy.c3'; Sources = $uiSources; Diagnostic = 'Disposable asset providers require explicit adopt' },
    @{ File = 'svg_resource_copy.c3'; Sources = $uiSources; Diagnostic = 'Disposable entity state requires explicit clone_owned or typed resource operations' },
    @{ File = 'offscreen_private.c3'; Sources = $uiSources; Diagnostic = "The struct 'gpu::Offscreen' is '@private'" },
    @{ File = 'font_file_resource_copy.c3'; Sources = $uiSources; Diagnostic = 'Disposable entity state requires explicit clone_owned or typed resource operations' },
    @{ File = 'font_set_resource_copy.c3'; Sources = $uiSources; Diagnostic = 'Disposable entity state requires explicit clone_owned or typed resource operations' },
    @{ File = 'font_names_resource_copy.c3'; Sources = $uiSources; Diagnostic = 'Disposable entity state requires explicit clone_owned or typed resource operations' },
    @{ File = 'font_fallback_resource_copy.c3'; Sources = $uiSources; Diagnostic = 'Disposable entity state requires explicit clone_owned or typed resource operations' },
    @{ File = 'text_line_resource_copy.c3'; Sources = $uiSources; Diagnostic = 'Disposable entity state requires explicit clone_owned or typed resource operations' },
    @{ File = 'line_cache_resource_copy.c3'; Sources = $uiSources; Diagnostic = 'Disposable entity state requires explicit clone_owned or typed resource operations' },
    @{ File = 'wrapped_line_resource_copy.c3'; Sources = $uiSources; Diagnostic = 'Disposable entity state requires explicit clone_owned or typed resource operations' },
    @{ File = 'path_resource_copy.c3'; Sources = $uiSources; Diagnostic = 'Disposable entity state requires explicit clone_owned or typed resource operations' },
    @{ File = 'dynamic_resource_copy.c3'; Sources = $uiSources; Diagnostic = 'Disposable entity state requires explicit clone_owned or typed resource operations' },
    @{ File = 'element_payload_copy.c3'; Sources = $uiSources; Diagnostic = 'Disposable element payloads require explicit clone_owned or typed operations' },
    @{ File = 'element_payload_prepare.c3'; Sources = $uiSources; Diagnostic = 'Disposable prepared elements require explicit adopt' },
    @{ File = 'any_view_resource_copy.c3'; Sources = $uiSources; Diagnostic = 'Disposable entity state requires explicit clone_owned or typed resource operations' },
    @{ File = 'any_weak_view_resource_copy.c3'; Sources = $uiSources; Diagnostic = 'Disposable entity state requires explicit clone_owned or typed resource operations' },
    @{ File = 'component_resource_copy.c3'; Sources = $uiSources; Diagnostic = 'Disposable components require explicit adopt' },
    @{ File = 'view_resource_copy.c3'; Sources = $uiSources; Diagnostic = 'Disposable entity state requires explicit clone_owned or typed resource operations' },
    @{ File = 'custom_resource_copy.c3'; Sources = $uiSources; Diagnostic = 'Disposable custom elements require explicit adopt' },
    @{ File = 'layout_resource_copy.c3'; Sources = $uiSources; Diagnostic = 'Owned resources require their typed resource API' },
    @{ File = 'list_resource_copy.c3'; Sources = $uiSources; Diagnostic = 'Owned resources require their typed resource API' },
    @{ File = 'scroll_resource_copy.c3'; Sources = $uiSources; Diagnostic = 'Owned resources require their typed resource API' },
    @{ File = 'resource_copy.c3'; Sources = @("$root/src/core/ownership.c3"); Diagnostic = 'Owned resources require their typed resource API' },
    @{ File = 'bounded_resource_read.c3'; Sources = @("$root/src/core/ownership.c3","$root/src/core/bounded_ownership.c3"); Diagnostic = 'Owned resources require their typed resource API' },
    @{ File = 'bounded_resource_write.c3'; Sources = @("$root/src/core/ownership.c3","$root/src/core/bounded_ownership.c3"); Diagnostic = 'Resource payload replacement needs an explicit resource API' },
    @{ File = 'entity_resource.c3'; Sources = $appSources; Diagnostic = 'Disposable entity state requires explicit adopt or typed resource operations' },
    @{ File = 'entity_resource_read.c3'; Sources = $appSources; Diagnostic = 'Disposable entity state requires explicit clone_owned or typed resource operations' },
    @{ File = 'entity_resource_set.c3'; Sources = $appSources; Diagnostic = 'Disposable entity state requires explicit adopt or typed resource operations' },
    @{ File = 'reservation_resource_insert.c3'; Sources = $appSources; Diagnostic = 'Disposable reserved state requires explicit insert_adopt or checked construction' },
    @{ File = 'global_resource_set.c3'; Sources = $appSources; Diagnostic = 'Disposable globals require explicit adopt/take or typed service operations' },
    @{ File = 'global_resource_read.c3'; Sources = $appSources; Diagnostic = 'Disposable globals require explicit clone_owned or typed service operations' },
    @{ File = 'event_resource_emit.c3'; Sources = $appSources; Diagnostic = 'Disposable events require explicit adopt or typed event operations' },
    @{ File = 'event_resource_read.c3'; Sources = $appSources; Diagnostic = 'Disposable events require explicit clone_owned or typed event operations' },
    @{ File = 'deferred_resource_schedule.c3'; Sources = $appSources; Diagnostic = 'Disposable deferred captures require explicit adopt or typed operations' },
    @{ File = 'deferred_resource_read.c3'; Sources = $appSources; Diagnostic = 'Disposable deferred captures require explicit clone_owned or typed operations' },
    @{ File = 'timer_resource_schedule.c3'; Sources = $appSources; Diagnostic = 'Disposable deferred captures require explicit adopt or typed operations' },
    @{ File = 'future_resource_spawn.c3'; Sources = $appSources; Diagnostic = 'Disposable future state requires explicit adopt or typed operations' },
    @{ File = 'future_resource_read.c3'; Sources = $appSources; Diagnostic = 'Disposable future state requires explicit clone_owned or typed operations' },
    @{ File = 'task_resource_complete.c3'; Sources = $appSources; Diagnostic = 'Disposable task results require explicit complete_adopt or typed operations' },
    @{ File = 'task_resource_read.c3'; Sources = $appSources; Diagnostic = 'Disposable task results require explicit clone_owned or typed operations' },
    @{ File = 'task_resource_ready.c3'; Sources = $appSources; Diagnostic = 'Disposable task results require explicit ready_adopt or typed operations' },
    @{ File = 'background_resource_spawn.c3'; Sources = $appSources; Diagnostic = 'Disposable background input requires explicit adopt or typed operations' },
    @{ File = 'background_resource_read.c3'; Sources = $appSources; Diagnostic = 'Disposable background input requires explicit clone_owned or typed operations' },
    @{ File = 'background_resource_result.c3'; Sources = $appSources; Diagnostic = 'Disposable background results require explicit complete_adopt or typed operations' },
    @{ File = 'background_future_spawn.c3'; Sources = $appSources; Diagnostic = 'Disposable background input requires explicit adopt or typed operations' },
    @{ File = 'background_resource_set.c3'; Sources = $appSources; Diagnostic = 'Disposable background input requires explicit adopt_input or typed operations' },
    @{ File = 'dedicated_resource_spawn.c3'; Sources = $appSources; Diagnostic = 'Disposable background input requires explicit adopt or typed operations' },
    @{ File = 'dedicated_resource_future.c3'; Sources = $appSources; Diagnostic = 'Disposable background input requires explicit adopt or typed operations' },
    @{ File = 'session_seed_open.c3'; Sources = $appSources; Diagnostic = 'Disposable session seed requires explicit adopt' },
    @{ File = 'session_seed_read.c3'; Sources = $appSources; Diagnostic = 'Disposable session seed requires explicit clone_seed or typed operations' },
    @{ File = 'session_state_read.c3'; Sources = $appSources; Diagnostic = 'Disposable session local requires explicit clone_owned or typed operations' },
    @{ File = 'session_state_set.c3'; Sources = $appSources; Diagnostic = 'Disposable session local requires explicit adopt or typed operations' },
    @{ File = 'session_init_read.c3'; Sources = $appSources; Diagnostic = 'Disposable session local requires explicit clone_owned or typed operations' },
    @{ File = 'session_init_set.c3'; Sources = $appSources; Diagnostic = 'Disposable session local requires explicit adopt or typed operations' },
    @{ File = 'raw_handle.c3'; Sources = @("$root/src/render/wgpu/generated/raw.c3"); Diagnostic = "Implicitly casting 'WGPUDevice' to 'WGPUBuffer'" }
)
New-Item -ItemType Directory -Path "$output/compile-fail" -Force | Out-Null
# Keep the growing source list below Windows' command-line limit, with the
# same explicit relative-path root used by frozen verification compiles.
Push-Location -LiteralPath $root
try {
    foreach ($fixture in $fixtures) {
        $sources = @($fixture.Sources | ForEach-Object { Get-VerificationRelativePath $root $_ })
        $result = & $compiler compile-only @(Get-C3InputArguments $sources) "tests/compile_fail/$($fixture.File)" --fp-math=strict --obj-out "$output/compile-fail" 2>&1
        if (!$LASTEXITCODE -or ($result -join "`n") -notmatch [regex]::Escape($fixture.Diagnostic)) {
            throw "Compile-fail fixture did not produce its intended diagnostic: $($fixture.File): $result"
        }
        Write-Host "Compile-time rejection passed: $($fixture.File)"
    }
} finally { Pop-Location }
if (!$Headless) {
    & "$output/ptah-counter.exe" --smoke
    if ($LASTEXITCODE) { throw 'Native smoke failed.' }
} else { Write-Host 'Headless mode: native window/input and GPU smoke deferred.' }
& "$PSScriptRoot/build.ps1" -Target $Target -Checks -Unchecked
& "$output/ptah-checks.exe"
if ($LASTEXITCODE) { throw 'Unchecked-build focused checks failed.' }
& "$PSScriptRoot/build.ps1" -Target $Target -Checks
