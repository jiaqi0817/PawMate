#!/bin/zsh
set -eu
setopt pipefail
cd "${0:A:h:h}"
mkdir -p .build/roll Preview
swiftc -swift-version 5 -O Sources/Tiger.swift Sources/PetRenderer.swift Tests/RollProof.swift -o .build/roll/test
.build/roll/test --dog
.build/roll/test
.build/roll/test --video | ffmpeg -loglevel error -y -f rawvideo -pix_fmt rgba -framerate 60 -video_size 1152x536 -i pipe:0 -vf format=yuv420p -c:v libx264 -crf 14 -movflags +faststart "Preview/爪印伙伴-侧滚与慢放.mp4"
ffprobe -v error -select_streams v:0 -show_entries stream=width,height,duration,nb_frames,r_frame_rate -of default=nw=1 "Preview/爪印伙伴-侧滚与慢放.mp4"
