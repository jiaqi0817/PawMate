import Cocoa
import ImageIO
import UniformTypeIdentifiers

/// Render the production model directly. The preview never reads or moves the system cursor.
@main
struct PounceProof {
    static let work = URL(fileURLWithPath: ".build/pounce", isDirectory: true)
    static let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
    static let duration: CGFloat = 0.52
    static let keyframes: [CGFloat] = [0, 0.055, 0.15, 0.216, 0.274, 0.32, 0.43, 0.665, 1]

    static func paper(_ c: CGContext, in r: CGRect) {
        let gradient = CGGradient(colorSpace: colorSpace,
                                  colorComponents: [1,0.983,0.947,1, 0.978,0.953,0.916,1, 0.957,0.921,0.871,1],
                                  locations: [0,0.67,1], count: 3)!
        c.saveGState()
        c.clip(to: r)
        c.drawLinearGradient(gradient, start: CGPoint(x: r.minX, y: r.minY),
                             end: CGPoint(x: r.minX, y: r.maxY), options: [])
        c.restoreGState()
    }

    static func pointer(_ c: CGContext, petFrame r: CGRect, rightward: Bool) {
        // Keep the simulated arrow's tip fixed on the ground through the entire strike.
        c.saveGState()
        c.translateBy(x: r.midX + (rightward ? 0.415 : -0.415) * r.width, y: r.minY + 0.74 * r.width)
        let unit = r.width / 500
        c.scaleBy(x: unit, y: unit)
        c.setLineJoin(.round)
        c.setStrokeColor(CGColor(gray: 1, alpha: 1))
        c.setFillColor(CGColor(srgbRed: 0.142, green: 0.137, blue: 0.156, alpha: 1))
        c.setLineWidth(2.25)
        c.move(to: .zero)
        for (x,y) in [(0,27), (7,20), (12,32), (17.5,29.5), (12.5,18), (22,18)] {
            c.addLine(to: CGPoint(x: x, y: y))
        }
        c.closePath()
        c.drawPath(using: .fillStroke)
        c.restoreGState()
    }

    static func pair(_ c: CGContext, size: CGFloat, in area: CGRect, phase: CGFloat, time: CGFloat, sheet: Bool) {
        for dog in [false,true] {
            isDog = dog
            tigerTone = 0
            let cell: CGRect
            if sheet {
                cell = CGRect(x: area.minX, y: dog ? area.midY : area.minY, width: area.width, height: area.height/2)
            } else {
                cell = CGRect(x: dog ? area.midX : area.minX, y: area.minY, width: area.width/2, height: area.height)
            }
            let rect = CGRect(x: cell.midX - size/2, y: cell.midY - size * 0.418, width: size, height: size)
            let yaw: CGFloat = dog ? 0.30 : .pi - 0.30
            let pose = TigerPose(angle: yaw, time: time, hit: 0, paw: 2, assist: 0,
                                 rollOrigin: yaw, pounce: phase, pounceWeight: 1)
            c.saveGState()
            c.clip(to: cell)
            precondition(drawPet3D(c, in: rect, pose: pose), "Metal preview unavailable")
            if !sheet { pointer(c, petFrame: rect, rightward: dog) }
            c.restoreGState()
        }
    }

    static func main() {
        let sheet = CommandLine.arguments.contains("--sheet")
        let w = sheet ? keyframes.count * 232 : 1280
        let h = sheet ? 424 : 540
        let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w*4,
                          space: colorSpace, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue)!
        c.translateBy(x: 0, y: CGFloat(h))
        c.scaleBy(x: 1, y: -1)
        let bounds = CGRect(x: 0, y: 0, width: w, height: h)
        if sheet {
            for row in 0..<2 {
                paper(c, in: CGRect(x: 0, y: row * h/2, width: w, height: h/2))
            }
            for (column, phase) in keyframes.enumerated() {
                let slice = CGRect(x: 232 * column, y: 0, width: 232, height: h)
                pair(c, size: 224, in: slice, phase: phase, time: 0.83 + duration * phase, sheet: true)
            }
            let file = work.appendingPathComponent("frames.png")
            let dest = CGImageDestinationCreateWithURL(file as CFURL, UTType.png.identifier as CFString, 1, nil)!
            CGImageDestinationAddImage(dest, c.makeImage()!, nil)
            precondition(CGImageDestinationFinalize(dest))
            return
        }
        // Two full speed strikes and the same movement at one quarter speed.
        let first: CGFloat = 0.30, second: CGFloat = 1.20, slow: CGFloat = 2.10
        for frame in 0..<288 {
            autoreleasepool {
                let t = CGFloat(frame) / 60
                let sim = t < slow ? t : slow + (t-slow)/4
                let onset = t < second ? first : (t < slow ? second : slow)
                let phase = min(1, max(0, (sim-onset)/duration))
                paper(c, in: bounds)
                pair(c, size: 556, in: bounds, phase: phase, time: 0.53 + sim, sheet: false)
                c.flush()
                FileHandle.standardOutput.write(Data(bytesNoCopy: c.data!, count: w * h * 4, deallocator: .none))
            }
        }
    }
}
