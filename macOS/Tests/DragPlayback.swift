import Cocoa
import CoreText
import UniformTypeIdentifiers

/// An offscreen replay of Tests/InteractionTrace.command. No system events are posted.
@main
struct DragPlayback {
    struct Sample: Decodable {
        let scene: String
        let frame, hz: Int
        let mouse, center: CGPoint
        let angle, speed, phase, time, hit, assist, roll, tuck, sleep: CGFloat
        let dragging, down: Bool
        let paw: Int
        let tailPace, tailYaw, cycleLength, headLead, steer, pivot: CGFloat

        var pose: TigerPose {
            TigerPose(angle: angle, speed: speed, phase: phase, time: time,
                      hit: hit, dragging: dragging, roll: roll, sleep: sleep, paw: paw,
                      tailPace: tailPace, tailYaw: tailYaw, tuck: tuck, assist: assist,
                      cycleLength: cycleLength, headLead: headLead, steer: steer, pivot: pivot)
        }
    }

    static func main() throws {
        // Set up AppKit only for the native folder and arrow art. No windows.
        _ = NSApplication.shared
        let source = URL(fileURLWithPath: ".build/interaction/current.json")
        let rows = try JSONDecoder().decode([Sample].self, from: Data(contentsOf: source))
        let groups = [("tiny", "轻轻回挪"), ("swap", "换边"), ("drop", "松爪再走")]
        let scale: CGFloat = 3, width: CGFloat = 380, rowHeight: CGFloat = 169, header: CGFloat = 34
        let w = Int(width * scale), h = Int((header + 2 * rowHeight) * scale)
        let iconSize: CGFloat = 64, petSize: CGFloat = 105
        let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                          space: CGColorSpace(name: CGColorSpace.sRGB)!,
                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue)!
        c.translateBy(x: 0, y: CGFloat(h))
        c.scaleBy(x: scale, y: -scale)
        c.interpolationQuality = .high
        func bitmap(_ img: NSImage, size: CGSize) -> CGImage {
            var rect = CGRect(x: 0, y: 0, width: size.width * scale, height: size.height * scale)
            return img.cgImage(forProposedRect: &rect, context: nil, hints: nil)!
        }
        let folder = bitmap(NSWorkspace.shared.icon(for: .folder), size: CGSize(width: iconSize, height: iconSize))
        let arrow = NSCursor.arrow
        let pointer = bitmap(arrow.image, size: arrow.image.size)
        let offset = arrow.hotSpot, pointerSize = arrow.image.size
        func paint(_ image: CGImage, _ rect: CGRect) {
            c.saveGState()
            c.translateBy(x: rect.minX, y: rect.maxY)
            c.scaleBy(x: 1, y: -1)
            c.draw(image, in: CGRect(origin: .zero, size: rect.size))
            c.restoreGState()
        }
        func rgb(_ hex: Int) -> CGColor {
            CGColor(srgbRed: CGFloat(hex >> 16) / 255, green: CGFloat(hex >> 8 & 255) / 255,
                    blue: CGFloat(hex & 255) / 255, alpha: 1)
        }
        let active = rgb(0x27293c), inactive = rgb(0x737888), accent = rgb(0x7071ea)
        func topBar(_ selected: Int, _ progress: CGFloat) {
            c.setFillColor(rgb(0xffffff))
            c.fill(CGRect(x: 0, y: 0, width: width, height: header))
            let column = width / CGFloat(groups.count)
            for (index, stage) in groups.enumerated() {
                let on = index == selected
                let text = NSAttributedString(string: stage.1, attributes: [
                    .font: NSFont.systemFont(ofSize: 11, weight: on ? .semibold : .regular),
                    .foregroundColor: NSColor(cgColor: on ? active : inactive)!
                ])
                let line = CTLineCreateWithAttributedString(text)
                let ink = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
                c.saveGState()
                c.translateBy(x: column * (CGFloat(index) + 0.5) - ink.midX, y: header * 0.5 + ink.midY)
                c.scaleBy(x: 1, y: -1)
                c.textMatrix = .identity
                c.textPosition = .zero
                CTLineDraw(line, c)
                c.restoreGState()
                let track = CGRect(x: column * CGFloat(index) + 0.8, y: header - 1.2, width: column - 1.6, height: 1.2)
                c.setFillColor(rgb(0xe6e7f0))
                c.fill(track)
                c.setFillColor(accent)
                let fraction: CGFloat = on ? progress : (index < selected ? 1 : 0)
                c.fill(CGRect(x: track.minX, y: track.minY, width: fraction * track.width, height: track.height))
            }
        }
        let fills = [rgb(0xf2f5fb), rgb(0xfff7ea)]
        for (group, stage) in groups.enumerated() {
            let frames = rows.filter { $0.scene == stage.0 && $0.hz == 60 }
            precondition(frames.map { $0.frame } == Array(0...180))
            var iconPoint = frames[0].mouse
            for frame in frames {
                // The last held position stays fixed after button-up even as the mouse leaves.
                if frame.down { iconPoint = frame.mouse }
                autoreleasepool {
                    topBar(group, CGFloat(frame.frame + 1) / CGFloat(frames.count))
                    for lane in 0...1 {
                        let top = header + CGFloat(lane) * rowHeight
                        let bounds = CGRect(x: 0, y: top, width: width, height: rowHeight)
                        c.setFillColor(fills[lane])
                        c.fill(bounds)
                        func map(_ pt: CGPoint) -> CGPoint {
                            CGPoint(x: width * 0.5 + (pt.x - 870), y: top + 123 - (pt.y - 540))
                        }
                        let m = map(frame.mouse), p = map(frame.center), icon = map(iconPoint)
                        let iconRect = CGRect(x: icon.x - iconSize / 2, y: icon.y - iconSize / 2, width: iconSize, height: iconSize)
                        let actor = CGRect(x: p.x - petSize / 2, y: p.y - petSize / 2, width: petSize, height: petSize)
                        let cursor = CGRect(origin: CGPoint(x: m.x - offset.x, y: m.y - offset.y), size: pointerSize)
                        precondition(bounds.contains(actor) && bounds.contains(iconRect) && bounds.contains(cursor))
                        paint(folder, iconRect)
                        isDog = lane == 1
                        tigerTone = 0
                        precondition(drawPet3D(c, in: actor, pose: frame.pose))
                        paint(pointer, cursor)
                    }
                    c.flush()
                    FileHandle.standardOutput.write(Data(bytesNoCopy: c.data!, count: w * h * 4, deallocator: .none))
                }
            }
            if stage.0 == "drop" {
                precondition(iconPoint == CGPoint(x: 960, y: 540) && frames.last!.mouse.x > iconPoint.x)
            }
        }
    }
}
