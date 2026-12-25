#!/bin/zsh
# Offline regression using the release's Metal rig, the Mac shader runner and
# actual Windows x64 binaries in the local Wine test environment.
set -eu
set -o pipefail
cd "${0:A:h:h}"
root="$PWD"
work="$root/.build/gpu"
mkdir -p "$work"/{cgl,wgl}
python3 tools/gpu_shaders.py --check
python3 tests/gpu_reference.py
base=(-std=c++17 -O2 -Isrc -Wall -Wextra -fstack-protector-strong)
clang++ "$base[@]" -framework OpenGL src/gpu.cpp tests/gpu_compare.cpp -o "$work/compare"
"$work/compare" "$work/cgl"
python3 tests/gpu_diff.py --backend cgl
source tools/wine-env.zsh
export WINEPREFIX="${PAWMATE_TEST_PREFIX:-$WINEPREFIX}"
win="$root/.build/llvm/bin/x86_64-w64-mingw32-clang++"
for item in compare warmup; do
    "$win" "$base[@]" -DUNICODE -D_UNICODE -DNOMINMAX -D_WIN32_WINNT=0x0A00 -DPAWMATE_GPU_TRACE \
        src/gpu.cpp "tests/gpu_$item.cpp" -static -lopengl32 -lgdi32 -luser32 -o "$work/gpu-$item.exe"
done
(cd "$work"; wine ./gpu-compare.exe wgl)
python3 tests/gpu_diff.py --backend wgl
(cd "$work"; wine ./gpu-warmup.exe; wine ./gpu-warmup.exe)
