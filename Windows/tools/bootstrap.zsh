#!/bin/zsh
# Apple Silicon build tools, project-local only. Optional Wine test runner.
set -euo pipefail
cd "${0:A:h}/.."
mkdir -p .build
cd .build
obtain() {
  local file="$1" sha="$2" url="$3"
  if [[ ! -s "$file" ]]; then
    curl --fail --silent --show-error --location --retry 2 --max-time 300 "$url" -o "$file.part"
    mv "$file.part" "$file"
  fi
  echo "$sha  $file"|shasum -a 256 -c -
}
if [[ ! -x llvm/bin/x86_64-w64-mingw32-clang++ ]]; then
 obtain toolchain.tar.xz b4351e7d29b9b0a706802a29e9006b0c617e06608d8d781d521d463c783bf46c https://github.com/mstorsjo/llvm-mingw/releases/download/20261215/llvm-mingw-20261215-ucrt-macos-universal.tar.xz
 mkdir -p llvm;tar -xJf toolchain.tar.xz --strip-components 1 -C llvm
fi
if [[ ! -x nsis/bin/makensis ]]; then
 nsissum=fb902fdc6f21f2d0dee4f78d6a1350263901624217ed2ae591b94d107e665a38
 curl -fsSL --retry 2 --max-time 60 -H 'Authorization: Bearer QQ==' "https://ghcr.io/v2/homebrew/core/makensis/blobs/sha256:$nsissum" -o nsis.tar.gz
 echo "$nsissum  nsis.tar.gz"|shasum -a 256 -c -
 mkdir -p nsis;tar -xf nsis.tar.gz --strip-components 2 -C nsis
fi
if [[ "${1:-}" == '--with-wine' && ! -d 'wine/Wine Stable.app' ]]; then
 obtain wine.tar.xz b50dc50ec7f41d58b115a6b685d4d1315ba3c797bd3aa0f49213f2703cb82388 https://github.com/Gcenx/macOS_Wine_builds/releases/download/11.0_1/wine-stable-11.0_1-macos-x64.tar.xz
 mkdir -p wine;tar -xJf wine.tar.xz -C wine
fi
cd ..
if [[ ! -e .build/libwebp-1.6.0/src/.libs/libwebpdecoder.a ]];then zsh tools/webp.zsh; fi
