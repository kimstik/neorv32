#!/usr/bin/env bash
# Run one matrix job and stop at the first failed simulation.
set -euo pipefail
bundle=$1 test=$2

simulate() {
  local image=$1 top=$2
  shift 2
  echo "Running $image $*"
  nvc --std=2008 --work="neorv32:$bundle/lib/neorv32" --ieee-warnings=off -e -gIMAGE_HEX="$bundle/images/$image/firmware.hex" "$@" -j "$top" -r "$top" --exit-severity=error
}

if [[ $test != smoke* ]]; then
  simulate "$test" memory_tb -gMAX_CYCLES=150000000
  exit
fi
for i in {0..3}; do
  for d in {0..3}; do simulate micro memory_tb -gIWS="$i" -gDWS="$d"; done
done
simulate cache cache_tb
simulate cache cache_tb -gICACHE=true
simulate cache cache_tb -gICACHE=true -gDCACHE=true
