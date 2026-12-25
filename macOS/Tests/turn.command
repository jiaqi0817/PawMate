#!/bin/zsh
set -eu
setopt pipefail
cd "${0:A:h:h}"
swiftc -swift-version 5 -O Sources/Tiger.swift Sources/PetRenderer.swift Tests/TurnProof.swift -o .build/turn/compare
.build/turn/compare | ffmpeg -v error -y -f rawvideo -pix_fmt rgba -framerate 60 -video_size 1152x664 -i pipe:0 -vf format=yuv420p -c:v libx264 -crf 15 -movflags +faststart 'Preview/爪印伙伴-转身前后对照.mp4'
ffprobe -v error -select_streams v:0 -show_entries stream=width,height,duration,nb_frames,r_frame_rate -of default=nw=1 'Preview/爪印伙伴-转身前后对照.mp4'
