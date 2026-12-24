#include <neorv32.h>
#include <support.h>

// The testbench stops as soon as one of these bits is set
#define PASS 0b01
#define FAIL 0b10

static void __attribute__((interrupt, aligned(4))) trap_handler(void) { neorv32_gpio_port_set(FAIL); }

int main(void) {
  neorv32_cpu_csr_write(CSR_MTVEC, (uint32_t)&trap_handler);
  initialise_benchmark();
  int result = benchmark();
#ifdef EXPECTED
  int passed = (result == EXPECTED);
#else
  int passed = (verify_benchmark(result) == 1);
#endif
  neorv32_gpio_port_set(passed ? PASS : FAIL);
  return 0;
}
