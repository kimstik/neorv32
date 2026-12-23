#!/usr/bin/env bash
# Usage: bash research/coremark/build.sh RTL_ROOT OUTDIR MARCH OPT
set -euo pipefail
src=$1/sw/example/coremark/coremark
port=$(dirname "$0")
if [[ ! -f $src/coremark.h ]]; then
  echo "Missing CoreMark checkout at $src" >&2
  exit 2
fi

# Keep upstream iterate(); the linker drops the renamed reporting program.
bash "$port/../build.sh" "$2" "$3" "$4" -I"$port" -I"$src" -DMAIN_FUNC_NAME=coremark_main \
  "$port/core_portme.c" "$src"/{core_main,core_list_join,core_matrix,core_state,core_util}.c
