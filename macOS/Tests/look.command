#!/bin/zsh
# Render each Metal library in its own process so the singleton never caches the wrong shader.
set -eu
cd "${0:A:h:h}"
work="$PWD/.build/appearance"
mkdir -p "$work/old/Assets" "$work/new/Assets" Preview
cp .build/release07/Pets.metal "$work/old/Assets/Pets.metal"
cp Assets/Pets.metal "$work/new/Assets/Pets.metal"
if cmp -s "$work/old/Assets/Pets.metal" "$work/new/Assets/Pets.metal"; then
    echo 'The reference and current shaders are identical.' >&2
fi
swiftc -swift-version 5 -O Sources/Tiger.swift Sources/PetRenderer.swift Tests/LookProof.swift -o "$work/proof"
( cd "$work/old" && "$work/proof" reference "$work" )
( cd "$work/new" && "$work/proof" current "$work" )
for image in 爪印伙伴-新旧形象对照.png 爪印伙伴-八种毛色.png; do
    mv -f "$work/$image" "Preview/$image"
    sips -g pixelWidth -g pixelHeight -g dpiWidth "Preview/$image"
done
