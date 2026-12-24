#!/usr/bin/env bash
# Run one matrix job and stop at the first failed simulation.
set -euo pipefail
bundle=$1 test=$2 profile=$3
hw=false
if [[ $profile == zcmp ]]; then hw=true; fi

simulate() {
  local image=$1 top=$2
  shift 2
  echo "Running $profile/$image $*"
  nvc --std=2008 --work="neorv32:$bundle/lib/neorv32" --ieee-warnings=off -e -gHW_ZCMP="$hw" \
    -gIMAGE_HEX="$bundle/images/$profile/$image/firmware.hex" "$@" -j "$top" -r "$top" --exit-severity=error
}

if [[ $test != smoke* ]]; then
  simulate "$test" memory_tb -gMAX_CYCLES=150000000
  exit
fi
simulate branch memory_tb -gMEASURE=false
for i in {0..3}; do
  for d in {0..3}; do simulate micro memory_tb -gIWS="$i" -gDWS="$d"; done
done
simulate cache cache_tb
simulate cache cache_tb -gICACHE=true
simulate cache cache_tb -gICACHE=true -gDCACHE=true
