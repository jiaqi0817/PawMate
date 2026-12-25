// Run from the project root:
// swiftc -O -swift-version 5 Sources/Tiger.swift Tests/Continuity.swift -o .build/continuity && .build/continuity
// Pure off-screen CoreGraphics. Motion metrics rank transitions, not art quality.
import Cocoa

private let inset = 20, width = 100
private let side = width + 2 * inset
private let region = CGRect(x: inset, y: inset, width: width, height: width)
private let space = CGColorSpace(name: CGColorSpace.sRGB)!
private let style = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
private let degree = CGFloat.pi / 180

private struct Frame {
    var bytes = [UInt8](repeating: 0, count: side * side * 4)
    var overflow = 0, touches = false
    var x0 = width, x1 = -1, y0 = width, y1 = -1
    var bounds: String { "x[\(x0),\(x1)] y[\(y0),\(y1)]" }

    init(_ p: TigerPose) {
        bytes.withUnsafeMutableBytes { raw in
            let c = CGContext(data: raw.baseAddress, width: side, height: side,
                              bitsPerComponent: 8, bytesPerRow: side*4, space: space, bitmapInfo: style)!
            c.translateBy(x: 0, y: CGFloat(side))
            c.scaleBy(x: 1, y: -1)
            drawTiger(c, in: region, pose: p)
            c.flush()
        }
        // Allow the renderer to paint *outside* the drawing rect, so touching the last
        // pixel isn't mistaken for clipping. Ignore negligible antialias residuals.
        for k in stride(from: 0, to: bytes.count, by: 4) where bytes[k + 3] >= 4 {
            let x = (k / 4) % side - inset, y = (k / 4) / side - inset
            x0 = min(x0, x); x1 = max(x1, x)
            y0 = min(y0, y); y1 = max(y1, y)
            if !(0..<width).contains(x) || !(0..<width).contains(y) { overflow += 1 }
            else if x == 0 || y == 0 || x == width-1 || y == width-1 { touches = true }
        }
        precondition(x0 <= x1 && y0 <= y1, "Empty render")
    }

    // Equivalent full-contrast pixels, using the largest premultiplied RGBA component
    // difference per pixel. Includes changes to color even if the silhouette is stable.
    func change(from prev: Frame) -> Double {
        var total = 0
        for y in inset..<(inset+width) {
            let start = 4 * (y * side + inset)
            for i in stride(from: start, to: start + 4*width, by: 4) {
                var d = 0
                for j in i..<(i+4) { d = max(d, abs(Int(bytes[j]) - Int(prev.bytes[j]))) }
                total += d
            }
        }
        return Double(total) / 255
    }
}

private struct Metrics {
    var deltas: [(Double,String)] = []
    var total = 0, clipped = 0, touches = 0, worstOverflow = 0
    var worstPose = ""

    mutating func scan(_ label: String, steps: Int, state: (Int) -> TigerPose) {
        var previous: Frame?
        for i in 0...steps {
            let current = Frame(state(i))
            total += 1
            if current.touches { touches += 1 }
            if current.overflow > 0 { clipped += 1 }
            if current.overflow > worstOverflow {
                worstOverflow = current.overflow
                worstPose = "\(label) \(i)/\(steps) \(current.bounds)"
            }
            if let previous = previous {
                deltas.append((current.change(from: previous), "\(label) \(i-1)→\(i)/\(steps)"))
            }
            previous = current
        }
    }

    func report(_ label: String, top: Int = 1) {
        let sorted = deltas.sorted { $0.0 > $1.0 }
        let median = sorted[sorted.count/2].0, high = sorted[sorted.count/20].0
        let peaks = sorted.prefix(top).map { String(format: "%.2f", $0.0) + " @ " + $0.1 }
        let tail = worstOverflow > 0 ? " worst=\(worstOverflow)px @ \(worstPose)" : ""
        print("\(label) " + String(format: "median=%.1f p95=%.1f", median, high)
              + " edge=\(touches)/\(total) clipped=\(clipped)\(tail) peak=" + peaks.joined(separator: ", "))
    }
}

