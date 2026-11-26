// Independent pinned Windows SDK virtual-dispatch proof; no native COM object.
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <dwrite_1.h>
#include <type_traits>
#include <cstdio>
static float STDMETHODCALLTYPE grayscale_slot(IDWriteRenderingParams1*) { return 0.625f; }
static float STDMETHODCALLTYPE contrast_slot(IDWriteRenderingParams1*) { return 1.75f; }
int main() {
    using Getter = decltype(&IDWriteRenderingParams1::GetGrayscaleEnhancedContrast);
    static_assert(std::is_invocable_r_v<FLOAT, Getter, IDWriteRenderingParams1*>);
    void* slots[9] = {};
    slots[4] = reinterpret_cast<void*>(&contrast_slot);
    slots[8] = reinterpret_cast<void*>(&grayscale_slot);
    struct Fake { void** table; } object = {slots};
    auto params = reinterpret_cast<IDWriteRenderingParams1*>(&object);
    const GUID expected={0x94413cf4,0xa6fc,0x4248,{0x8b,0x50,0x66,0x74,0x34,0x8f,0xca,0xd3}};
    if (!IsEqualGUID(__uuidof(IDWriteRenderingParams1),expected) || params->GetGrayscaleEnhancedContrast()!=0.625f || params->GetEnhancedContrast()!=1.75f) return 1;
    std::puts("SDK RenderingParams1 GUID and typed slot8 independent grayscale getter passed");
}
