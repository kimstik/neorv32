#!/usr/bin/env bash
set -euo pipefail
rtl=$1 out=$2 mode=$3
mkdir -p "$out"
app=processor_check
flags=--stop-time=10ms
case $mode in
  stock) ;;
  off) flags+=" -gRISCV_ISA_Zcmp=false" ;;
  on) flags+=" -gRISCV_ISA_Zcmp=true" ;;
  edge) app=zcmp; flags+=" -gRISCV_ISA_Zcmp=true" ;;
  *) exit 2 ;;
esac
trap 'if test -f "$rtl/sim/ghdl.log"; then cp "$rtl/sim/ghdl.log" "$out/"; fi' EXIT
make -C "$rtl/sw/example/$app" RISCV_PREFIX=riscv-none-elf- USER_FLAGS+="-DUART0_SIM_MODE -DUART1_SIM_MODE" GHDL_RUN_FLAGS="$flags" clean_all install sim 2>&1 | tee "$out/run.log"
if [[ $app == zcmp ]]; then
  for marker in 'All exception tests PASSED.' 'All reserved encoding tests PASSED.' 'Fetch-fault test PASSED.'; do
    grep -Fq "$marker" "$out/run.log"
  done
  grep -Eq 'OK \([1-9][0-9]* hits\)' "$out/run.log"
else
  grep -Fq 'PROCESSOR CHECK COMPLETED SUCCESSFULLY!' "$out/run.log"
fi
