#include "bench.h"
#include "support.h"
#include <string.h>

// Several upstream verifiers compare entire output arrays.
int memcmp(const void *a, const void *b, size_t n) {
  const unsigned char *x = a, *y = b;
  for (size_t i = 0; i < n; ++i) {
    if (x[i] != y[i]) return x[i] - y[i];
  }
  return 0;
}

int main(void) {
  initialise_benchmark();
  warm_caches(WARMUP_HEAT);
  bench_start();
  int result = benchmark();
  bench_stop();
  bench_word(result);
#ifdef XGBOOST
  // The upstream threshold truncates to zero at GSF=1. Check the exact number of correct predictions.
  if (result != 126) return 1;
#endif
  // Embench reserves -1 for an unverified workload.
  return verify_benchmark(result) != 1;
}
