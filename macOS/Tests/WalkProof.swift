import Cocoa
import ImageIO
import UniformTypeIdentifiers

/// A tracking shot with fixed framing. The renderer, not this test, animates the limbs.
@main struct WalkProof {
    static let strideTime: CGFloat = 0.72

    static func pose(at time: CGFloat) -> TigerPose {
        // Two full cycles in profile, a turn in, a three-quarter hold, then back.
        func smooth(_ v: CGFloat) -> CGFloat {
            let x = max(0, min(v, 1))
            return x*x*x*(10 + x*(-15 + 6*x))
        }
        let cycle = time / strideTime
        let yaw = 0.86 * (smooth((cycle-2)/1.5) - smooth((cycle-5)/1.5))
        return TigerPose(angle: yaw, speed: 0.28, phase: cycle.truncatingRemainder(dividingBy: 1), time: time)
    }

    static func main() {
        let video = CommandLine.arguments.contains("--video")
        let width = video ? 1280 : 1920
        let height = video ? 536 : 1088
        let context = CGContext(data: nil, width: width, height: height,
            bitsPerComponent: 8, bytesPerRow: 4*width,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue)!
        context.translateBy(x: 0, y: CGFloat(height))
        context.scaleBy(x: 1, y: -1)
        let background = CGColor(srgbRed: 0.993, green: 0.976, blue: 0.951, alpha: 1)
        func actor(dog: Bool, time: CGFloat, rect: CGRect) {
            isDog = dog
            tigerTone = 0
            precondition(drawPet3D(context, in: rect, pose: pose(at: time)), "Off-screen Metal rendering failed")
        }
        for frame in 0..<(video ? 300 : 1) {
            autoreleasepool {
                context.setFillColor(background)
                context.fill(CGRect(x: 0, y: 0, width: width, height: height))
                if video {
                    for n in 0...1 {
                        actor(dog: n == 1, time: CGFloat(frame)/60,
                              rect: CGRect(x: 8+n*640, y: -12, width: 624, height: 624))
                    }
                    context.flush()
                    FileHandle.standardOutput.write(Data(bytesNoCopy: context.data!, count: width*height*4,
                                                         deallocator: .none))
                } else {
                    // Rows: cat/dog in profile, cat/dog turned; matching stride phases in each column.
                    for row in 0..<4 {
                        for col in 0..<6 {
                            let cycle = CGFloat(row < 2 ? 0 : 4) + CGFloat(col)/6
                            actor(dog: row % 2 == 1, time: cycle*strideTime,
                                  rect: CGRect(x: col*320+4, y: row*272-6, width: 312, height: 312))
                        }
                    }
                    let url = URL(fileURLWithPath: CommandLine.arguments[1])
                    let dst = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
                    CGImageDestinationAddImage(dst, context.makeImage()!, nil)
                    precondition(CGImageDestinationFinalize(dst))
                }
            }
        }
    }
}
