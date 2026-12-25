import Cocoa
import CoreText

/// A fixed tracking camera on the desktop gait. A single 180 Hz simulation feeds
/// both 60 fps passes, so every third slow frame matches the original exactly.
@main
struct SmoothProof {
    static let width = 1104, height = 580
    static let lane: CGFloat = 552, edge: CGFloat = 508
    static let yaw: CGFloat = 0.22
    static let stages: [(name: String, start: CGFloat)] = [
        ("慢走", 0), ("加速追跑", 1.28), ("急停稳身", 2.82), ("再次轻挪", 3.82)
    ]
    struct Frame {
        let t, distance: CGFloat
        let pose: TigerPose
    }

    static func trajectory() -> [Frame] {
        let size: CGFloat = 105, dt: CGFloat = 1.0 / 180
        var clock = StrideClock()
        var distance: CGFloat = 0
        var frames = [Frame]()
        for i in 0..<900 {
            let t = CGFloat(i) * dt
            func ramp(_ start: CGFloat, _ end: CGFloat) -> CGFloat {
                let x = min(1, max(0, (t-start)/(end-start)))
                return x*x*(3 - 2*x)
            }
            let walk = 0.55 * ramp(0.04, 0.32)
            let chase = 3.30 * ramp(stages[1].start, 1.99)
            let stop = 1 - ramp(stages[2].start, 2.91)
            let nudge = 0.39 * ramp(stages[3].start, 4.02) * (1 - ramp(4.59, 4.79))
            let advance = ((walk + chase)*stop + nudge)*dt
            distance += advance
            clock.advance(dx: size*advance*cos(yaw), dy: size*advance*sin(yaw), size: size, dt: dt)
            let p = TigerPose(angle: yaw, speed: clock.intensity, phase: clock.phase, time: 0.67+t,
                              tailPace: clock.tail, tailYaw: cos(yaw), cycleLength: clock.cycleLength,
                              settle: clock.settle, followThrough: clock.followThrough)
            frames.append(Frame(t: t, distance: distance, pose: p))
        }
        let peak = frames.map { $0.pose.speed }.max()!
        precondition(peak > 0.95 && frames[680].pose.speed < 0.03 && frames[780].pose.speed > 0.1)
        return frames
    }

    static func color(_ rgb: Int, _ alpha: CGFloat = 1) -> CGColor {
        CGColor(srgbRed: CGFloat(rgb >> 16)/255, green: CGFloat(rgb >> 8 & 255)/255,
                blue: CGFloat(rgb & 255)/255, alpha: alpha)
    }
    static func title(_ text: String, ink: Int, bold: Bool = false) -> CTLine {
        let font = NSFont.systemFont(ofSize: 23, weight: bold ? .semibold : .medium)
        let line = NSAttributedString(string: text, attributes: [.font: font, .kern: 0.55,
                                                    .foregroundColor: NSColor(cgColor: color(ink))!])
        return CTLineCreateWithAttributedString(line)
    }
    static func draw(_ line: CTLine, in c: CGContext, x: CGFloat, y: CGFloat) {
        let rect = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
        c.saveGState()
        c.translateBy(x: x - rect.midX, y: y + rect.midY)
        c.scaleBy(x: 1, y: -1)
        c.textMatrix = .identity
        c.textPosition = .zero
        CTLineDraw(line, c)
        c.restoreGState()
    }

    static func main() {
        _ = NSApplication.shared
        let frames = trajectory()
        let c = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 4*width,
                          space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo:
                            CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue)!
        c.translateBy(x: 0, y: CGFloat(height))
        c.scaleBy(x: 1, y: -1)
        let dark = 0x282b3f, accent = 0x5f55ba
        let stageLabels = stages.map { (title($0.name, ink: 0x787885), title($0.name, ink: dark, bold: true)) }
        let passes = [title("原速", ink: accent, bold: true), title("三倍慢放", ink: accent, bold: true)]
        let names = [title("橘猫", ink: 0x465268), title("焦糖小狗", ink: 0x705345)]
        let backdrops = [color(0xeff4fa), color(0xfdf5ea)]
        for pass in 0...1 {
            for index in stride(from: 0, to: frames.count, by: pass == 0 ? 3 : 1) {
                autoreleasepool {
                    let frame = frames[index]
                    let active = stages.lastIndex { $0.start <= frame.t }!
                    let until = active == stages.count - 1 ? CGFloat(5) : stages[active+1].start
                    let progress = (frame.t-stages[active].start) / (until-stages[active].start)
                    c.setFillColor(color(0xffffff))
                    c.fill(CGRect(x: 0, y: 0, width: width, height: height))
                    draw(passes[pass], in: c, x: 92, y: 31)
                    c.setFillColor(color(0xd9d9e2))
                    c.fill(CGRect(x: 184, y: 18, width: 1, height: 26))
                    for stage in stages.indices {
                        let left = 184 + CGFloat(stage)*230
                        draw(stage == active ? stageLabels[stage].1 : stageLabels[stage].0,
                             in: c, x: left+115, y: 31)
                        let fraction = stage == active ? progress : (stage < active ? 1 : 0)
                        c.setFillColor(color(0xe4e4ed))
                        c.fill(CGRect(x: left + 2, y: 61, width: 226, height: 3))
                        c.setFillColor(color(accent))
                        c.fill(CGRect(x: left + 2, y: 61, width: 226*fraction, height: 3))
                    }
                    for column in 0...1 {
                        let x = CGFloat(column)*lane
                        c.setFillColor(backdrops[column])
                        c.fill(CGRect(x: x, y: 64, width: lane, height: 516))
                        // Faint floor marks move at the actual covered distance.
                        // These provide a stance reference while the camera tracks the body.
                        let spacing: CGFloat = 0.255
                        let scroll = frame.distance.truncatingRemainder(dividingBy: spacing)
                        for step in -2...3 {
                            let d = (CGFloat(step)*spacing-scroll)*edge
                            let alpha = 0.15 * min(1, max(0, (230 - abs(d))/65))
                            if alpha <= 0 {continue}
                            c.setFillColor(color(0x777687, alpha))
                            c.fillEllipse(in: CGRect(x: x+lane/2+d*cos(yaw)-8, y: 444+d*sin(yaw)*sin(0.294),
                                                     width: 16, height: 3.5))
                        }
                        isDog = column == 1
                        tigerTone = isDog ? 0 : 1
                        let area = CGRect(x: x+(lane-edge)/2, y: 64, width: edge, height: edge)
                        precondition(drawPet3D(c, in: area, pose: frame.pose))
                        draw(names[column], in: c, x: x+lane/2, y: 534)
                    }
                    c.flush()
                    FileHandle.standardOutput.write(Data(bytesNoCopy: c.data!, count: width*height*4, deallocator: .none))
                }
            }
        }
    }
}