@main
struct Continuity {
    static func main() {
        tigerTone = 0
        print("100×100 @1x, alpha >= 4/255, overdraw margin 20px. Δ in equivalent changed pixels. Angles clockwise from right.")
        for dog in [false, true] {
            isDog = dog
            print(dog ? "DOG" : "CAT")
            // Replay the same turns used for the comparison with real head, tail and paw offsets.
            let traceURL = URL(fileURLWithPath: ".build/turn/newtrace.json")
            if let data = try? Data(contentsOf: traceURL) {
                struct TurnSample: Decodable {
                    let scene: String
                    let angle,speed,phase,time,tailPace,tailYaw,cycleLength: CGFloat
                    let headLead,steer,pivot: CGFloat
                }
                let frames = try! JSONDecoder().decode([TurnSample].self, from: data)
                var turns = Metrics()
                for scene in ["micro", "reverse", "corner", "fast"] {
                    let slice = frames.filter { $0.scene == scene }
                    precondition(slice.count == 180)
                    turns.scan(scene, steps: slice.count - 1) { i in
                        let f = slice[i]
                        return TigerPose(angle:f.angle, speed:f.speed, phase:f.phase, time:f.time,
                                         tailPace:f.tailPace, tailYaw:f.tailYaw, cycleLength:f.cycleLength,
                                         headLead:f.headLead, steer:f.steer, pivot:f.pivot)
                    }
                }
                turns.report("turn playback")
            }
            for (mode, speed) in [("walk", CGFloat(0.4)), ("run", 1.0), ("drag", 0.68)] {
                let drag = mode == "drag"
                // Isolate direction changes with time and gait held fixed.
                var turns = Metrics()
                for q in 0..<4 {
                    turns.scan("phase \(q)/4 °", steps: 360) { i in
                        TigerPose(angle: CGFloat(i)*degree, speed: speed,
                                  phase: CGFloat(q)/4, time: 0.8, hit: drag ? 1 : 0, dragging: drag)
                    }
                }
                turns.report(mode + " angle", top: 5)
                // Test each branch cut separately from the normal projected motion.
                var axes = Metrics()
                for axis in [0, 90, 180, 270] {
                    for q in 0..<4 {
                        axes.scan("\(axis)°±.001 φ=\(q)/4", steps: 1) { i in
                            let angle = (CGFloat(axis)+(i == 0 ? -0.001 : 0.001)) * degree
                            return TigerPose(angle: angle, speed: speed,
                                             phase: CGFloat(q)/4, time: 0.8,
                                             hit: drag ? 1 : 0, dragging: drag)
                        }
                    }
                }
                axes.report(mode + " axis", top: 3)
                for angle in stride(from: 0, to: 360, by: 45) {
                    var cycle = Metrics()
                    cycle.scan("\(angle)° phase", steps: 64) { i in
                        TigerPose(angle: CGFloat(angle)*degree, speed: speed,
                                  phase: CGFloat(i)/64, time: 0.8, hit: drag ? 1 : 0, dragging: drag)
                    }
                    cycle.report("  " + mode)
                }
            }

            // Evaluate contact toggles separately. A fast drag can begin well before
            // the tap animation reaches full extension. Release keeps reach at 1.
            var startContact = Metrics(), endContact = Metrics()
            for a in [0, 180] {
                for paw in [0,1] {
                    let label = "\(a)° paw=\(paw)"
                    var envelope=PawContact()
                    startContact.scan(label, steps: 6) { i in
                        let assist=envelope.advance(i>0,dt:1.0/60)
                        return TigerPose(angle: CGFloat(a)*degree, speed: 0.68, phase: 0.15, time: 1,
                                  hit: max(0.1,assist), dragging: i>0, paw: paw,assist:assist)
                    }
                    endContact.scan(label, steps: 10) { i in
                        let assist=envelope.advance(i==0,dt:1.0/60)
                        return TigerPose(angle: CGFloat(a)*degree, speed: 0.68, phase: 0.15, time: 1,
                                  hit: assist, dragging: i==0, paw: paw,assist:assist)
                    }
                }
            }
            startContact.report("drag start, reach .1→1")
            endContact.report("drag release, reach 1→0")
            var sleep = Metrics(), breathe = Metrics(), tap = Metrics(), roll = Metrics()
            for angle in stride(from: 0, to: 360, by: 45) {
                sleep.scan("\(angle)° sleep", steps: 48) { i in
                    TigerPose(angle: CGFloat(angle)*degree, time: 1, sleep: CGFloat(i)/48)
                }
                tap.scan("\(angle)° hit", steps: 32) { i in
                    TigerPose(angle: CGFloat(angle)*degree, time: 1, hit: CGFloat(i)/32)
                }
            }
            breathe.scan("rest t/30s", steps: 150) { i in
                TigerPose(time: CGFloat(i)/30, sleep: 1)
            }
            roll.scan("rolling", steps: 99) { i in
                TigerPose(time: 1, roll: CGFloat(i+1)/100)
            }
            // Sample poses with time and phase changing together. Opposite
            // offsets catch combinations of breathing, blink and limb extremes.
            var motion = Metrics()
            for a in stride(from: 0, to: 360, by: 45) {
                motion.scan("\(a)° run t/60s", steps: 180) { i in
                    let t = CGFloat(i)/60
                    return TigerPose(angle: CGFloat(a)*degree, speed: 1,
                                     phase: (t * 2.51 + CGFloat(a)/360).truncatingRemainder(dividingBy: 1), time: t)
                }
            }
            motion.report("running in time", top: 3)
            sleep.report("sleep entry")
            breathe.report("sleep")
            tap.report("paw")
            roll.report("roll")
        }
    }
}
