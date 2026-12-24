#!/usr/bin/env bash
# Analyze the target once, without rewriting the design or its test bench.
set -euo pipefail
root=$1 out=$2
here=$(dirname "$0")
mkdir -p "$out"
nvc --std=2008 --work="neorv32:$out/neorv32" -a $(sed "s|\$NEORV32_HOME|$root|; s/\r$//" "$root/rtl/file_list_core.f") \
  "$root/sim/xbus_memory.vhd" "$here/memory/memory_tb.vhd" "$here/cache/monitor.vhd"
