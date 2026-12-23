#!/usr/bin/env bash
# Usage: bash research/cache/run.sh RTL_ROOT OUTDIR IMAGE_HEX HW_ZCMP MODE LATENCY MAX_CYCLES
# Example: build once for paired passes, then reuse the exact image for off/i/id:
# bash research/build.sh image rv32imc_zicsr_zifencei -Os research/micro.S research/cache/repeat.S -Wl,--wrap=main
# bash research/cache/run.sh target cache-lib image/firmware.hex 0 id 3 100000
# Pass 1 enters main after cache invalidation; pass 2 retains cache state across
# CRT startup. Setup before the first marker can warm lines in either pass.
# Ordinary single-pass images also work. LATENCY is EXT_MEM_A_LATE, not CPU WS.
set -euo pipefail
if [[ $# != 7 || ! $4 =~ ^[01]$ || ! $5 =~ ^(off|i|id)$ || ! $6 =~ ^[1-9][0-9]{0,3}$ || $6 -gt 4096 || ! $7 =~ ^[1-9][0-9]*$ ]]; then
  echo 'Expected RTL_ROOT OUTDIR IMAGE_HEX HW_ZCMP(0|1) MODE(off|i|id) LATENCY(1..4096) MAX_CYCLES' >&2
  exit 2
fi
root=$1 out=$2 image=$3
sim=$root/sim
bench=$sim/neorv32_tb.vhd
mkdir -p "$out"
# xbus_memory silently pads bad digits and truncates oversized files.
if ! awk '{sub(/\r$/, ""); if (length != 8 || /[^[:xdigit:]]/) bad=1} END {exit bad || !NR || NR>65536}' "$image"; then
  echo 'Expected 1..65536 lines of 8 hex digits' >&2
  exit 2
fi

args=(-gJTAG_TESTS_EN=false -gSMC_PSRAM_EN=false -gDUAL_CORE_EN=false -gTRACE_SIMLOG_EN=false
      -gBOOT_MODE_SELECT=1 -gIMEM_EN=false -gDMEM_SIZE=65536 -gEXT_MEM_A_EN=true -gEXT_MEM_A_SIZE=262144
      "-gEXT_MEM_A_FILE=$image" -gEXT_MEM_A_LATE="$6" -gMAX_CYCLES="$7")
if grep -qi 'RISCV_ISA_Zcmp[[:space:]]*:' "$bench"; then
  zcmp=false
  if [[ $4 == 1 ]]; then zcmp=true; fi
  args+=(-gRISCV_ISA_Zcmp="$zcmp")
elif [[ $4 == 1 ]]; then
  echo 'This RTL has no Zcmp generic' >&2
  exit 2
fi
icache=false dcache=false
if [[ $5 != off ]]; then icache=true; fi
if [[ $5 == id ]]; then dcache=true; fi

sources=()
while IFS= read -r path; do
  sources+=("$root/rtl/core/${path##*/}")
done < "$root/rtl/file_list_core.f"
sources+=("$sim"/{jtag_dmi_pkg,psram_model,xbus_gateway,xbus_fmem,xbus_memory}.vhd "$(dirname "$0")/monitor.vhd")
flags=(--std=08 --work=neorv32 --workdir="$out")
version=$(ghdl --version)
key=$({ echo "$version"; sha256sum "$0" "$bench" "${sources[@]}"; } | sha256sum)
if [[ ! -f $out/cache.key || $(<"$out/cache.key") != "$key" ]]; then
  # Instrument only a local copy of the stock bench. Omit the two UART log
  # writers, keep the default cache geometry and registered DMEM/XBUS paths.
  sed -e '/^  generic (/a\    MAX_CYCLES : positive := 1000000;' \
      -e '/^  sim_rx_uart[01]:/,/^  );/d' \
      -e 's/XBUS_TIMEOUT *=> 2048,/XBUS_TIMEOUT => 8192,/' \
      -e '/^end architecture;/i\  monitor: entity work.cache_monitor generic map (MAX_CYCLES) port map (clk_gen, xbus_ext_mem_a_req);' \
      "$bench" > "$out/cache_tb.vhd"
  grep -q 'monitor: entity work.cache_monitor' "$out/cache_tb.vhd"
  ghdl -a "${flags[@]}" "${sources[@]}" "$out/cache_tb.vhd"
  if [[ $version != *mcode* ]]; then ghdl -e "${flags[@]}" -o "$out/neorv32_tb" neorv32_tb; fi
  echo "$key" > "$out/cache.key"
fi
printf 'CACHE mode=%s latency=%s zcmp=%s\n' "$5" "$6" "$4"
run=("$out/neorv32_tb")
if [[ $version == *mcode* ]]; then run=(ghdl -r "${flags[@]}" neorv32_tb); fi
"${run[@]}" "${args[@]}" -gICACHE_EN="$icache" -gDCACHE_EN="$dcache" \
  --max-stack-alloc=0 --ieee-asserts=disable --assert-level=error
