#!/bin/zsh
# Use a previously captured synthetic interaction trace. Regenerate with Tests/InteractionTrace.command.
set -eu
setopt pipefail
cd "${0:A:h:h}"
mkdir -p .build/interaction Preview
test -s .build/interaction/current.json || ./Tests/InteractionTrace.command current
swiftc -swift-version 5 -O Sources/Tiger.swift Sources/PetRenderer.swift Tests/DragPlayback.swift -o .build/interaction/playback
movie=".build/interaction/drag-preview.mp4"
.build/interaction/playback | ffmpeg -loglevel error -y -f rawvideo -pix_fmt rgba -framerate 60 -video_size 1140x1116 -i pipe:0 -vf format=yuv420p -c:v libx264 -crf 14 -movflags +faststart "$movie"
test "$(ffprobe -v error -select_streams v:0 -show_entries stream=nb_frames -of default=nw=1:nk=1 "$movie")" = 543
ffprobe -v error -select_streams v:0 -show_entries stream=width,height,duration,nb_frames,r_frame_rate -of default=nw=1 "$movie"
mv -f "$movie" 'Preview/爪印伙伴-连续拖动.mp4'
