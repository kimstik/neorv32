#!/usr/bin/env bash
# Build once per workflow. All CPU revisions consume the same binaries.
set -euo pipefail
fetch() {
  git init -q "$1"
  git -C "$1" fetch -q --depth=1 --no-tags "https://github.com/$2.git" "$3"
  git -C "$1" checkout -q --detach FETCH_HEAD
  test "$(git -C "$1" rev-parse HEAD)" = "$3"
}
fetch sw/example/coremark/coremark eembc/coremark "$(git rev-parse HEAD:sw/example/coremark/coremark)"
fetch dhry riscv-software-src/riscv-tests "$(bash research/dhrystone/build.sh --revision)"
fetch embench embench/embench-iot "$(bash research/embench/build.sh --revision)"
isa=rv32imc_zicsr_zifencei
for app in vectors packed; do
  flags=()
  if [[ $app == packed ]]; then flags=(-DZCMP_PACKED); fi
  bash research/build.sh "images/$app" "$isa" -Os "${flags[@]}" research/vectors/{main.c,execute.S}
done
for opt in Os O3; do
  for sw in 0 1; do
    march=$isa
    if [[ $sw == 1 ]]; then march+=_zcmp; fi
    dest=images/$opt/$sw
    bash research/build.sh "$dest/micro" "$march" "-$opt" research/micro.S
    bash research/coremark/build.sh . "$dest/coremark" "$march" "-$opt"
    bash research/dhrystone/build.sh dhry "$dest/dhrystone" "$march" "-$opt"
    for app in $(bash research/embench/build.sh --list); do
      bash research/embench/build.sh embench "$dest/$app" "$march" "-$opt" "$app"
    done
  done
done
cp sw/example/coremark/coremark/LICENSE* images/
cp embench/COPYING images/
sha256sum images/*/*/*/firmware.hex images/*/firmware.hex > images/SHA256SUMS
