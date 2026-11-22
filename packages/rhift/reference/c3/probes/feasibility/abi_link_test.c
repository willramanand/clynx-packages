/* Feasibility probe (a): C11 consumer of the C3-built library. Built with cl /std:c11 /W4 /WX. */
#include <stddef.h>
#include <stdint.h>
#include <stdio.h>

typedef struct ProbeApi {
    uint32_t version;
    uint32_t size;
    int (*add)(int a, int b);
    uint32_t (*checksum)(uint32_t value);
} ProbeApi;

_Static_assert(sizeof(ProbeApi) == 24, "ProbeApi size");
_Static_assert(offsetof(ProbeApi, add) == 8, "ProbeApi.add offset");
_Static_assert(offsetof(ProbeApi, checksum) == 16, "ProbeApi.checksum offset");

#ifdef RHIFT_PROBE_DLL
__declspec(dllimport)
#endif
const ProbeApi *rhift_get_api(void);

static uint32_t fnv1a(uint32_t value)
{
    uint32_t h = 2166136261u;
    for (uint32_t i = 0; i < 4; i++) {
        h ^= (value >> (i * 8)) & 0xFFu;
        h *= 16777619u;
    }
    return h;
}

int main(void)
{
    const ProbeApi *api = rhift_get_api();
    if (!api) { fputs("rhift_get_api returned NULL\n", stderr); return 1; }
    if (api->version != 1 || api->size != sizeof(ProbeApi)) {
        fprintf(stderr, "bad table header: version=%u size=%u\n", api->version, api->size);
        return 2;
    }
    if (!api->add || api->add(40, 2) != 42) { fputs("add failed\n", stderr); return 3; }
    if (!api->checksum || api->checksum(0xDEADBEEFu) != fnv1a(0xDEADBEEFu)) { fputs("checksum failed\n", stderr); return 4; }
    printf("abi_link_test: version=%u add=%d checksum=%08x\n", api->version, api->add(40, 2), api->checksum(0xDEADBEEFu));
    return 0;
}
