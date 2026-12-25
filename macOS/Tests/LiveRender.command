#!/bin/zsh
# Exercise the GPU path using an unattached layer and private test textures.
# Concatenate the harness with the renderer only inside .build, preserving
# private access and keeping test readbacks outside the shipping source.
set -eu
cd "${0:A:h:h}"
dir=.build/review/live
mkdir -p "$dir"
cat Sources/PetRenderer.swift Tests/LiveRender.swift > "$dir/GPU.swift"
swiftc -swift-version 5 -O Sources/Tiger.swift "$dir/GPU.swift" -o "$dir/check"
"$dir/check"
