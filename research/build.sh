#!/usr/bin/env bash
set -euo pipefail
out=$1 march=$2 opt=$3
shift 3
mkdir -p "$out"
lab=$(dirname "$(realpath "$0")")
elf=$out/firmware.elf
riscv-none-elf-gcc -march="$march" -mabi=ilp32 "$opt" -ffreestanding -fdata-sections -ffunction-sections -mstrict-align \
  -nostdlib -Wl,--gc-sections,--defsym,__neorv32_rom_size=256k,--defsym,__neorv32_ram_size=64k \
  -T "$lab/../sw/common/neorv32.ld" -I "$lab" "$lab/start.S" "$lab/runtime.c" "$@" -lgcc -o "$elf"
riscv-none-elf-size -A "$elf" > "$out/sections.txt"
riscv-none-elf-objdump -d "$elf" > "$out/firmware.asm"
riscv-none-elf-objcopy -O binary "$elf" "$out/firmware.bin"
od -An -v -tx4 -w4 "$out/firmware.bin" | tr -d ' ' > "$out/firmware.hex"
sha256sum "$out/firmware.bin"
