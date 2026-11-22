/* M1 step 1.1 C++ header check: include/rhift.h must compile as C++ (Vortex is C++). Built by the gate with
   cl /TP /std:c++17 and /std:c++20, /W4 /WX, linked against the static lib only. The generated layout pins are
   static_asserts in C++ (RHIFT_STATIC_ASSERT); this host repeats a few through the C++ spellings and runs
   get_api + a NONE instance / device / buffer round trip. Exit code = failed-check count. */
#include <cstdio>
#include <cstring>
#include <type_traits>

#include "rhift.h"

static_assert(std::is_standard_layout<RhiftInstanceDesc>::value, "RhiftInstanceDesc standard layout");
static_assert(std::is_trivially_copyable<RhiftDevice>::value, "RhiftDevice trivially copyable");
static_assert(sizeof(RhiftDevice) == 8 && alignof(RhiftDevice) == 8, "RhiftDevice layout (C++)");
static_assert(std::is_same<decltype(&rhift_get_api), RhiftStatus (*)(uint32_t, const RhiftApiV1 **)>::value,
              "rhift_get_api type (C++)");

static int g_run, g_failed;

static void check(bool ok, const char *what, int line)
{
    g_run++;
    if (ok) return;
    g_failed++;
    std::fprintf(stderr, "abi_cpp FAIL line %d: %s\n", line, what);
}
#define EXPECT_TRUE(cond) check((cond), #cond, __LINE__)
#define EXPECT(expr, want) check((expr) == (want), #expr " == " #want, __LINE__)

int main()
{
    const RhiftApiV1 *api = nullptr;
    EXPECT(rhift_get_api(RHIFT_API_VERSION_1, &api), RHIFT_OK);
    if (!api) return 1;
    EXPECT_TRUE(api->size >= sizeof(RhiftApiV1));

    RhiftInstanceDesc id;
    std::memset(&id, 0, sizeof id);
    id.size = sizeof id;
    id.backend = RHIFT_BACKEND_NONE;
    RhiftInstance inst = nullptr;
    EXPECT(api->instance_create(&id, &inst), RHIFT_OK);
    if (!inst) return 1;

    RhiftDeviceDesc dd;
    std::memset(&dd, 0, sizeof dd);
    dd.size = sizeof dd;
    RhiftDevice dev = {};
    EXPECT(api->device_create(inst, &dd, &dev), RHIFT_OK);
    RhiftBufferDesc bd = {sizeof bd, RHIFT_BUFFER_USAGE_VERTEX, 64, RHIFT_MEMORY_DEVICE, 0};
    RhiftBuffer buf = {};
    EXPECT(api->buffer_create(inst, dev, &bd, &buf), RHIFT_OK);
    uint64_t bytes = 0;
    EXPECT(api->buffer_byte_size(inst, dev, buf, &bytes), RHIFT_OK);
    EXPECT_TRUE(bytes == 64);
    EXPECT(api->device_destroy(inst, dev), RHIFT_OK);
    EXPECT(api->buffer_byte_size(inst, dev, buf, &bytes), RHIFT_STALE_HANDLE);
    EXPECT(api->instance_destroy(inst), RHIFT_OK);

    std::printf("abi_cpp: C++%ld, %d checks, %d failed\n", static_cast<long>(__cplusplus / 100 % 100), g_run, g_failed);
    return g_failed > 255 ? 255 : g_failed;
}
