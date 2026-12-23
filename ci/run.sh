#!/usr/bin/env bash
# Run one group from a prepared bundle. Each job owns its NVC library.
set -euo pipefail
bundle=$1 group=$2
lib=$bundle/lib
out=$bundle/logs
mkdir -p "$out"
hw=false
if grep -q RISCV_ISA_Zcmp "$lib/memory_tb.vhd"; then hw=true; fi
failed=0

simulate() {
  local name=$1 top=$2 log=$out/$1.log
  shift 2
  echo "Running $name"
  if nvc --std=2008 --work="neorv32:$lib/neorv32" --ieee-warnings=off -e "$@" -j "$top" -r "$top" --exit-severity=error > "$log" 2>&1 &&
     grep -q 'RESULT exit=0 ' "$log"; then
    grep -E 'MEASURE |RESULT ' "$log"
  else
    tail -25 "$log"
    echo "::error::$name failed"
    failed=1
  fi
}

cpu() {
  simulate "$1-$2-$3" memory_tb -gIMAGE_HEX="$bundle/images/$1/firmware.hex" -gHW_ZCMP="$hw" -gIWS="$2" -gDWS="$3" -gMAX_CYCLES="$4"
}

case $group in
  ports)
    cpu branch 0 0 1000
    for i in {0..3}; do
      for d in {0..3}; do cpu micro "$i" "$d" 10000; done
    done ;;
  cache)
    trace=TRACE_SIMLOG_EN
    if grep -q TRACE_LOG_EN "$lib/cache_tb.vhd"; then trace=TRACE_LOG_EN; fi
    for mode in off i id; do
      ic=false dc=false
      if [[ $mode != off ]]; then ic=true; fi
      if [[ $mode == id ]]; then dc=true; fi
      simulate "$mode" neorv32_tb -gJTAG_TESTS_EN=false -gSMC_PSRAM_EN=false -gDUAL_CORE_EN=false -g"$trace"=false \
        -gBOOT_MODE_SELECT=1 -gIMEM_EN=false -gDMEM_SIZE=65536 -gEXT_MEM_A_EN=true -gEXT_MEM_A_SIZE=262144 \
        -gEXT_MEM_A_FILE="$bundle/images/cache/firmware.hex" -gEXT_MEM_A_LATE=3 -gICACHE_EN="$ic" -gDCACHE_EN="$dc"
      # The code and its single ROM literal fit in the caches on the second pass.
      case $mode in
        off) warm='[1-9][0-9]* xbus_d=1' ;;
        i)   warm='0 xbus_d=1' ;;
        id)  warm='0 xbus_d=0' ;;
      esac
      if ! grep -Eq 'MEASURE .* xbus_i=[1-9][0-9]* xbus_d=[1-9][0-9]* pass=1' "$out/$mode.log" ||
         ! grep -Eq "MEASURE .* xbus_i=$warm pass=2" "$out/$mode.log"; then
        echo "::error::Unexpected external memory traffic with cache mode $mode"
        failed=1
      fi
    done ;;
  *) cpu "$group" 0 0 150000000 ;;
esac
exit "$failed"
