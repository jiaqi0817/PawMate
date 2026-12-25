import Cocoa
import ImageIO
import UniformTypeIdentifiers

/// Simulate the Finder drag stack offscreen. Both rows use the same live Metal
/// pose, hotspot, and native 64 pt folder icon, with no file or mouse access.
@main
struct DragProof {
    static func main() throws {
        _ = NSApplication.shared
        let extra = CommandLine.arguments.count > 1 ? CGFloat(Double(CommandLine.arguments[1]) ?? .nan) : FileDrag.Edges.desktop(icon: 64).left
        precondition(extra.isFinite && (0...48).contains(extra), "Pass an inset in points from 0 to 48")
        let size: CGFloat = 105
        let iconSize: CGFloat = 64
        let scale: CGFloat = 3
        let width: CGFloat = 432
        let rowHeight: CGFloat = 120
        let context = CGContext(data: nil, width: Int(width * scale), height: Int(rowHeight * 2 * scale),
                                bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.translateBy(x: 0, y: rowHeight * 2 * scale)
        context.scaleBy(x: scale, y: -scale)
        context.interpolationQuality = .high

        func nativeImage(_ image: NSImage, at point: CGPoint, size: CGSize) {
            var resolution = CGRect(origin: .zero, size: CGSize(width: size.width * scale, height: size.height * scale))
            let cg = image.cgImage(forProposedRect: &resolution, context: nil, hints: nil)!
            context.saveGState()
            context.translateBy(x: point.x, y: point.y + size.height)
            context.scaleBy(x: 1, y: -1)
            context.draw(cg, in: CGRect(origin: .zero, size: size))
            context.restoreGState()
        }
        let folder = NSWorkspace.shared.icon(for: .folder)
        let arrow = NSCursor.arrow
        for row in 0...1 {
            let updated = row == 1
            let y = rowHeight * CGFloat(row)
            context.setFillColor(updated ? CGColor(srgbRed: 0.991, green: 0.963, blue: 0.918, alpha: 1)
                                         : CGColor(srgbRed: 0.943, green: 0.940, blue: 0.941, alpha: 1))
            context.fill(CGRect(x: 0, y: y, width: width, height: rowHeight))
            let gap = size * 0.445 + (updated ? extra : 0)
            for dog in [false, true] {
                isDog = dog
                tigerTone = 0
                let sign: CGFloat = dog ? -1 : 1
                let pointer = CGPoint(x: width * (dog ? 0.75 : 0.25) + sign * 42, y: y + 72)
                let actor = CGRect(x: pointer.x - sign * gap - size / 2, y: pointer.y - size * (0.24 + 0.5),
                                   width: size, height: size)
                let pose = TigerPose(angle: dog ? .pi : 0, speed: 0.45, phase: 0.12, time: 1,
                                     hit: 1, dragging: true, assist: 1)
                func icon() {
                    nativeImage(folder, at: CGPoint(x: pointer.x - iconSize / 2, y: pointer.y - iconSize / 2),
                                size: CGSize(width: iconSize, height: iconSize))
                }
                if updated { icon() }
                precondition(drawPet3D(context, in: actor, pose: pose), "Metal rendering failed")
                if !updated { icon() }
                nativeImage(arrow.image, at: CGPoint(x: pointer.x - arrow.hotSpot.x, y: pointer.y - arrow.hotSpot.y),
                            size: arrow.image.size)
            }
        }
        let path = URL(fileURLWithPath: "Preview/爪印伙伴-拖动前爪对照.png")
        let output = CGImageDestinationCreateWithURL(path as CFURL, UTType.png.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(output, context.makeImage()!, nil)
        precondition(CGImageDestinationFinalize(output))
        print("Metal drag comparison at 3×, extra clearance \(extra) pt")
    }
}
