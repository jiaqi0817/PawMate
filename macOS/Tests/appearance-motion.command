#!/bin/zsh
# Two independent shader processes receive identical pose inputs, 60 fps.
set -euo pipefail
cd "${0:A:h:h}"
work="$PWD/.build/appearance-motion"
mkdir -p "$work"/{old,current}/Assets Preview
cp Tests/Reference/Pets-0.15.0.metal "$work/old/Assets/Pets.metal"
cp Assets/Pets.metal "$work/current/Assets/Pets.metal"
swiftc -swift-version 5 -O -D APPEARANCE_MOVIE Sources/Tiger.swift Sources/PetRenderer.swift Tests/AppearanceProof.swift Tests/AppearanceMotion.swift -o "$work/proof"
for side in old current; do
    ( cd "$work/$side" && "$work/proof" "$side" ) | ffmpeg -nostdin -y -v error -f rawvideo -pix_fmt rgba -framerate 60 -video_size 640x960 -i pipe:0 -an -c:v libx264rgb -threads 3 -preset ultrafast -crf 0 "$work/$side.mkv"
done
ffmpeg -nostdin -v error -y -i "$work/old.mkv" -i "$work/current.mkv" -filter_complex '[0:v][1:v]hstack,format=yuv420p' -c:v libx264 -threads 3 -preset fast -crf 14 -movflags +faststart "$work/comparison.mp4"
test "$(ffprobe -v error -select_streams v:0 -show_entries stream=nb_frames -of default=nw=1:nk=1 "$work/comparison.mp4")" = 480
mv "$work/comparison.mp4" "Preview/形象动态对照.mp4"
rm -f "$work/old.mkv" "$work/current.mkv"
