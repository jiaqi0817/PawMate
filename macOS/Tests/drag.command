#!/bin/zsh
# Optional argument: additional horizontal clearance in points at full contact.
set -eu
cd "${0:A:h:h}"
mkdir -p .build/drag Preview
swiftc -swift-version 5 -O Sources/FileDrag.swift Sources/Tiger.swift Sources/PetRenderer.swift Tests/DragProof.swift -o .build/drag/proof
.build/drag/proof "$@"
