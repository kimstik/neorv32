#pragma once
#include <stdint.h>

static inline void bench_word(unsigned value) { *(volatile uint32_t *)0xffff0008 = value; }
static inline void bench_start(void) { __asm__ volatile ("" ::: "memory"); *(volatile uint32_t *)0xffff0004 = 1; __asm__ volatile ("" ::: "memory"); }
static inline void bench_stop(void) { __asm__ volatile ("" ::: "memory"); *(volatile uint32_t *)0xffff0004 = 0; __asm__ volatile ("" ::: "memory"); }
