#!/bin/zsh
set -eu
setopt pipefail
cd "${0:A:h:h}"
mkdir -p .build/walk Preview
swiftc -O -swift-version 5 Sources/Tiger.swift Sources/PetRenderer.swift Sources/Stride.swift Tests/PaceProof.swift -o .build/walk/pace
.build/walk/pace | ffmpeg -loglevel error -y -f rawvideo -pix_fmt rgba -framerate 60 -video_size 1280x544 -i pipe:0 -vf format=yuv420p -c:v libx264 -crf 15 -movflags +faststart 'Preview/爪印伙伴-慢走追跑与甩尾.mp4'
ffprobe -v error -select_streams v:0 -show_entries stream=width,height,duration,nb_frames,r_frame_rate -of default=nw=1 'Preview/爪印伙伴-慢走追跑与甩尾.mp4'
