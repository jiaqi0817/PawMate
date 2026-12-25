#!/bin/zsh
set -eu
cd "${0:A:h:h}"
app="${TIGER_BUNDLE:-爪印伙伴.app}"
mkdir -p .build/drag
swiftc -swift-version 5 Sources/FileDrag.swift Tests/FileDragTests.swift -o .build/drag/test
.build/drag/test
swiftc -O -swift-version 5 Sources/ScrollRoll.swift Tests/ScrollRollTests.swift -o .build/scroll-tests
.build/scroll-tests
swiftc -O -swift-version 5 Sources/Stride.swift Tests/StrideTests.swift -o .build/stride-tests
.build/stride-tests
swiftc -O -swift-version 5 Sources/Stride.swift Tests/TempoTests.swift -o .build/tempo-tests
.build/tempo-tests
./Tests/LiveRender.command
./Tests/TurnTrace.command newtrace
./Tests/TypingTrace.command
./Tests/PounceTrace.command
mkdir -p .build/pounce
swiftc -O -swift-version 5 Sources/Tiger.swift Sources/PetRenderer.swift Tests/PounceFrames.swift -o .build/pounce/check
.build/pounce/check
INTERACTION_VERIFY=1 ./Tests/InteractionTrace.command current > .build/interaction-check.log
tail -1 .build/interaction-check.log
./Tests/drag-playback.command
for pet in cat dog; do
    mkdir -p ".build/$pet"
    "$app/Contents/MacOS/PawMate" --exercise ".build/$pet" "--$pet"
done
file="Preview/爪印伙伴-三维动作演示.mp4"
ffmpeg -loglevel error -y -framerate 60 -i .build/cat/%04d.png -framerate 60 -i .build/dog/%04d.png -frames:v 480 -filter_complex "[0:v][1:v]vstack,format=yuv420p" -c:v libx264 -crf 15 -movflags +faststart "$file"
ffprobe -v error -select_streams v:0 -show_entries stream=width,height,duration,nb_frames,r_frame_rate -of default=nw=1 "$file"
cp .build/duo.png Preview/爪印伙伴-立体动作.png
swiftc -swift-version 5 -O Sources/PetRenderer.swift Sources/Tiger.swift Tests/Continuity.swift -o .build/continuity
.build/continuity > .build/continuity.log
grep -E '^(CAT|DOG|turn playback|run axis|running in time|roll|sleep entry)' .build/continuity.log
if grep -qE '(edge|clipped)=[1-9]' .build/continuity.log; then echo "Clipping detected"; exit 1; fi
