#!/bin/zsh
set -eu
setopt pipefail
cd "${0:A:h:h}"
work=.build/smooth/nap
mkdir -p "$work" Preview
swiftc -O -swift-version 5 Sources/Tiger.swift Sources/PetRenderer.swift Sources/Steering.swift Tests/SleepProof.swift -o "$work/nap"
"$work/nap" | ffmpeg -loglevel error -y -f rawvideo -pix_fmt rgba -framerate 60 -video_size 1080x510 -i pipe:0 -vf format=yuv420p -c:v libx264 -crf 14 -preset fast -movflags +faststart "$work/preview.mp4"
test "$(ffprobe -v error -select_streams v:0 -show_entries stream=nb_frames -of default=nw=1:nk=1 "$work/preview.mp4")" = 480
ffprobe -v error -select_streams v:0 -show_entries stream=width,height,duration,nb_frames,r_frame_rate -of default=nw=1 "$work/preview.mp4"
mv -f "$work/preview.mp4" 'Preview/爪印伙伴-入睡与醒来.mp4'
