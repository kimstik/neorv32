#include "lab.h"
#include "dhrystone.h"

// Short Dhrystone C 2.2 workload for RTL comparisons, not a DMIPS score.
enum { RUNS = 32 };
static int verify(int a, int b, int c, Enumeration e, const char *s1, const char *s2);
#include "dhrystone_main.inc"

char *strcpy(char *dst, const char *src) {
  char *p = dst;
  while ((*p++ = *src++) != 0) {}
  return dst;
}

int strcmp(const char *a, const char *b) {
  while (*a && *a == *b) { ++a; ++b; }
  return (unsigned char)*a - (unsigned char)*b;
}

static int valid_record(Rec_Pointer p, Enumeration e, int n) {
  return p && p->Ptr_Comp == Next_Ptr_Glob && p->Discr == Ident_1 &&
         p->variant.var_1.Enum_Comp == e && p->variant.var_1.Int_Comp == n &&
         !strcmp(p->variant.var_1.Str_Comp, "DHRYSTONE PROGRAM, SOME STRING");
}

// Check the reference values printed by dhrystone_main.c while its records are still live.
static int verify(int a, int b, int c, Enumeration e, const char *s1, const char *s2) {
  lab_word(Arr_2_Glob[8][7]);
  if (Int_Glob != 5 || Bool_Glob != 1 || Ch_1_Glob != 'A' || Ch_2_Glob != 'B') return 1;
  if (Arr_1_Glob[8] != 7 || Arr_2_Glob[8][7] != RUNS + 10) return 2;
  if (!valid_record(Ptr_Glob, Ident_3, 17) || !valid_record(Next_Ptr_Glob, Ident_2, 18)) return 3;
  if (a != 5 || b != 13 || c != 7 || e != Ident_2) return 4;
  return (strcmp(s1, "DHRYSTONE PROGRAM, 1'ST STRING") || strcmp(s2, "DHRYSTONE PROGRAM, 2'ND STRING")) ? 5 : 0;
}
