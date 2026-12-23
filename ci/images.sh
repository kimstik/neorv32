#!/usr/bin/env bash
# Build one verified firmware per workload. The target supplies no build scripts.
set -euo pipefail
src=$1 out=$2
isa=rv32imc_zicsr_zifencei
case $3 in
  imc) ;;
  zcmp) isa+=_zcmp ;;
  *) echo "Unknown profile: $3" >&2; exit 1 ;;
esac
here=$(dirname "$0")
build() { bash "$here/build.sh" "$@"; }
build "$out/branch" rv32im_zicsr_zifencei -Os "$here/branch.S"
build "$out/micro" "$isa" -Os "$here/micro.S"
build "$out/cache" "$isa" -Os "$here/micro.S" "$here/cache/repeat.S" -Wl,--wrap=main
for dir in "$src"/src/*; do
  app=${dir##*/}
  opt=-Os
  flags=()
  case $app in
    huffbench|depthconv) opt=-O3 ;;
    xgboost) flags=(-DXGBOOST) ;;
  esac
  build "$out/$app" "$isa" "$opt" -std=gnu17 -I"$src/support" -DGLOBAL_SCALE_FACTOR=1 -DWARMUP_HEAT=1 \
    "$here/embench/main.c" "$src/support/beebsc.c" "$dir"/*.c "${flags[@]}" -Wl,--start-group -lm -lc -lgcc -Wl,--end-group
done
