#!/usr/bin/env bash
# Analyze the target once. All generated files stay in the private work directory.
set -euo pipefail
root=$1 out=$2
here=$(dirname "$0")
mkdir -p "$out"
core=$root/rtl/core
sim=$root/sim
sources=()
while IFS= read -r path; do
  sources+=("$core/${path##*/}")
done < "$root/rtl/file_list_core.f"

# Account for optional CPU ports without modifying the design.
edits=()
if ! grep -qi 'fenced_i[[:space:]]*:' "$core/neorv32_cpu.vhd"; then edits+=(-e '/fenced_i\|ic_miss_i\|dc_miss_i/d'); fi
if ! grep -qi 'RISCV_ISA_Zcmp[[:space:]]*:' "$core/neorv32_cpu.vhd"; then edits+=(-e '/RISCV_ISA_Zcmp/d'); fi
sed -e '' "${edits[@]}" "$here/memory/memory_tb.vhd" > "$out/memory_tb.vhd"

# The MMIO monitor terminates simulation on firmware exit, not a UART timeout.
sed -e '/^  generic (/a\    MAX_CYCLES : positive := 100000;' \
    -e '/^  sim_rx_uart[01] *:/,/^[[:space:]]*);/d' \
    -e '/^end architecture;/i\  monitor: entity work.cache_monitor generic map (MAX_CYCLES) port map (clk_gen, xbus_ext_mem_a_req);' \
    "$sim/neorv32_tb.vhd" > "$out/cache_tb.vhd"
grep -q 'monitor: entity work.cache_monitor' "$out/cache_tb.vhd"
grep -q "entity work.xbus_gateway" "$out/cache_tb.vhd"
nvc --std=2008 --work="neorv32:$out/neorv32" -a "${sources[@]}" "$out/memory_tb.vhd" \
  "$sim"/{jtag_dmi_pkg,psram_model,xbus_gateway,xbus_fmem,xbus_memory}.vhd "$here/cache/monitor.vhd" "$out/cache_tb.vhd"
