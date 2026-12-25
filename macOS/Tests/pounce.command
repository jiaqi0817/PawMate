#!/bin/zsh
set -eu
setopt pipefail
cd "${0:A:h:h}"
work=.build/pounce
mkdir -p "$work" Preview
swiftc -swift-version 5 -O Sources/Tiger.swift Sources/PetRenderer.swift Tests/PounceProof.swift -o "$work/pounce"
"$work/pounce" --sheet
mv -f "$work/frames.png" "Preview/爪印伙伴-双爪扑拍分帧.png"
[[ "${1:-}" == "--sheet" ]] && exit 0
"$work/pounce" | ffmpeg -nostdin -loglevel error -y -f rawvideo -pix_fmt rgba -framerate 60 -video_size 1280x540 -i pipe:0 -an -vf format=yuv420p -c:v libx264 -crf 14 -preset fast -threads 3 -movflags +faststart "$work/playback.mp4"
test "$(ffprobe -v error -select_streams v:0 -show_entries stream=nb_frames -of default=nw=1:nk=1 "$work/playback.mp4")" = 288
ffprobe -v error -select_streams v:0 -show_entries stream=width,height,duration,nb_frames,r_frame_rate -of default=nw=1 "$work/playback.mp4"
mv -f "$work/playback.mp4" "Preview/爪印伙伴-双爪扑拍与慢放.mp4"
