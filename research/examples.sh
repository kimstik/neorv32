#!/usr/bin/env bash
set -euo pipefail
rtl=$1 out=$2 opt=$3
mkdir -p "$out"
echo 'revision,program,opt,isa,text,rodata,image_bytes,push,pop,popret,popretz,mvsa01,mva01s' > "$out/size.csv"
for suffix in "" _zcmp; do
  for app in hello_world game_of_life bus_explorer processor_check; do
    march=rv32imc_zicsr_zifencei$suffix
    if [[ $app == processor_check ]]; then march=rv32imac_zicsr_zifencei$suffix; fi
    dir=$rtl/sw/example/$app
    stem=$out/$app-$march
    make -C "$dir" RISCV_PREFIX=riscv-none-elf- MARCH="$march" EFFORT="$opt" LDFLAGS=-Wl,--defsym,__neorv32_rom_size=64k clean_all elf > "$stem.log" 2>&1 || { tail -40 "$stem.log"; exit 1; }
    riscv-none-elf-size -A "$dir/main.elf" > "$stem.size"
    riscv-none-elf-objcopy -O binary "$dir/main.elf" "$stem.bin"
    riscv-none-elf-objdump -d "$dir/main.elf" > "$stem.asm"
    awk -v rev="$(git -C "$rtl" rev-parse HEAD)" -v name="$app" -v opt="$opt" -v isa="$march" -v bytes="$(stat -c%s "$stem.bin")" '
      $1==".text" {text=$2} $1==".rodata" {ro=$2} $3~/^cm\./ {n[$3]++}
      END {OFS=","; print rev,name,opt,isa,text+0,ro+0,bytes,n["cm.push"]+0,n["cm.pop"]+0,n["cm.popret"]+0,n["cm.popretz"]+0,n["cm.mvsa01"]+0,n["cm.mva01s"]+0}' "$stem.size" "$stem.asm" >> "$out/size.csv"
  done
done
cat "$out/size.csv"
