#!/usr/bin/env bash
set -euo pipefail
curl -fsSL --retry 3 https://github.com/nickg/nvc/releases/download/r1.23.1/nvc_1.23.1-1_amd64_ubuntu-24.04.deb -o nvc.deb
echo '836b86c93d7ac0fa6d6313b651c0409476f04f59718fb270515e6bc6232477cd  nvc.deb' | sha256sum -c -
sudo dpkg -i nvc.deb
nvc --version
