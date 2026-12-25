#!/bin/zsh
# One process per library. PetRenderer caches the first shader it loads.
set -euo pipefail
cd "${0:A:h:h}"
work="$PWD/.build/appearance16"
mkdir -p "$work"/{old,current}/Assets "$work"/{cache,tmp} Preview
cp Tests/Reference/Pets-0.15.0.metal "$work/old/Assets/Pets.metal"
cp Assets/Pets.metal "$work/current/Assets/Pets.metal"
if cmp -s "$work/old/Assets/Pets.metal" "$work/current/Assets/Pets.metal"; then
    echo '两版着色器相同，本轮用于检查版式和角度。' >&2
fi
TMPDIR=.build/appearance16/tmp/ swiftc -swift-version 5 -O -module-cache-path "$work/cache" \
  Sources/Tiger.swift Sources/PetRenderer.swift Tests/AppearanceProof.swift -o "$work/proof"
( cd "$work/old"     && "$work/proof" reference "$work" )
( cd "$work/current" && "$work/proof" current   "$work" )
for name in 形象对照.png 八色预览.png; do
    mv -f "$work/$name" "Preview/$name"
    sips -g pixelWidth -g pixelHeight -g dpiWidth "Preview/$name"
done
