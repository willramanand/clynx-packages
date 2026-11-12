param([switch]$Headless, [string]$Target = 'windows-x64')
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
. "$PSScriptRoot/lib/python.ps1"
. "$PSScriptRoot/lib/project.ps1"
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
& $python -m unittest discover -s "$root/tests/tools" -p 'test_*.py'
if ($LASTEXITCODE) { throw 'Tooling/architecture regression failed.' }
& "$PSScriptRoot/build.ps1" -Target $Target -Checks -CheckWindow:(!$Headless)
$output = "$root/build/$Target"
& "$output/gpui-c3-checks.exe"
if ($LASTEXITCODE) { throw 'Focused checks failed.' }
$compiler = "$root/.local/toolchain/c3/c3c.exe"
$appSources = @("$root/src/core/rendezvous.c3", "$root/src/core/task_rendezvous.c3", "$root/src/core/session_lifetime.c3", "$root/src/core/session_local.c3", "$root/src/core/session_state.c3", "$root/src/core/dedicated.c3", "$root/src/core/background_priority.c3", "$root/src/core/background_timers.c3", "$root/src/core/background_waker.c3", "$root/src/core/background.c3", "$root/src/core/background_values.c3", "$root/src/platform/wake.c3", "$root/src/platform/windows/wake.c3", "$root/src/core/ownership.c3", "$root/src/core/app.c3", "$root/src/core/release.c3", "$root/src/core/globals.c3", "$root/src/core/global_values.c3", "$root/src/core/entity.c3", "$root/src/core/effects.c3", "$root/src/core/deferred.c3", "$root/src/core/timers.c3", "$root/src/core/tasks.c3", "$root/src/core/task_values.c3", "$root/src/core/task_wakeup.c3", "$root/src/core/future.c3", "$root/src/core/deferred_app.c3", "$root/src/core/deferred_values.c3", "$root/src/core/emission.c3", "$root/src/core/event_values.c3", "$root/src/input/events.c3", "$root/src/input/keys.c3", "$root/src/input/key_text.c3", "$root/src/text/unicode.c3", "$root/src/platform/contracts.c3", "$root/src/platform/windows/runtime.c3", "$root/src/platform/windows/raw.c3")
$sourceConfig = Get-Content "$root/config/targets.json" -Raw | ConvertFrom-Json
$appSources += @("$root/src/core/focus_values.c3", "$root/src/core/focus_ownership.c3", "$root/src/core/current_window.c3", "$root/src/core/entity_borrow.c3", "$root/src/core/notification_reservation.c3", "$root/src/core/context_borrow.c3", "$root/src/core/context_origin.c3", "$root/src/core/context_background.c3", "$root/src/core/creation_values.c3", "$root/src/core/creation_queue.c3", "$root/src/core/creation_observation.c3", "$root/src/core/entity_creation.c3")
$appSources += @("$root/src/core/frame_values.c3", "$root/src/core/frame_scheduler.c3", "$root/src/core/frame_callbacks.c3", "$root/src/core/frame_capture.c3")
$uiSources = Get-ProjectSources $root $sourceConfig $sourceConfig.targets.$Target
$fixtures = @(
    @{ File = 'accessibility_store_copy.c3'; Sources = $uiSources; Diagnostic = 'Disposable entity state requires explicit clone_owned or typed resource operations' },
    @{ File = 'manual_element_copy.c3'; Sources = $uiSources; Diagnostic = 'Disposable entity state requires explicit clone_owned or typed resource operations' },
    @{ File = 'accessibility_capture_read.c3'; Sources = $uiSources; Diagnostic = 'Owned accessibility captures need explicit clone_owned or typed operations' },
    @{ File = 'accessibility_capture_listen.c3'; Sources = $uiSources; Diagnostic = 'Disposable accessibility captures require explicit adopt' },
    @{ File = 'canvas_resource_copy.c3'; Sources = $uiSources; Diagnostic = 'Disposable canvas values require explicit adopt' },
    @{ File = 'application_runtime_copy.c3'; Sources = $uiSources; Diagnostic = 'Disposable entity state requires explicit clone_owned or typed resource operations' },
    @{ File = 'application_capture_read.c3'; Sources = $uiSources; Diagnostic = 'Owned callback captures need clone_owned or typed operations' },
    @{ File = 'application_capture_subscribe.c3'; Sources = $uiSources; Diagnostic = 'Disposable captures require explicit adopt' },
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
foreach ($fixture in $fixtures) {
    $sources = $fixture.Sources
    $result = & $compiler compile-only @sources "$root/tests/compile_fail/$($fixture.File)" --obj-out "$output/compile-fail" 2>&1
    if (!$LASTEXITCODE -or ($result -join "`n") -notmatch [regex]::Escape($fixture.Diagnostic)) {
        throw "Compile-fail fixture did not produce its intended diagnostic: $($fixture.File): $result"
    }
    Write-Host "Compile-time rejection passed: $($fixture.File)"
}
if (!$Headless) {
    & "$output/gpui-c3.exe" --smoke
    if ($LASTEXITCODE) { throw 'Native smoke failed.' }
} else { Write-Host 'Headless mode: native window/input and GPU smoke deferred.' }
& "$PSScriptRoot/build.ps1" -Target $Target -Checks -Unchecked
& "$output/gpui-c3-checks.exe"
if ($LASTEXITCODE) { throw 'Unchecked-build focused checks failed.' }
& "$PSScriptRoot/build.ps1" -Target $Target -Checks
