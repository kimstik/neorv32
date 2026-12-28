#!/usr/bin/env bash
# Usage: bash .github/benchmarks/dhrystone/build.sh DHRY_ROOT OUTDIR MARCH OPT
set -euo pipefail
# https://github.com/riscv-software-src/riscv-tests
revision=d11abcf43810c3f3abcb3e033d4b7de165cd07e7
if [[ ${1:-} == --revision ]]; then echo "$revision"; exit 0; fi
root=$1 out=$2 port=$(dirname "$0")
src=$root/benchmarks/dhrystone
if [[ $(git -C "$root" rev-parse HEAD) != "$revision" ]] || ! git -C "$root" diff --quiet HEAD -- benchmarks/dhrystone LICENSE; then
  echo "Expected clean riscv-software-src/riscv-tests at $revision" >&2
  exit 2
fi

mkdir -p "$out"
# Keep the upstream loop and both translation units. Replace host setup, timing and reporting only.
sed -e '/#include "util.h"/d' \
    -e 's/^int main .*/int main(void)/' \
    -e 's/Number_Of_Runs = NUMBER_OF_RUNS;/Number_Of_Runs = RUNS;/' \
    -e '/^    Stop_Timer();/,/^  return 0;/c\  bench_stop();\n  return verify(Int_1_Loc, Int_2_Loc, Int_3_Loc, Enum_Loc, Str_1_Loc, Str_2_Loc);' \
    -e '/^  debug_printf(/,/^    Start_Timer();/c\  bench_start();' \
    "$src/dhrystone_main.c" > "$out/dhrystone_main.inc"
# The benchmark files refer to the repository license. Keep its notice with binary distributions.
cp "$root/LICENSE" "$out/LICENSE.dhrystone"
bash "$port/../build.sh" "$out" "$3" "$4" -std=gnu89 -I"$src" -I"$out" "$port/port.c" "$src/dhrystone.c"
