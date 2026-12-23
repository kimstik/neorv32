#!/usr/bin/env bash
# Analyze the target once, without rewriting the design or its test bench.
set -euo pipefail
root=$1 out=$2
here=$(dirname "$0")
mkdir -p "$out"
sources=()
while IFS= read -r path || [[ -n $path ]]; do
  path=${path%$'\r'}
  [[ -n $path ]] || continue
  case $path in
    *'/../'*) echo "Invalid source: $path" >&2; exit 1 ;;
    '$NEORV32_HOME/rtl/'*) path=$root/rtl/${path#*/rtl/} ;;
    *) echo "Unexpected source: $path" >&2; exit 1 ;;
  esac
  sources+=("$path")
  if [[ ${path##*/} == neorv32_cpu.vhd ]]; then cpu=$path; fi
done < "$root/rtl/file_list_core.f"

# Ignore comments, case and line breaks in the CPU interface.
interface=$(sed -E 's/--.*//; /^[[:space:]]*end[[:space:]]+entity/Iq' "${cpu:?Missing CPU source}" | tr '\n\r' '  ')
has() {
  if [[ ${interface,,} =~ (^|[^a-z0-9_])$1[[:space:]]*: ]]; then echo 1; else echo 0; fi
}
zcmp=$(has riscv_isa_zcmp)
nvc --std=2008 --work="neorv32:$out/neorv32" -a "${sources[@]}" "$root/sim/xbus_memory.vhd"
nvc --std=2008 --work="neorv32:$out/neorv32" -a -D HAS_ZCMP="$zcmp" -D HAS_FENCED="$(has fenced_i)" -D HAS_MISS="$(has ic_miss_i)" \
  "$here/memory/memory_tb.vhd" "$here/cache/monitor.vhd"
if [[ $zcmp == 1 ]]; then echo '["imc","zcmp"]'; else echo '["imc"]'; fi > "$out/profiles"
