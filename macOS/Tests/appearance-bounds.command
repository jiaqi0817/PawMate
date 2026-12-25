#!/bin/zsh
set -eu
cd "${0:A:h:h}"
root="$PWD"
case "${1:-current}" in
  baseline) source="$root/Tests/Reference/Pets-0.15.0.metal"; label=baseline ;;
  current)  source="$root/Assets/Pets.metal"; label=current ;;
  *) print -u2 "Usage: $0 [baseline|current]"; exit 64 ;;
esac
work="$root/.build/appearance-bounds/$label"
mkdir -p "$work/Assets"
# The real renderer looks for Assets/Pets.metal under its working directory.
# Snapshot only the requested shader so a concurrent edit never mixes revisions.
cp "$source" "$work/Assets/Pets.metal"
swiftc -O -swift-version 5 Sources/Tiger.swift Sources/PetRenderer.swift Tests/AppearanceBounds.swift -o "$work/check"
cd "$work"
shasum -a 256 Assets/Pets.metal > shader.sha256
./check
