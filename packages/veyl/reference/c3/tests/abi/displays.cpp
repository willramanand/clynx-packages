// Independent Windows SDK facts only. No display queries or state changes.
#define WIN32_LEAN_AND_MEAN
#define CINTERFACE
#include <windows.h>
#include <shellscalingapi.h>
#include <stddef.h>
#include <stdint.h>
extern "C" uint32_t displays_c_fact(uint32_t index) {
    static const uint32_t facts[] = {
        sizeof(RECT), alignof(RECT), offsetof(RECT, right), offsetof(RECT, bottom),
        sizeof(MONITORINFOEXW), alignof(MONITORINFOEXW),
        offsetof(MONITORINFOEXW, cbSize), offsetof(MONITORINFOEXW, rcMonitor),
        offsetof(MONITORINFOEXW, rcWork), offsetof(MONITORINFOEXW, dwFlags),
        offsetof(MONITORINFOEXW, szDevice), sizeof(static_cast<MONITORINFOEXW*>(nullptr)->szDevice),
        sizeof(HMONITOR), sizeof(HDC), sizeof(LPARAM), sizeof(MONITORENUMPROC),
        MONITORINFOF_PRIMARY, CP_UTF8, WC_ERR_INVALID_CHARS,
        static_cast<uint32_t>(DPI_AWARENESS_INVALID), DPI_AWARENESS_UNAWARE,
        DPI_AWARENESS_SYSTEM_AWARE, DPI_AWARENESS_PER_MONITOR_AWARE,
        SCALE_100_PERCENT, SCALE_120_PERCENT, SCALE_125_PERCENT, SCALE_140_PERCENT,
        SCALE_150_PERCENT, SCALE_160_PERCENT, SCALE_175_PERCENT, SCALE_180_PERCENT,
        SCALE_200_PERCENT, SCALE_225_PERCENT, SCALE_250_PERCENT, SCALE_300_PERCENT,
        SCALE_350_PERCENT, SCALE_400_PERCENT, SCALE_450_PERCENT, SCALE_500_PERCENT
    };
    return index < sizeof(facts) / sizeof(facts[0]) ? facts[index] : UINT32_MAX;
}
