#include "support.h"

#define MMIO(offset) (*(volatile unsigned *)(0xf0000000 + (offset)))

int main(void) {
  initialise_benchmark();
  MMIO(4) = 1;
  int result = benchmark();
  MMIO(4) = 0;
  MMIO(8) = result;
#ifdef XGBOOST
  // The upstream threshold truncates to zero at GSF=1. Check the exact number of correct predictions.
  if (result != 126) return 1;
#endif
  // Embench reserves -1 for an unverified workload.
  return verify_benchmark(result) != 1;
}
