#!/usr/bin/env bash
set -euo pipefail
id=$1 hw=$2 sw=$3
isa=rv32imc_zicsr_zifencei
if [[ $sw == 1 ]]; then isa+=_zcmp; fi
bash research/build.sh image "$isa" -Os research/micro.S research/cache/repeat.S -Wl,--wrap=main
mkdir -p results
rev=$(cat target/.git/lab-revision)
digest=$(sha256sum image/firmware.bin | cut -d' ' -f1)
echo 'id,revision,hw,sw,sha256,cache,latency,cycles,xbus_i,xbus_d,pass' > results/cache.csv
for mode in off i id; do
  for latency in 1 2 3; do
    log=results/$mode-$latency.log
    bash research/cache/run.sh target lib image/firmware.hex "$hw" "$mode" "$latency" 100000 > "$log" 2>&1 || { tail -30 "$log"; exit 1; }
    grep -q 'RESULT exit=0 ' "$log"
    awk -v key="$id,$rev,$hw,$sw,$digest,$mode,$latency" '/MEASURE cycles=/ {
      sub(/^.*MEASURE cycles=/, ""); gsub(/ (xbus_i|xbus_d|pass)=/, ",");
      if (split($0, a, ",") != 4 || a[4] != ++n) exit 1; print key "," $0
    } END {if (n != 2) exit 1}' "$log" >> results/cache.csv
  done
done
cat results/cache.csv
