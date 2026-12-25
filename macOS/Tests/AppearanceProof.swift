import Cocoa
import CoreText
import ImageIO
import UniformTypeIdentifiers

/// Offline model comparisons. Both processes share identical pose inputs and
/// resolution. No window, timers, pointer events or application settings.
@main
enum AppearanceProof {
    static let scale: CGFloat = 2
    static let ink = 0x302937
    static let muted = 0x746E78
    static let paper = 0xFCFAF6
    static let rule = 0xE4DED7
    static let accent = 0xAC472C
    static let threeQuarter: CGFloat = 0.91
    static let profile: CGFloat = -0.10 // idle head turns slightly toward the camera
    static let desktop: CGFloat = 105
    static let large: CGFloat = 290
    static let coats = [[("墨黑", 0x333042), ("橘子", 0xF19B47), ("蓝灰", 0x99A5C3), ("奶茶", 0xCDA78D)],
                        [("焦糖", 0xD88B42), ("可可", 0x6C4437), ("芝麻", 0x505367), ("奶油", 0xE1BC87)]]

    static func main() throws {
        #if APPEARANCE_MOVIE
        replay(reference: CommandLine.arguments[1] == "old")
        #else
        let folder = URL(fileURLWithPath: CommandLine.arguments[2], isDirectory: true)
        let refs = (0...1).map { folder.appendingPathComponent("v15-\($0).png") }
        if CommandLine.arguments[1] == "reference" {
            for row in 0...1 {
                try save(model(row, 1, large, threeQuarter), at: refs[row])
            }
            return
        }
        let original = refs.map { CGImageSourceCreateImageAtIndex(CGImageSourceCreateWithURL($0 as CFURL, nil)!, 0, nil)! }
        try comparison(original, at: folder.appendingPathComponent("形象对照.png"))
        try palette(at: folder.appendingPathComponent("八色预览.png"))
        #endif
    }

    static func rgb(_ value: Int) -> CGColor {
        CGColor(srgbRed: CGFloat(value >> 16) / 255, green: CGFloat(value >> 8 & 255) / 255,
                blue: CGFloat(value & 255) / 255, alpha: 1)
    }

    static func canvas(_ w: CGFloat, _ h: CGFloat, background: Int? = nil) -> CGContext {
        let c = CGContext(data: nil, width: Int(w * scale), height: Int(h * scale), bitsPerComponent: 8,
                          bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue)!
        c.translateBy(x: 0, y: h * scale)
        c.scaleBy(x: scale, y: -scale)
        let bounds = CGRect(x: 0, y: 0, width: w, height: h)
        c.clear(bounds)
        if let background {
            c.setFillColor(rgb(background))
            c.fill(bounds)
        }
        return c
    }

    static func save(_ image: CGImage, at url: URL) throws {
        let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
        let props = [kCGImagePropertyDPIWidth: scale * 72, kCGImagePropertyDPIHeight: scale * 72] as CFDictionary
        CGImageDestinationAddImage(destination, image, props)
        precondition(CGImageDestinationFinalize(destination))
    }

    static func label(_ c: CGContext, _ s: String, _ x: CGFloat, _ y: CGFloat,
                      size: CGFloat = 16, weight: NSFont.Weight = .medium, color: Int = ink,
                      anchor: CGFloat = 0.5) {
        let string = NSAttributedString(string: s, attributes: [
            .font: NSFont.systemFont(ofSize: size, weight: weight),
            .foregroundColor: NSColor(cgColor: rgb(color))!, .kern: 0.35
        ])
        let line = CTLineCreateWithAttributedString(string)
        let box = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
        c.saveGState()
        c.translateBy(x: x - box.minX - box.width * anchor, y: y + box.midY)
        c.scaleBy(x: 1, y: -1)
        c.textMatrix = .identity
        c.textPosition = .zero
        CTLineDraw(line, c)
        c.restoreGState()
    }

    static func paw(_ c: CGContext, _ x: CGFloat, _ y: CGFloat) {
        c.saveGState()
        c.translateBy(x: x, y: y)
        c.rotate(by: -0.22)
        c.setFillColor(rgb(0xD3623D))
        for sign: CGFloat in [-1, 1] {
            for i in 0...1 {
                c.saveGState()
                c.translateBy(x: sign * (i == 0 ? 4.3 : 11.9), y: i == 0 ? -10 : -4.5)
                c.rotate(by: sign * (i == 0 ? 0.15 : 0.45))
                c.fillEllipse(in: CGRect(x: -3.3, y: -4.35, width: 6.6, height: 8.7))
                c.restoreGState()
            }
        }
        c.move(to: CGPoint(x: -7, y: 2))
        c.addCurve(to: CGPoint(x: 7, y: 2), control1: CGPoint(x: -4, y: -5), control2: CGPoint(x: 4, y: -5))
        c.addCurve(to: CGPoint(x: 7, y: 13), control1: CGPoint(x: 12, y: 6), control2: CGPoint(x: 14, y: 13))
        c.addCurve(to: CGPoint(x: -7, y: 13), control1: CGPoint(x: 3, y: 13), control2: CGPoint(x: -3, y: 13))
        c.addCurve(to: CGPoint(x: -7, y: 2), control1: CGPoint(x: -14, y: 13), control2: CGPoint(x: -12, y: 6))
        c.fillPath()
        c.restoreGState()
    }

