#pragma once
#include <stddef.h>
#include <stdint.h>

typedef uint8_t   ee_u8;
typedef int16_t   ee_s16;
typedef uint16_t  ee_u16;
typedef int32_t   ee_s32;
typedef uint32_t  ee_u32;
typedef uintptr_t ee_ptr_int;
typedef size_t    ee_size_t;
#define align_mem(p) ((void *)(((ee_ptr_int)(p) + 3) & ~(ee_ptr_int)3))

#define HAS_STDIO 0
#define HAS_PRINTF 0
#define HAS_FLOAT 0
#define MULTITHREAD 1
#define SEED_METHOD SEED_VOLATILE
#define MEM_METHOD MEM_STATIC

// Declarations needed to compile the unused standalone entry point.
typedef ee_u32 CORE_TICKS;
typedef struct { ee_u8 portable_id; } core_portable;
extern int default_num_contexts;
void portable_init(core_portable *p, int *argc, char *argv[]);
void portable_fini(core_portable *p);
#define ee_printf(...) ((void)0)
