#!/usr/bin/env bash
# Linux x64: YosysHQ/setup-oss-cad-suite@c7845bc0d335c8076aa22047e85972caa8a916df with version: '2026-05-01'
set -euo pipefail
if [[ $# != 4 || ! $3 =~ ^[01]$ || ! $4 =~ ^(xc7|ecp5)$ ]]; then
  echo 'Usage: bash research/synth/run.sh RTL_ROOT OUTDIR HW_ZCMP(0|1) TARGET(xc7|ecp5)' >&2
  exit 2
fi
rtl=$1 out=$2 hw=$3 target=$4
mkdir -p "$out"
rm -f "$out/synth.csv" "$out/neorv32-obj08.cf"
revision=unversioned
if [[ -e $rtl/.git ]]; then revision=$(git -C "$rtl" rev-parse HEAD); fi
if [[ -f $rtl/.git/lab-revision ]]; then revision=$(cat "$rtl/.git/lab-revision"); fi

# RV32IMC + base counters, default tuning. Elaborate the CPU itself: both bus
# responses are unconstrained inputs and all requests remain top-level outputs.
generics=(-gRISCV_ISA_M=true -gRISCV_ISA_C=true -gRISCV_ISA_Zicntr=true)
if grep -qi '^[[:space:]]*RISCV_ISA_Zcmp[[:space:]]*:' "$rtl/rtl/core/neorv32_cpu.vhd"; then
  zcmp=false
  if [[ $hw == 1 ]]; then zcmp=true; fi
  generics+=("-gRISCV_ISA_Zcmp=$zcmp")
elif [[ $hw == 1 ]]; then
  echo 'This RTL has no Zcmp generic' >&2
  exit 2
fi
case $target in
  xc7) synth='synth_xilinx -family xc7 -flatten -noiopad -noclkbuf' ;;
  ecp5) synth='synth_ecp5' ;;
esac
{
  echo "$revision $target ${generics[*]}"
  ghdl --version
  yosys -V
  if [[ $target == ecp5 ]]; then nextpnr-ecp5 --version; fi
} 2>&1 | tee "$out/tools.log"

sources=()
while IFS= read -r path; do
  sources+=("$rtl/rtl/core/${path##*/}")
done < "$rtl/rtl/file_list_core.f"
flags=(--std=08 --work=neorv32 --workdir="$out")
trap 'tail -40 "$log" >&2' ERR
log=$out/ghdl.log
ghdl -a "${flags[@]}" "${sources[@]}" > "$log" 2>&1
ghdl synth "${flags[@]}" --out=verilog --no-formal "${generics[@]}" neorv32_cpu > "$out/cpu.v" 2>> "$log"
log=$out/yosys.log
yosys -p "$synth -top neorv32_cpu; check -assert" -o "$out/mapped.json" "$out/cpu.v" > "$log" 2>&1
if [[ $target == ecp5 ]]; then
  for seed in 1 2 3 4 5; do
    log=$out/nextpnr-$seed.log
    nextpnr-ecp5 --85k --package CABGA381 --speed 6 --out-of-context --seed "$seed" --freq 50 --timing-allow-fail \
      --json "$out/mapped.json" --report "$out/route-$seed.json" > "$log" 2>&1
  done
fi
trap - ERR
python3 "$(dirname "$0")/stats.py" "$out" "$revision" "$hw" "$target" | tee "$out/synth.csv"
