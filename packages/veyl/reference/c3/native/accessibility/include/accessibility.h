#pragma once
#include <stdint.h>
#include <stddef.h>
/* Private flattened packets, matching exact pinned Rust projection. */
enum { A11Y_ABI=2,A11Y_NODES=256,A11Y_TEXT=65536,A11Y_CHARACTERS=8192,A11Y_RELATIONS=256,A11Y_REQUEST_TEXT=2048,A11Y_QUEUE=128 };
typedef struct {uint64_t tree,revision,id,incarnation;} A11yStamp;
typedef struct {uint32_t offset,length,present;} A11yRange;
typedef struct {
 uint64_t id,incarnation,parent;uint32_t role,flags,actions,states[6],number_mask;double numbers[11];
 uint32_t index_mask;uint64_t indices[9];A11yRange strings[20];uint32_t geometry;double bounds[4];
 uint32_t character_offset,character_count,characters,selection;uint64_t anchor;uint32_t anchor_character;uint64_t focus;uint32_t focus_character;
} A11yNode;
typedef struct {uint64_t source,target;uint32_t kind;} A11yRelation;
typedef struct {uint32_t abi,node_count,text_count,character_count,relation_count,reserved;uint64_t tree,revision,focus;
 A11yNode nodes[A11Y_NODES];A11yRelation relations[A11Y_RELATIONS];uint8_t text[A11Y_TEXT],characters[A11Y_CHARACTERS];} A11ySnapshot;
typedef struct {A11yStamp target;uint32_t action,kind;int32_t custom_id;uint32_t unit,hint,length;double number,x,y;
 uint64_t anchor;uint32_t anchor_character;uint64_t focus;uint32_t focus_character;uint8_t value[A11Y_REQUEST_TEXT];} A11yRequest;
typedef int (*A11yWake)(uintptr_t,uint64_t,uint64_t,uint32_t);
typedef struct {uintptr_t hwnd;uint64_t identity,generation,demand;uint32_t message,thread,focused,reserved;A11yWake wake;} A11yTarget;
typedef struct {uint32_t flags,pending;uint64_t generation,demand,tree,revision,dropped,unsupported,failed_wakes;} A11yStatus;
typedef int (*A11yMessage)(const void*,uint32_t,uintptr_t,intptr_t,intptr_t*);
typedef uint64_t (*A11yRelease)(const void*);
uint32_t ptah_accessibility_fact(uint32_t);
/* ABI2: null snapshot installs an unbound provider; publish always requires
   a complete non-null validated snapshot. */
int ptah_accessibility_create(const A11yTarget*,const A11ySnapshot*,const void**);
int ptah_accessibility_publish(const void*,const A11ySnapshot*);
int ptah_accessibility_status(const void*,A11yStatus*);
int ptah_accessibility_drain(const void*,A11yRequest*,uint32_t,uint32_t*);
int ptah_accessibility_message(const void*,uint32_t,uintptr_t,intptr_t,intptr_t*);
uint64_t ptah_accessibility_release(const void*);
