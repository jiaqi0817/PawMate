#!/bin/zsh
# Exercise the real gallery view and hidden callbacks without activating the app.
set -euo pipefail
cd "${0:A:h:h}"
work="$PWD/.build/galleryproof"
mkdir -p "$work"/{tmp,cache,Assets}
cp Assets/{Pets,Companions}.metal "$work/Assets/"
# Add the test extension here so test access never ships with the product.
cat Sources/PartnerGallery.swift Tests/GalleryProof.swift > "$work/Proof.swift"
TMPDIR=.build/galleryproof/tmp/ swiftc -swift-version 5 -O -module-cache-path "$work/cache" \
    Sources/Tiger.swift Sources/PetRenderer.swift "$work/Proof.swift" -o "$work/gallery-proof"
(cd "$work" && ./gallery-proof)
