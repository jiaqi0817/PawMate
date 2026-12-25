#!/bin/zsh
set -euo pipefail
cd "${0:A:h}/.."
export NSISDIR="$PWD/.build/nsis/share/nsis"
mkdir -p release
.build/nsis/bin/makensis -INPUTCHARSET UTF8 -V3 installer.nsi
