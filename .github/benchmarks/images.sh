#!/usr/bin/env bash
set -euo pipefail
bench=$(dirname "$0")
fetch() {
  git init -q "$1"
  git -C "$1" fetch -q --depth=1 --no-tags "https://github.com/$2.git" "$3"
  git -C "$1" checkout -q --detach FETCH_HEAD
  test "$(git -C "$1" rev-parse HEAD)" = "$3"
}
while read -r app opt sw; do
  dest=images/$opt/$sw/$app
  isa=rv32imc_zicsr_zifencei
  if [[ $sw == 1 ]]; then isa+=_zcmp; fi
  case $app in
    micro) bash "$bench/build.sh" "$dest" "$isa" "-$opt" "$bench/micro.S" ;;
    cache) bash "$bench/build.sh" "$dest" "$isa" "-$opt" "$bench/micro.S" "$bench/cache/repeat.S" -Wl,--wrap=main ;;
    coremark)
      [[ -d coremark ]] || fetch coremark eembc/coremark "$(git rev-parse HEAD:sw/example/coremark/coremark)"
      bash "$bench/coremark/build.sh" coremark "$dest" "$isa" "-$opt"
      cp coremark/LICENSE* images/ ;;
    dhrystone)
      [[ -d dhry ]] || fetch dhry riscv-software-src/riscv-tests "$(bash "$bench/dhrystone/build.sh" --revision)"
      bash "$bench/dhrystone/build.sh" dhry "$dest" "$isa" "-$opt" ;;
    *)
      [[ -d embench-iot ]] || fetch embench-iot embench/embench-iot "$(bash "$bench/embench/build.sh" --revision)"
      bash "$bench/embench/build.sh" embench-iot "$dest" "$isa" "-$opt" "$app"
      cp embench-iot/COPYING images/ ;;
  esac
done < firmware.txt
sha256sum images/*/*/*/firmware.{hex,bin} > images/SHA256SUMS