    static func heading(_ c: CGContext, _ title: String, width: CGFloat) {
        paw(c, 53, 40)
        label(c, "爪印伙伴", 81, 40, size: 24, weight: .bold, anchor: 0)
        c.setFillColor(rgb(rule))
        c.fill(CGRect(x: 198, y: 30, width: 1, height: 21))
        label(c, title, 218, 40, size: 21, weight: .semibold, anchor: 0)
        c.setFillColor(rgb(rule))
        c.fill(CGRect(x: 34, y: 76, width: width - 68, height: 1))
    }

    static func model(_ row: Int, _ tone: Int, _ side: CGFloat, _ angle: CGFloat) -> CGImage {
        isDog = row == 1
        tigerTone = tone
        let context = canvas(side, side)
        let pose = TigerPose(angle: angle, speed: 0, phase: 0.12, time: 0.88)
        let frame = CGRect(x: 0, y: 0, width: side, height: side)
        precondition(drawPet3D(context, in: frame, pose: pose), "Metal rendering failed")
        return context.makeImage()!
    }

    // All images are composited at 1:1 pixel scale. In particular the 105 pt
    // panels are independently rendered at Retina scale, not resized close-ups.
    static func place(_ c: CGContext, _ image: CGImage, _ x: CGFloat, _ y: CGFloat) {
        let side = CGFloat(image.width) / scale
        c.saveGState()
        c.translateBy(x: x - side/2, y: y + side/2)
        c.scaleBy(x: 1, y: -1)
        c.interpolationQuality = .none
        c.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
        c.restoreGState()
    }

    static func swatch(_ c: CGContext, _ x: CGFloat, _ y: CGFloat, _ color: Int, _ name: String) {
        c.setFillColor(rgb(color))
        c.fillEllipse(in: CGRect(x: x - 6, y: y - 6, width: 12, height: 12))
        label(c, name, x + 15, y, anchor: 0)
    }

    static func comparison(_ old: [CGImage], at url: URL) throws {
        let w: CGFloat = 1320, h: CGFloat = 650
        let c = canvas(w, h, background: paper)
        heading(c, "形象对照", width: w)
        swatch(c, w - 223, 40, coats[0][1].1, "橘子猫")
        swatch(c, w - 101, 40, coats[1][1].1, "可可犬")
        let centers: [CGFloat] = [158, 411, 639, 870]
        label(c, "旧版  0.15.0", centers[0], 112, color: muted)
        label(c, "新版  0.16.0", centers[1], 112, weight: .bold, color: accent)
        label(c, "新版正面", centers[2], 112)
        label(c, "新版侧面", centers[3], 112)
        label(c, "桌面大小  ·  105 pt", 1154, 112)
        let field = CGRect(x: 1022, y: 144, width: 264, height: 468)
        c.saveGState()
        c.addPath(CGPath(roundedRect: field, cornerWidth: 22, cornerHeight: 22, transform: nil))
        c.clip()
        c.setFillColor(rgb(0xFFFFFF))
        c.fill(field)
        c.setFillColor(rgb(0x282838))
        c.fill(CGRect(x: field.midX, y: field.minY, width: field.width/2, height: field.height))
        c.restoreGState()
        c.setFillColor(rgb(rule))
        c.fill(CGRect(x: 34, y: field.midY, width: 951, height: 0.75))
        for row in 0...1 {
            let y = field.midY + (row == 0 ? -117 : 117)
            let main = model(row, 1, large, threeQuarter)
            place(c, old[row], centers[0] - 4, y + 12)
            place(c, main, centers[1] - 4, y + 12)
            place(c, model(row, 1, large, .pi/2), centers[2], y + 12)
            place(c, model(row, 1, large, profile), centers[3], y + 12)
            let small = model(row, 1, desktop, threeQuarter)
            for x in [field.midX - 66, field.midX + 66] {
                place(c, small, x - 1, y + 5)
            }
        }
        try save(c.makeImage()!, at: url)
    }

    static func palette(at url: URL) throws {
        let w: CGFloat = 1144, h: CGFloat = 704
        let c = canvas(w, h, background: paper)
        heading(c, "八色预览", width: w)
        label(c, "0.16.0", w - 34, 40, size: 16, color: muted, anchor: 1)
        let shades = [[0xEDE9F0, 0xFBEDD9, 0xE5EDF3, 0xF5E6DF], [0xF9E9D2, 0xEFE2DA, 0xE7E7EF, 0xF5EEDC]]
        for row in 0...1 {
            for tone in 0...3 {
                let cell = CGRect(x: 34 + 272 * tone, y: 102 + 290 * row, width: 260, height: 278)
                c.setFillColor(rgb(shades[row][tone]))
                c.addPath(CGPath(roundedRect: cell, cornerWidth: 20, cornerHeight: 20, transform: nil))
                c.fillPath()
                let (name, color) = coats[row][tone]
                let main = model(row, tone, large, threeQuarter)
                place(c, main, cell.midX - 4, cell.minY + 131)
                swatch(c, cell.midX - 20, cell.minY + 248, color, name)
            }
        }
        try save(c.makeImage()!, at: url)
    }
}
