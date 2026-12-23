#!/usr/bin/env bash
# Usage: bash research/embench/build.sh EMBENCH_ROOT OUTDIR MARCH OPT PROGRAM
set -euo pipefail
port=$(dirname "$0")
# https://github.com/embench/embench-iot
revision=09c2ed8c3b7008c95d08b038de4a3f6dc103ed70
programs=(aha-mont64 crc32 depthconv edn huffbench matmult-int md5sum nettle-aes nettle-sha256
          nsichneu picojpeg qrduino sglib-combined slre statemate tarfind ud wikisort xgboost)

case ${1:-} in
  --revision) echo "$revision"; exit 0 ;;
  --list) printf '%s\n' "${programs[@]}"; exit 0 ;;
esac
if [[ $# != 5 || ! $5 =~ ^[a-z0-9-]+$ || " ${programs[*]} " != *" $5 "* ]]; then
  echo "Expected EMBENCH_ROOT OUTDIR MARCH OPT PROGRAM (see --list)" >&2
  exit 2
fi
src=$1
if [[ $(git -C "$src" rev-parse HEAD) != "$revision" || -n $(git -C "$src" status --porcelain -- support "src/$5") ]]; then
  echo "Expected clean embench/embench-iot sources at $revision" >&2
  exit 2
fi

# Keep the upstream local loop counts and default warmup, not a suite score.
flags=()
if [[ $5 == xgboost ]]; then flags=(-DXGBOOST); fi
bash "$port/../build.sh" "$2" "$3" "$4" -std=gnu17 -I"$src/support" -DGLOBAL_SCALE_FACTOR=1 -DWARMUP_HEAT=1 \
  "$port/main.c" "$src/support/beebsc.c" "$src/src/$5"/*.c "${flags[@]}" -Wl,--start-group -lm -lc -lgcc -Wl,--end-group
