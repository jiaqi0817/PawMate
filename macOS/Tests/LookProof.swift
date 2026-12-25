import Cocoa
import CoreText
import ImageIO
import UniformTypeIdentifiers

/// Each invocation resolves Assets/Pets.metal once, inside its own working directory.
/// The two passes share only transparent reference poses, never model state.
@main
struct LookProof {
    private static let viewport: CGFloat = 252
    private static let angle: CGFloat = 0.88
    private static let scale: CGFloat = 2    // Retina samples per logical point.
    private static let ink = 0x272739
    private static let muted = 0x626475

    static func main() throws {
        _ = NSApplication.shared
        let folder = URL(fileURLWithPath: CommandLine.arguments[2], isDirectory: true)
        let references = ["cat", "dog"].map { folder.appendingPathComponent("original-\($0).png") }
        if CommandLine.arguments[1] == "reference" {
            for i in 0...1 {
                let transparent = surface(viewport, viewport)
                draw(transparent, dog: i == 1, x: viewport/2, y: viewport/2, side: viewport)
                try write(transparent, to: references[i])
            }
            return
        }
        let old = references.map {
            CGImageSourceCreateImageAtIndex(CGImageSourceCreateWithURL($0 as CFURL, nil)!, 0, nil)!
        }
        try comparison(old, at: folder.appendingPathComponent("爪印伙伴-新旧形象对照.png"))
        try palette(at: folder.appendingPathComponent("爪印伙伴-八种毛色.png"))
    }

    private static func surface(_ w: CGFloat, _ h: CGFloat) -> CGContext {
        let c = CGContext(data: nil, width: Int(w*scale), height: Int(h*scale), bitsPerComponent: 8, bytesPerRow: 0,
                          space: CGColorSpace(name: CGColorSpace.sRGB)!,
                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue)!
        c.translateBy(x: 0, y: h*scale)
        c.scaleBy(x: scale, y: -scale)
        c.clear(CGRect(x: 0, y: 0, width: w, height: h))
        return c
    }

    private static func write(_ c: CGContext, to url: URL) throws {
        let bytes = NSMutableData()
        let output = CGImageDestinationCreateWithData(bytes, UTType.png.identifier as CFString, 1, nil)!
        let props = [kCGImagePropertyDPIWidth: scale*72, kCGImagePropertyDPIHeight: scale*72] as CFDictionary
        CGImageDestinationAddImage(output, c.makeImage()!, props)
        precondition(CGImageDestinationFinalize(output))
        try bytes.write(to: url, options: .atomic)
    }

    private static func rgb(_ hex: Int) -> CGColor {
        CGColor(srgbRed: CGFloat(hex >> 16)/255, green: CGFloat(hex >> 8 & 255)/255, blue: CGFloat(hex & 255)/255, alpha: 1)
    }

    private static func text(_ c: CGContext, _ title: String, at x: CGFloat, _ y: CGFloat,
                             color: Int = ink, weight: NSFont.Weight = .semibold, size: CGFloat = 15) {
        let string = NSAttributedString(string: title, attributes: [
            .font: NSFont.systemFont(ofSize: size, weight: weight),
            .foregroundColor: NSColor(cgColor: rgb(color))!, .kern: 0.45
        ])
        let line = CTLineCreateWithAttributedString(string)
        let b = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
        c.saveGState()
        c.translateBy(x: x - b.midX, y: y + b.midY)
        c.scaleBy(x: 1, y: -1)
        c.textMatrix = .identity
        c.textPosition = .zero
        CTLineDraw(line, c)
        c.restoreGState()
    }

    private static func draw(_ c: CGContext, dog: Bool, tone: Int = 0, x: CGFloat, y: CGFloat,
                             side: CGFloat, yaw: CGFloat = angle) {
        isDog = dog
        tigerTone = tone
        let p = TigerPose(angle: yaw, speed: 0, phase: 0.12, time: 1.08)
        let frame = CGRect(x: x - side/2, y: y - side/2, width: side, height: side)
        precondition(drawPet3D(c, in: frame, pose: p), "Metal rendering failed")
    }

    private static func comparison(_ old: [CGImage], at url: URL) throws {
        let width: CGFloat = 1056, band: CGFloat = 220, header: CGFloat = 53
        let c = surface(width, header + 2 * band)
        let x: [CGFloat] = [137, 395, 646, 856, 986]
        c.setFillColor(rgb(0xfaf9f7))
        c.fill(CGRect(x: 0, y: 0, width: width, height: header + 2 * band))
        text(c, "旧版", at: x[0], 28, color: muted, weight: .medium)
        text(c, "新版", at: x[1], 28)
        text(c, "新版正面", at: x[2], 28)
        text(c, "桌面大小  ·  105 点", at: (x[3] + x[4])/2, 28, color: muted, weight: .medium, size: 14)
        for row in 0...1 {
            let top = header + CGFloat(row) * band
            let y = top + band/2 + 10
            let dog = row == 1
            c.setFillColor(rgb(row == 0 ? 0xf4f5f8 : 0xfcf5eb))
            c.fill(CGRect(x: 0, y: top, width: 786, height: band))
            c.setFillColor(rgb(0xffffff))
            c.fill(CGRect(x: 786, y: top, width: 135, height: band))
            c.setFillColor(rgb(0x282a34))
            c.fill(CGRect(x: 921, y: top, width: 135, height: band))

            c.saveGState()
            c.translateBy(x: x[0] - 4 - viewport/2, y: y + viewport/2)
            c.scaleBy(x: 1, y: -1)
            c.draw(old[row], in: CGRect(x: 0, y: 0, width: viewport, height: viewport))
            c.restoreGState()

            draw(c, dog: dog, x: x[1] - 4, y: y, side: viewport)
            draw(c, dog: dog, x: x[2], y: y, side: viewport, yaw: .pi/2)
            for thumb in x[3...4] {
                draw(c, dog: dog, x: thumb - 2, y: top + band/2 + 4, side: 105)
            }
        }
        try write(c, to: url)
    }

    private static func palette(at url: URL) throws {
        // Labels and color dots follow the app's settings in tone index order.
        let coats = [[("墨黑", 0x333042), ("橘子", 0xf19b47), ("蓝灰", 0x99a5c3), ("奶茶", 0xcda78d)],
                     [("焦糖", 0xd88b42), ("可可", 0x6c4437), ("芝麻", 0x505367), ("奶油", 0xe1bc87)]]
        let cell: CGFloat = 252, band: CGFloat = 248
        let c = surface(cell*4, 2*band)
        for row in 0...1 {
            let top = CGFloat(row) * band
            c.setFillColor(rgb(row == 0 ? 0xf4f5f8 : 0xfcf5eb))
            c.fill(CGRect(x: 0, y: top, width: cell*4, height: band))
            for tone in 0...3 {
                let x = cell * (CGFloat(tone) + 0.5)
                let (name, shade) = coats[row][tone]
                draw(c, dog: row == 1, tone: tone, x: x - 4, y: top + 116, side: viewport)
                c.setFillColor(rgb(shade))
                c.fillEllipse(in: CGRect(x: x - 25, y: top + 211, width: 11, height: 11))
                text(c, name, at: x + 9, top + 216.5, weight: .medium)
            }
        }
        try write(c, to: url)
    }
}
