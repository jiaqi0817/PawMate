#!/bin/zsh
# Requires the two sibling reference projects. All captures and checks run
# in private processes without starting the app or touching preferences.
set -euo pipefail
cd "${0:A:h:h}"
root="$PWD"
work="$root/.build/partnerrender"
mkdir -p "$work"/{tmp,cache,refs}
export CLANG_MODULE_CACHE_PATH="$work/cache"
function render_partners_check {
    local label="$1" src="$2" target="$work/$1"
    local -a flags
    flags=()
    if [[ "$label" != current ]]; then flags=(-D REFERENCE); fi
    mkdir -p "$target"/{Sources,Assets}
    cp "$src"/Sources/{Tiger,PetRenderer}.swift "$target/Sources"
    cp "$src/Assets/Pets.metal" "$target/Assets"
    if [[ "$label" == current ]]; then
        cp "$src/Assets/Companions.metal" "$target/Assets"
    fi
    cp Tests/PartnerRender.swift "$target/"
    TMPDIR=.build/partnerrender/tmp/ swiftc -swift-version 5 -O -module-cache-path "$work/cache" \
        "${flags[@]}" "$target"/Sources/{Tiger,PetRenderer}.swift "$target/PartnerRender.swift" -o "$target/check"
    (cd "$target"; shasum -a 256 Sources/*.swift Assets/*.metal PartnerRender.swift > inputs.sha256; ./check "$work/refs" "$label")
    for file in "$target"/{Sources/*.swift,Assets/*.metal}; do
        cmp "$file" "$src/${file#$target/}"
    done
    cmp "$target/PartnerRender.swift" Tests/PartnerRender.swift
}
render_partners_check research "$root/../新伙伴研究-第一组"
render_partners_check classic "$root/../爪印伙伴-0.16.0"
render_partners_check current "$root"
echo "Report $work/current/comparisons.tsv"
