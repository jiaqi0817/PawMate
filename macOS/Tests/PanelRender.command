#!/bin/zsh
# Verify the live NSView integration without ordering a panel on screen.
set -eu
cd "${0:A:h:h}"
dir=.build/review/live
mkdir -p "$dir"
{
echo 'import Cocoa'
sed -n '/^private final class TigerPanel:/,/^\/\/\/ Positions use AppKit/p' Sources/main.swift
cat <<'SWIFT'
private extension CompanionView {
    func check() {
        precondition(showingLive && layer != nil && isFlipped && !isOpaque)
        guard let target=layer?.sublayers?.compactMap({$0 as? CAMetalLayer}).first else {
            fatalError("Missing live surface")
        }
        precondition(target.frame==bounds && target.isOpaque==false)
        precondition(target.drawableSize.width == ceil(bounds.width*(window?.backingScaleFactor ?? 2)))
    }
}
private let app=NSApplication.shared
private let panel=TigerPanel(contentRect:CGRect(x:0,y:0,width:105,height:105),styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
private let companion=CompanionView()
panel.isOpaque=false
panel.ignoresMouseEvents=true
companion.wantsLayer=true
panel.contentView=companion
for size in [105,58,36,104] {
    panel.setContentSize(CGSize(width:size,height:size))
    for i in 0..<20 {
        let f = CGFloat(i)/19
        companion.pose=TigerPose(angle:0.5,time:f,sleep:f,sleepTime:f)
        companion.check()
        CATransaction.flush()
        RunLoop.main.run(until:Date(timeIntervalSinceNow:1.0/120))
        precondition(!panel.isVisible)
    }
}
print("Hidden NSPanel: live Metal surface attached, 4 sizes and sleep path passed")
SWIFT
} > "$dir/main.swift"
swiftc -swift-version 5 Sources/Tiger.swift Sources/PetRenderer.swift "$dir/main.swift" -o "$dir/panel"
"$dir/panel"
