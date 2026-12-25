import AppKit

/// Distances in screen points from the grab location to the two visible edges.
/// Icon dimensions belong to Finder and are independent of the pet's scale.
struct FileDrag {
    struct Edges: Equatable {
        var left: CGFloat = 0
        var right: CGFloat = 0
        var lift: CGFloat = 0

        static func desktop(icon: CGFloat) -> Edges {
            let inset = max(0, min(128, icon) / 2 - 5)
            return Edges(left: inset, right: inset)
        }

        static func measured(_ rect: CGRect, cursor: CGPoint) -> Edges? {
            guard (14...340).contains(rect.width), (14...190).contains(rect.height),
                  rect.insetBy(dx: -9, dy: -9).contains(cursor) else { return nil }
            let pad = min(5, rect.width * 0.1)
            let left = max(0, min(96, cursor.x - rect.minX - pad))
            let right = max(0, min(96, rect.maxX - cursor.x - pad))
            let lift = max(-14, min(14, cursor.y - rect.midY))
            return Edges(left: left, right: right, lift: lift)
        }

        func adjustment(angle: CGFloat, assist: CGFloat) -> CGPoint {
            let x = cos(angle)
            let side = x >= 0 ? left : right
            // Move over the top of the icon while exchanging sides.
            return CGPoint(x: x * side * assist,
                           y: (lift + (1 - x*x) * min(34, max(left,right))) * assist)
        }
    }

    static let level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.draggingWindow)) + 10)
    private(set) var active = false
    private(set) var edges = Edges()
    private var attempts = 0
    private var nextProbe = 0.0

    mutating func begin(finder: Bool, iconSize: CGFloat) {
        active = true
        edges = finder ? Edges.desktop(icon: iconSize) : Edges()
        attempts = 0
        nextProbe = 0
    }

    mutating func end() {
        // Retain the distances while the paws ease back to rest.
        active = false
    }

    mutating func update(dragging: Bool, mouse: CGPoint, now: Double) {
        guard dragging else { end(); return }
        if !active {
            let finder = NSWorkspace.shared.frontmostApplication?.bundleIdentifier == "com.apple.finder"
            var size: CGFloat = 64
            if finder {
                let prefs = UserDefaults.standard.persistentDomain(forName: "com.apple.finder")
                let desktop = prefs?["DesktopViewSettings"] as? [String:Any]
                let icons = desktop?["IconViewSettings"] as? [String:Any]
                if let n = icons?["iconSize"] as? NSNumber { size = CGFloat(n.doubleValue) }
            }
            begin(finder: finder, iconSize: size)
        }
        // The drag image sometimes appears a few display ticks after mouseDown.
        // Only geometry at the system drag level is used. No file, pasteboard
        // data, accessibility permission or screen recording is needed.
        guard attempts < 3, now >= nextProbe else { return }
        attempts += 1
        nextProbe = now + 0.045
        let cursor = CGPoint(x: mouse.x, y: (NSScreen.screens.first?.frame.maxY ?? 0) - mouse.y)
        let layer = Int(CGWindowLevelForKey(.draggingWindow))
        let info = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String:Any]] ?? []
        for window in info {
            guard let level = window[kCGWindowLayer as String] as? Int, level == layer,
                  let bounds = window[kCGWindowBounds as String] as? [String:Any],
                  let rect = CGRect(dictionaryRepresentation: bounds as CFDictionary),
                  let measured = Edges.measured(rect, cursor: cursor) else { continue }
            edges = measured
            attempts = 3
            break
        }
    }
}
