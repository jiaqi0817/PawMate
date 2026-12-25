#!/bin/zsh
set -eu
setopt pipefail
cd "${0:A:h:h}"
mkdir -p .build/walk
stem=.build/walk/${1:-new}
runner=.build/walk/proof
swiftc -swift-version 5 -O Sources/PetRenderer.swift Sources/Tiger.swift Tests/WalkProof.swift -o "$runner"
"$runner" "$stem.png"
"$runner" --video | ffmpeg -nostdin -loglevel error -y -f rawvideo -pix_fmt rgba -framerate 60 -video_size 1280x536 -i pipe:0 -vf format=yuv420p -c:v libx264 -crf 14 -movflags +faststart "$stem.mp4"
ffprobe -v error -select_streams v:0 -show_entries stream=width,height,duration,nb_frames,r_frame_rate -of default=nw=1 "$stem.mp4"
printf '%s\n' "$stem.png" "$stem.mp4"
