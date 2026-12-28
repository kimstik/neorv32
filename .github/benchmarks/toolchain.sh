#!/usr/bin/env bash
set -euo pipefail
version=15.2.0-1
name=xpack-riscv-none-elf-gcc-$version
archive=$RUNNER_TEMP/gcc.tar.gz
curl --retry 3 -fsSL "https://github.com/xpack-dev-tools/riscv-none-elf-gcc-xpack/releases/download/v$version/$name-linux-x64.tar.gz" -o "$archive"
echo "aaaa8060c914851a3e5ee1ba82cc3d6f80972f90638a05c6e823a37557a33758  $archive" | sha256sum -c -
tar xzf "$archive" -C "$RUNNER_TEMP"
echo "$RUNNER_TEMP/$name/bin" >> "$GITHUB_PATH"
