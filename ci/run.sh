#!/usr/bin/env bash
# Each matrix job owns its NVC library and runs one firmware profile.
set -euo pipefail
bundle=$1 group=$2 profile=$3
lib=$bundle/lib
images=$bundle/images/$profile
out=$bundle/logs/$profile
mkdir -p "$out"
case $profile in
  imc)  hw=false ;;
  zcmp)
    if [[ $(<"$lib/zcmp") != 1 ]]; then echo "Zcmp not supported by this target" >&2; exit 1; fi
    hw=true ;;
  *) echo "Unknown profile: $profile" >&2; exit 1 ;;
esac
failed=0

simulate() {
  local name=$1 top=$2 log=$out/$1.log
  shift 2
  echo "Running $name"
  if nvc --std=2008 --work="neorv32:$lib/neorv32" --ieee-warnings=off -e -gHW_ZCMP="$hw" "$@" -j "$top" -r "$top" --exit-severity=error > "$log" 2>&1 &&
     grep -q 'RESULT exit=0 ' "$log"; then
    grep -E 'MEASURE |RESULT ' "$log"
  else
    tail -25 "$log"
    echo "::error::$profile/$name failed"
    failed=1
  fi
}

cpu() {
  simulate "$1-$2-$3" memory_tb -gIMAGE_HEX="$images/$1/firmware.hex" -gIWS="$2" -gDWS="$3" -gMAX_CYCLES="$4" -gMEASURE="${5:-true}"
}

case $group in
  ports)
    cpu branch 0 0 1000 false
    for i in {0..3}; do
      for d in {0..3}; do cpu micro "$i" "$d" 10000; done
    done ;;
  cache)
    for mode in off i id; do
      case $mode in
        off) ic=false dc=false warm='[1-9][0-9]* xbus_d=1' ;;
        i)   ic=true  dc=false warm='0 xbus_d=1' ;;
        id)  ic=true  dc=true  warm='0 xbus_d=0' ;;
      esac
      simulate "$mode" cache_tb -gIMAGE_HEX="$images/cache/firmware.hex" -gICACHE="$ic" -gDCACHE="$dc"
      # The code and its single ROM literal fit in the caches on the second pass.
      if ! grep -Eq 'MEASURE .* xbus_i=[1-9][0-9]* xbus_d=[1-9][0-9]* pass=1' "$out/$mode.log" ||
         ! grep -Eq "MEASURE .* xbus_i=$warm pass=2" "$out/$mode.log"; then
        echo "::error::Unexpected external memory traffic with cache mode $mode"
        failed=1
      fi
    done ;;
  *) cpu "$group" 0 0 150000000 ;;
esac
exit "$failed"
