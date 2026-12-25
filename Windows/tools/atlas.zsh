#!/bin/zsh
set -euo pipefail
cd "${0:A:h}/.."
root="$PWD"
m="$root/../../形象优化/爪印伙伴-0.18.0"
mkdir -p assets/atlas .build/art
swiftc -O -swift-version 5 "$m"/Sources/{Tiger,PetRenderer,Steering,ScrollRoll}.swift tools/Atlas.swift -o .build/art/frames
for id in {0..13};do
 (cd "$m";"$root/.build/art/frames" "$id") | ffmpeg -nostdin -v error -y -f rawvideo -pix_fmt rgba -video_size 2560x2560 -i - -frames:v 1 -c:v libwebp -pix_fmt bgra -compression_level 4 -quality 85 "assets/atlas/$id.webp"
 echo "rendered $id"
done
