#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
work="$PWD/.build/partner-switch"
mkdir -p "$work/Assets"
cp Assets/{Companions,Pets}.metal "$work/Assets/"
# Test-only visibility across the two classes in this single file.
sed 's/    private /    fileprivate /g' Sources/Control.swift Sources/PartnerGallery.swift > "$work/Check.swift"
cat Tests/PartnerSwitch.swift >> "$work/Check.swift"
swiftc -swift-version 5 -O Sources/{Tiger,PetRenderer,PartnerSelection}.swift "$work/Check.swift" -o "$work/check"
(cd "$work" && ./check)
