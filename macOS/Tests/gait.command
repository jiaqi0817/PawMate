#!/bin/zsh
set -eu
setopt pipefail
cd "${0:A:h:h}"
mkdir -p .build Preview
swiftc -swift-version 5 -O Sources/Tiger.swift Sources/PetRenderer.swift Tests/Gait.swift -o .build/gait
.build/gait | ffmpeg -loglevel error -y -f rawvideo -pix_fmt rgba -framerate 60 -video_size 1248x552 -i pipe:0 -vf format=yuv420p -c:v libx264 -crf 14 -movflags +faststart "Preview/爪印伙伴-跑姿四倍慢放.mp4"
