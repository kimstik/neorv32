#!/usr/bin/env bash
# Usage: [SIM=nvc] bash .github/benchmarks/memory/run.sh RTL_ROOT OUTDIR IMAGE_HEX HW_ZCMP IWS DWS MAX_CYCLES
set -euo pipefail
if [[ $# != 7 || ! $4 =~ ^[01]$ || ! $5 =~ ^[0-3]$ || ! $6 =~ ^[0-3]$ || ! $7 =~ ^[1-9][0-9]*$ ]]; then
  echo 'Expected RTL_ROOT OUTDIR IMAGE_HEX HW_ZCMP(0|1) IWS(0..3) DWS(0..3) MAX_CYCLES' >&2
  exit 2
fi
root=$1 out=$2 image=$3 sim=${SIM:-ghdl}
core=$root/rtl/core
bench=$(dirname "$0")/memory_tb.vhd
mkdir -p "$out"
[[ -r $image ]] || { echo "Cannot read $image" >&2; exit 2; }

# Use the revision's CPU dependency order, including separate FPU files on newer RTL.
sources=()
while IFS= read -r path; do
  file=${path##*/}
  case $file in
    neorv32_package.vhd|neorv32_sys.vhd|neorv32_prim.vhd|neorv32_cpu*.vhd|neorv32_fpu*.vhd) sources+=("$core/$file") ;;
  esac
done < "$root/rtl/file_list_core.f"

# Adapt only the bench to the old fence ports and the optional ISA generic.
edits=()
if ! grep -qi 'fenced_i[[:space:]]*:' "$core/neorv32_cpu.vhd"; then
  edits+=(-e '/fenced_i\|ic_miss_i\|dc_miss_i/d')
fi
if ! grep -qi 'RISCV_ISA_Zcmp[[:space:]]*:' "$core/neorv32_cpu.vhd"; then
  if [[ $4 == 1 ]]; then echo 'This RTL has no Zcmp generic' >&2; exit 2; fi
  edits+=(-e '/RISCV_ISA_Zcmp/d')
fi
zcmp=false
if [[ $4 == 1 ]]; then zcmp=true; fi
args=("-gIMAGE_HEX=$image" -gHW_ZCMP="$zcmp" -gIWS="$5" -gDWS="$6" -gMAX_CYCLES="$7")

case $sim in
  ghdl) flags=(--std=08 --work=neorv32 --workdir="$out") ;;
  nvc) flags=(--std=2008 --work="neorv32:$out/neorv32") ;;
  *) echo 'SIM must be ghdl or nvc' >&2; exit 2 ;;
esac

# Reuse the analysis across images, ISA settings and wait states in the same job.
version=$("$sim" --version)
key=$({ echo "$version"; sha256sum "$0" "$bench" "${sources[@]}"; } | sha256sum)
stamp=$out/$sim.key
if [[ ! -f $stamp || $(<"$stamp") != "$key" ]]; then
  sed -e '' "${edits[@]}" "$bench" > "$out/memory_tb.vhd"
  sources+=("$out/memory_tb.vhd")
  if [[ $sim == ghdl ]]; then
    ghdl -a "${flags[@]}" "${sources[@]}"
    if [[ $version != *mcode* ]]; then ghdl -e "${flags[@]}" -o "$out/memory_tb" memory_tb; fi
  else
    nvc "${flags[@]}" -a "${sources[@]}"
  fi
  echo "$key" > "$stamp"
fi
if [[ $sim == ghdl ]]; then
  run=("$out/memory_tb")
  if [[ $version == *mcode* ]]; then run=(ghdl -r "${flags[@]}" memory_tb); fi
  "${run[@]}" "${args[@]}" --max-stack-alloc=0 --assert-level=error --ieee-asserts=disable
else
  nvc "${flags[@]}" --ieee-warnings=off -e "${args[@]}" -j memory_tb -r memory_tb --exit-severity=error
fi
