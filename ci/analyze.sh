#!/usr/bin/env bash
# Analyze the target once, without rewriting the design or its test bench.
set -euo pipefail
root=$1 out=$2
here=$(dirname "$0")
mkdir -p "$out"
if grep -qi riscv_isa_zcmp "$root/rtl/core/neorv32_cpu.vhd"; then zcmp=1 profiles='["imc","zcmp"]'; else zcmp=0 profiles='["imc"]'; fi
nvc --std=2008 --work="neorv32:$out/neorv32" -a -D HAS_ZCMP=$zcmp $(sed "s|\$NEORV32_HOME|$root|; s/\r$//" "$root/rtl/file_list_core.f") \
  "$root/sim/xbus_memory.vhd" "$here/memory/memory_tb.vhd" "$here/cache/monitor.vhd"
echo "$profiles" > "$out/profiles"
