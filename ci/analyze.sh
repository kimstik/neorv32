#!/usr/bin/env bash
# Analyze the target once, without rewriting the design or its test bench.
set -euo pipefail
root=$1 out=$2
here=$(dirname "$0")
mkdir -p "$out"
core=$root/rtl/core
sources=()
while IFS= read -r path || [[ -n $path ]]; do
  sources+=("$core/${path##*/}")
done < "$root/rtl/file_list_core.f"

# Older CPU interfaces lack the fence completion and cache miss inputs.
has() {
  if grep -Eqi "^[[:space:]]*$1[[:space:]]*:" "$core/neorv32_cpu.vhd"; then echo 1; else echo 0; fi
}
zcmp=$(has RISCV_ISA_Zcmp)
echo "$zcmp" > "$out/zcmp"
nvc --std=2008 --work="neorv32:$out/neorv32" -a "${sources[@]}" "$root/sim/xbus_memory.vhd"
nvc --std=2008 --work="neorv32:$out/neorv32" -a -D HAS_ZCMP="$zcmp" -D HAS_FENCED="$(has fenced_i)" -D HAS_MISS="$(has ic_miss_i)" \
  "$here/memory/memory_tb.vhd" "$here/cache/monitor.vhd"
