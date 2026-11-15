/* 0.2 C ABI link test: a C11 host (cl /std:c11 /W4 /WX) links the Rhift static lib (or DLL import lib with
   RHIFT_DLL) and calls the rhift_get_api stub. Replaced by the rhift.h-based tests/c/abi_test.c in 0.3. */
#include <stdint.h>
#include <stdio.h>

#ifdef RHIFT_DLL
__declspec(dllimport)
#endif
int32_t rhift_get_api(uint32_t version, const void **out);

enum { RHIFT_OK = 0, RHIFT_INVALID_ARG = 1, RHIFT_UNSUPPORTED = 6 };

int main(void)
{
    const void *table = (const void *)&table;
    int32_t status = rhift_get_api(1, &table);
    if (status != RHIFT_UNSUPPORTED || table != NULL) {
        fprintf(stderr, "rhift_get_api(1): status=%d table=%p (want UNSUPPORTED, NULL)\n", status, table);
        return 1;
    }
    status = rhift_get_api(1, NULL);
    if (status != RHIFT_INVALID_ARG) {
        fprintf(stderr, "rhift_get_api(1, NULL): status=%d (want INVALID_ARG)\n", status);
        return 2;
    }
    puts("abi_link: rhift_get_api stub OK (UNSUPPORTED, null out -> INVALID_ARG)");
    return 0;
}
