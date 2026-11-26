#ifndef PTAH_FRAMEWORK_H
#define PTAH_FRAMEWORK_H

#include "ptah.h"

#ifdef __cplusplus
extern "C" {
#endif

#define PTAH_FRAMEWORK_ABI_MAJOR 1u
#define PTAH_FRAMEWORK_ABI_MINOR 0u

#define PTAH_RELOAD_FLAG_NONE 0u
#define PTAH_RELOAD_ALLOW_INTERFACE_CHANGE (1u << 0)

#define PTAH_ORIGIN_HOST 0u
#define PTAH_ORIGIN_USER 1u

enum {
    PTAH_VALUE_NONE = 0,
    PTAH_VALUE_BOOL = 1,
    PTAH_VALUE_I64 = 2,
    PTAH_VALUE_F64 = 3,
    PTAH_VALUE_STRING = 4,
    PTAH_VALUE_HANDLE = 5
};

typedef struct PtahValue {
    uint32_t type;
    uint32_t reserved;
    union {
        uint8_t b;
        int64_t i;
        double f;
        PtahStr s;
        PtahHandle h;
    } as;
} PtahValue;

typedef struct PtahEvent {
    uint32_t struct_size;
    uint32_t event_id;
    PtahInstance instance;
    uint32_t slot;
    uint32_t origin;
    uint64_t revision;
    const PtahValue* args;
    uint32_t arg_count;
    uint32_t reserved;
} PtahEvent;

typedef struct PtahMountDesc {
    uint32_t struct_size;
    uint32_t theme_index;
    uint8_t mode_bits;
    uint8_t pad0;
    uint16_t pad1;
    uint32_t reserved;
} PtahMountDesc;

typedef struct PtahReloadReport {
    uint32_t struct_size;
    uint32_t preserved_slots;
    uint32_t reset_slots;
    uint32_t dropped_slots;
    uint64_t new_interface_hash;
} PtahReloadReport;

typedef struct PtahFrameworkApi {
    PtahApiHeader header;
    PtahStatus (*bundle_load)(PtahApp app, PtahBytes bytes, PtahBundle* out_bundle);
    PtahStatus (*bundle_reload)(PtahApp app, PtahBundle bundle, PtahBytes bytes, uint32_t flags, PtahReloadReport* out_report);
    PtahStatus (*component_find)(PtahBundle bundle, PtahStr qualified_name, uint64_t interface_hash, PtahComponent* out_component);
    PtahStatus (*mount)(PtahWindow window, PtahComponent component, const PtahMountDesc* desc, PtahInstance* out_instance);
    PtahStatus (*unmount)(PtahInstance instance);
    PtahStatus (*batch_begin)(PtahApp app);
    PtahStatus (*batch_commit)(PtahApp app);
    PtahStatus (*batch_abort)(PtahApp app);
    PtahStatus (*set_bool)(PtahInstance inst, uint32_t slot, uint8_t value, uint64_t* out_rev);
    PtahStatus (*get_bool)(PtahInstance inst, uint32_t slot, uint8_t* out_value, uint64_t* out_rev);
    PtahStatus (*set_i64)(PtahInstance inst, uint32_t slot, int64_t value, uint64_t* out_rev);
    PtahStatus (*get_i64)(PtahInstance inst, uint32_t slot, int64_t* out_value, uint64_t* out_rev);
    PtahStatus (*set_f64)(PtahInstance inst, uint32_t slot, double value, uint64_t* out_rev);
    PtahStatus (*get_f64)(PtahInstance inst, uint32_t slot, double* out_value, uint64_t* out_rev);
    PtahStatus (*set_string)(PtahInstance inst, uint32_t slot, PtahStr value, uint64_t* out_rev);
    PtahStatus (*get_string)(PtahInstance inst, uint32_t slot, char* buf, size_t cap, size_t* out_len, uint64_t* out_rev);
    PtahStatus (*on)(PtahInstance inst, uint32_t event_id, const PtahCallback* cb, PtahSub* out_sub);
    PtahStatus (*on_change)(PtahInstance inst, uint32_t slot, const PtahCallback* cb, PtahSub* out_sub);
    PtahStatus (*off)(PtahSub sub);
    PtahStatus (*set_theme)(PtahInstance inst, uint32_t theme_index, uint8_t mode_bits);
} PtahFrameworkApi;

#ifdef __cplusplus
}
#endif

#endif /* PTAH_FRAMEWORK_H */
