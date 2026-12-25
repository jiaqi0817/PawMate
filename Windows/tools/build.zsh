#!/bin/zsh
set -euo pipefail
cd "${0:A:h}/.."
export PATH="$PWD/.build/llvm/bin:$PATH"
webp=".build/libwebp-1.6.0/src"
test -s "$webp/.libs/libwebpdecoder.a" || zsh tools/webp.zsh
mkdir -p .build/obj .build/stage/assets
flags=(-std=c++17 -DUNICODE -D_UNICODE -DNOMINMAX -D_WIN32_WINNT=0x0A00 -I"$webp" -O2 -Wall -Wextra -ffunction-sections -fdata-sections -fstack-protector-strong)
target=x86_64-w64-mingw32
"${target}-windres" -c 65001 -I. -i src/app.rc -O coff -o .build/obj/rc.o
objs=(.build/obj/rc.o)
pids=()
for n in main render gpu motion ui; do
 obj=".build/obj/$n.o"
 objs+=("$obj")
 "${target}-clang++" "${flags[@]}" -c "src/$n.cpp" -o "$obj" &
 pids+=($!)
done
for p in $pids;do wait "$p";done
"${target}-clang++" -municode -mwindows -static -Wl,--gc-sections,--dynamicbase,--nxcompat,--high-entropy-va,--no-insert-timestamp -s -o .build/stage/PawMate.exe $objs "$webp/.libs/libwebpdecoder.a" -lopengl32 -lshcore -lshell32 -lole32 -lcomctl32 -lgdiplus -lgdi32 -luuid -luser32 -ladvapi32 -lwinmm -ldwmapi
cp -R assets/{pets,atlas,libwebp.txt,paw.wav,mew.wav} .build/stage/assets/
cp .build/llvm/LICENSE.TXT .build/stage/assets/llvm.txt
file .build/stage/PawMate.exe
llvm-readobj --coff-imports .build/stage/PawMate.exe|grep '  Name:'|sort
