#include <support.h>

void initialise_benchmark(void) {}

// A register move behind a taken branch must not be executed
int benchmark(void) {
  register int moved asm("a0");
  asm volatile (
    ".option push        \n"
    ".option norvc       \n"
    ".balign 4           \n"
    "  addi sp, sp, -16  \n"
    "  li   s1, 1        \n"
    "  li   a0, 0        \n"
    "  sw   s1, 0(sp)    \n"
    "  lw   a5, 0(sp)    \n"
    "  bnez a5, 1f       \n"
    "  .word 0x0000acea  \n" // cm.mva01s s1,s2; illegal halfword
    "1:                  \n"
    "  addi sp, sp, 16   \n"
    ".option pop         \n"
    : "=r" (moved) : : "s1", "a1", "a5", "memory");
  return moved;
}

int verify_benchmark(int moved) { return !moved; }
