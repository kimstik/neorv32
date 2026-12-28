// Execute all RV32 Zcmp encodings, including the 72 reserved ones, and check registers, stack frame and return path.
// A failure returns (one-based slot << 8) | one-based register image or frame word.
#include <stdint.h>
#include <support.h>

enum { PUSH, POP, POPRETZ, POPRET, MVSA01, MVA01S };
enum { RA, S0, A0 = S0 + 12, A1, SP, PATH, CAUSE, EPC, WORDS };
enum { FALLTHROUGH, RETURN, STALE, TRAP };

extern const uint16_t zcmp_slots[6 * 64][3], zcmp_packed[6 * 64][2];
extern void zcmp_stale(void), zcmp_return(void);
extern void execute(const void *slot, uint32_t *image);

static unsigned check(const uint16_t *instr, unsigned slot) {
  // 112-byte maximum frame with one guard block at each end.
  volatile uint32_t frame[36] __attribute__((aligned(16)));
  uint32_t actual[WORDS], expected[WORDS];
  unsigned op = slot >> 6;
  unsigned arg = slot & 63;
  unsigned list = arg >> 2;
  unsigned x = S0 + (arg >> 3), y = S0 + (arg & 7);
#ifdef __riscv_zcmp
  unsigned reserved = op < MVSA01 ? list < 4 : op == MVSA01 && x == y;
#else
  unsigned reserved = 1; // all encodings are illegal if the extension is disabled
#endif
  unsigned n = op >= MVSA01 || reserved ? 0 : list == 15 ? 13 : list - 3;
  unsigned adjust = ((n + 3) & ~3u) + 4 * (arg & 3); // words
  unsigned top = 32;
  unsigned first = top - n;
  unsigned pop = op >= POP && op <= POPRET;
  unsigned returns = op == POPRETZ || op == POPRET;

  for (unsigned i = 0; i < 36; ++i)
    frame[i] = 0xdead0000u + i;
  for (unsigned i = 0; i < SP; ++i)
    expected[i] = actual[i] = 0xa5000000u + i;
  if (returns) {
    expected[RA] = actual[RA] = (uintptr_t)zcmp_stale;
    frame[first] = (uintptr_t)zcmp_return;
  }
  actual[SP] = (uintptr_t)&frame[pop ? top - adjust : top];
  expected[SP] = actual[SP];
  expected[PATH] = FALLTHROUGH;
  expected[CAUSE] = expected[EPC] = 0;

  if (reserved) {
    expected[PATH] = TRAP;
    expected[CAUSE] = 2; // illegal instruction
    expected[EPC] = (uintptr_t)instr;
  } else if (op == MVSA01) {
    expected[x] = actual[A0];
    expected[y] = actual[A1];
  } else if (op == MVA01S) {
    expected[A0] = actual[x];
    expected[A1] = actual[y];
  } else if (op == PUSH) {
    expected[SP] = (uintptr_t)&frame[top - adjust];
  } else {
    expected[SP] = (uintptr_t)&frame[top];
    for (unsigned i = 0; i < n; ++i)
      expected[i] = frame[first + i]; // ra, s0, ..., s11 in ascending addresses
    if (returns)
      expected[PATH] = RETURN;
    if (op == POPRETZ)
      expected[A0] = 0;
  }

  execute(instr, actual);
  for (unsigned i = 0; i < WORDS; ++i)
    if (actual[i] != expected[i])
      return i + 1;
  for (unsigned i = 0; i < 36; ++i) {
    uint32_t value = 0xdead0000u + i;
    if (returns && i == first)
      value = (uintptr_t)zcmp_return;
    if (op == PUSH && i >= first && i < top)
      value = expected[i - first];
    if (frame[i] != value)
      return WORDS + i + 1;
  }
  return 0;
}

void initialise_benchmark(void) {}

int benchmark(void) {
  for (unsigned slot = 0; slot < 6 * 64; ++slot) {
    unsigned error = check(zcmp_slots[slot], slot);
    if (!error)
      error = check(zcmp_packed[slot], slot);
    if (error)
      return ((slot + 1) << 8) | error;
  }
  return 0;
}

int verify_benchmark(int error) { return !error; }
