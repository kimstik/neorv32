#!/usr/bin/env bash
# Usage: [SIM=nvc] bash research/probe/run.sh RTL_ROOT OUTDIR
set -euo pipefail
root=${1:?expected RTL checkout root} out=${2:?expected output directory}
core=$root/rtl/core
mkdir -p "$out"

# Keep the revision's analysis order (including the FPU split on newer cores).
sources=()
while IFS= read -r path; do
  file=${path##*/}
  case $file in
    neorv32_package.vhd|neorv32_sys.vhd|neorv32_prim.vhd|neorv32_cpu*.vhd|neorv32_fpu*.vhd) sources+=("$core/$file") ;;
  esac
done < "$root/rtl/file_list_core.f"

# Adapt the bench, never the RTL. Cores without Zcmp run just the controls.
bench=$out/probe_tb.vhd
edits=()
if grep -qi 'CPU_TRACE_EN' "$core/neorv32_cpu.vhd"; then
  edits+=(-e 's/TRACE_PORT_EN/CPU_TRACE_EN/' -e 's/rd_wdata/rd_rdata/' -e '/fenced_i =>/d')
fi
tests=(step_nop count_nop count_sw fault_lw)
if grep -qi 'RISCV_ISA_Zcmp[[:space:]]*:' "$core/neorv32_cpu.vhd"; then
  tests+=(redirect_move push step_push count_push count_push13 fault_push fault_popret)
else
  echo 'No Zcmp generic: controls only'
  edits+=(-e '/RISCV_ISA_Zcmp =>/d')
fi
suite=${3:-probe}
if [[ $suite == boundary ]]; then
  tests=(step_push step_pop step_popret step_popretz step_mvsa01 step_mva01s step_before step_fault cnt_push cnt_pop cnt_popret cnt_popretz cnt_mvsa01 cnt_mva01s cnt_dbl cnt_fault trig_mvsa01 trig_push trig_popret irq_push irq_popretz irq_fault)
fi
sed -e '' "${edits[@]}" "$(dirname "$0")/$suite.vhd" > "$bench"

case ${SIM:-ghdl} in
  ghdl)
    build=$(mktemp -d "$out/ghdl.XXXXXXXX")
    flags=(--std=08 --work=neorv32 --workdir="$build")
    ghdl -a "${flags[@]}" "${sources[@]}" "$bench"
    ghdl -e "${flags[@]}" -o "$build/probe" probe
    # mcode runs in-process; compiled backends produce a standalone executable.
    cmd=(ghdl -r "${flags[@]}" probe)
    if [[ -x $build/probe ]]; then cmd=("$build/probe"); fi
    run() { "${cmd[@]}" -gscenario="$1" --assert-level=error --ieee-asserts=disable-at-0; }
    ;;
  nvc)
    flags=(--std=2008 --work="neorv32:$out/neorv32" --ieee-warnings=off-at-0)
    nvc "${flags[@]}" -a "${sources[@]}" "$bench"
    run() { nvc "${flags[@]}" -e -g scenario="$1" -j probe -r probe --exit-severity=error; }
    ;;
  *) echo 'SIM must be ghdl or nvc' >&2; exit 2 ;;
esac

status=0
for test in "${tests[@]}"; do
  log=$out/$test.log
  if run "$test" > "$log" 2>&1 && grep -Fq "PASS $test" "$log"; then
    echo "PASS $test"
  else
    cat "$log"
    echo "FAIL $test"
    status=1
  fi
done
exit "$status"
