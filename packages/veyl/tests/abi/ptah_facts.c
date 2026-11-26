#include <stddef.h>
#include "ptah/ptah.h"
#include "ptah/ptah_framework.h"

_Static_assert(sizeof(PtahHandle) == 8, "PtahHandle == 8");
_Static_assert(sizeof(PtahStatus) == 4, "PtahStatus == 4");

_Static_assert(sizeof(PtahApiHeader) == 24, "PtahApiHeader == 24");
_Static_assert(offsetof(PtahApiHeader, caps) == 16, "caps off");

_Static_assert(sizeof(PtahStr) == 16, "PtahStr == 16");
_Static_assert(offsetof(PtahStr, len) == 8, "len off");
_Static_assert(sizeof(PtahBytes) == 16, "PtahBytes == 16");

_Static_assert(sizeof(PtahDiag) == 32, "PtahDiag == 32");
_Static_assert(offsetof(PtahDiag, status) == 4, "diag.status");
_Static_assert(offsetof(PtahDiag, code) == 8, "diag.code");
_Static_assert(offsetof(PtahDiag, serial) == 16, "diag.serial");
_Static_assert(offsetof(PtahDiag, col) == 28, "diag.col");

_Static_assert(sizeof(PtahAppDesc) == 24, "PtahAppDesc == 24");
_Static_assert(offsetof(PtahAppDesc, flags) == 8, "app_desc.flags");
_Static_assert(offsetof(PtahAppDesc, max_timers) == 20, "app_desc.max_timers");

_Static_assert(sizeof(PtahWindowDesc) == 48, "PtahWindowDesc == 48");
_Static_assert(offsetof(PtahWindowDesc, title) == 32, "window_desc.title");

_Static_assert(sizeof(PtahWaitSource) == 24, "PtahWaitSource == 24");
_Static_assert(offsetof(PtahWaitSource, value) == 8, "wait.value");
_Static_assert(offsetof(PtahWaitSource, flags) == 20, "wait.flags");

_Static_assert(sizeof(PtahCallback) == 40, "PtahCallback == 40");
_Static_assert(offsetof(PtahCallback, fn) == 8, "cb.fn");
_Static_assert(offsetof(PtahCallback, ud1) == 16, "cb.ud1");
_Static_assert(offsetof(PtahCallback, drop) == 32, "cb.drop");

_Static_assert(sizeof(PtahValue) == 24, "PtahValue == 24");
_Static_assert(offsetof(PtahValue, as) == 8, "value.as");

_Static_assert(sizeof(PtahEvent) == 48, "PtahEvent == 48");
_Static_assert(offsetof(PtahEvent, instance) == 8, "event.instance");
_Static_assert(offsetof(PtahEvent, revision) == 24, "event.revision");
_Static_assert(offsetof(PtahEvent, args) == 32, "event.args");
_Static_assert(offsetof(PtahEvent, arg_count) == 40, "event.arg_count");

_Static_assert(sizeof(PtahMountDesc) == 16, "PtahMountDesc == 16");
_Static_assert(offsetof(PtahMountDesc, mode_bits) == 8, "mount.mode_bits");

_Static_assert(sizeof(PtahReloadReport) == 24, "PtahReloadReport == 24");
_Static_assert(offsetof(PtahReloadReport, new_interface_hash) == 16, "reload.hash");

_Static_assert(sizeof(PtahPluginEvent) == 40, "PtahPluginEvent == 40");
_Static_assert(sizeof(PtahPluginOutcome) == 16, "PtahPluginOutcome == 16");
_Static_assert(sizeof(PtahPluginDesc) == 40, "PtahPluginDesc == 40");
_Static_assert(offsetof(PtahPluginDesc, on_detach) == 32, "plugin_desc.on_detach");
_Static_assert(sizeof(PtahFrameworkApi) == 192, "PtahFrameworkApi == 192");
