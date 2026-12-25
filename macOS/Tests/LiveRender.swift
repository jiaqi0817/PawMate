
// Run with Tests/LiveRender.command to join the private extension at build time.
@main
struct LiveRenderChecks {
    static func main() { LivePetRenderer.checkGPU() }
}

extension LivePetRenderer {
    static func checkGPU() {
        guard let live = LivePetRenderer(), let renderer = PetRenderer.shared else { fatalError("GPU unavailable") }
        precondition(!live.surface.isOpaque && live.surface.pixelFormat == .bgra8Unorm)
        precondition(live.surface.colorspace?.name == CGColorSpace.sRGB)
        var worst = 0
        var alphaViolation = 0
        for size in [64, 105, 128, 210, 288, 210] {
            let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: size,
                                                               height: size, mipmapped: false)
            desc.storageMode = .shared
            desc.usage = .shaderWrite
            let dest = renderer.device.makeTexture(descriptor: desc)!
            for id in 0..<14 {
                PartnerLook.desktop = PartnerLook(id)
                let dog = PartnerLook.desktop.dogRig
                var pose = TigerPose(angle: dog ? 3.05 : 0, speed: 0.8, phase: 0.65, time: 1.08)
                pose.offsetX = 1.2
                pose.offsetY = -0.8
                pose.settle = 0.3
                pose.followThrough = 0.1
                let command = live.encode(pose, to: dest)!
                command.commit()
                command.waitUntilCompleted()
                precondition(command.status == .completed)
                var bytes = [UInt8](repeating:0, count:size*size*4)
                dest.getBytes(&bytes, bytesPerRow: size*4, from: MTLRegionMake2D(0,0,size,size), mipmapLevel:0)
                let image = renderer.image(side: 2*size, pose: pose)!
                let data = image.dataProvider!.data!
                withExtendedLifetime(data) {
                    let pixels = CFDataGetBytePtr(data)!
                    var solid = 0, translucent = 0
                    for y in 0..<size {
                        for x in 0..<size {
                            let base = 4 * (y * size + x)
                            let alpha = Int(bytes[base + 3])
                            if alpha == 255 { solid += 1 }
                            if (2...253).contains(alpha) { translucent += 1 }
                            for c in 0..<4 {
                                let i = base * 2 + y * size * 8 + (c == 3 ? 3 : 2-c)
                                let sum = Int(pixels[i]) + Int(pixels[i+4]) +
                                          Int(pixels[i+size*8]) + Int(pixels[i+size*8+4])
                                let channel = Int(bytes[base+c])
                                worst = max(worst, abs(channel - (sum + 2) / 4))
                                alphaViolation = max(alphaViolation, channel-alpha)
                            }
                        }
                    }
                    precondition(solid > size*size/20 && translucent > 0 && bytes[3] == 0)
                }
            }
        }
        print("84 frames, 5 sizes, all 14 looks. Worst 2x box-resolve channel error",worst, "max RGB over alpha",alphaViolation)
        precondition(worst <= 1 && alphaViolation == 0)
        let parent = CALayer()
        let frame = CGRect(x:0,y:0,width:105,height:105)
        var delivered = 0
        var durations = [Double]()
        for i in 0..<60 {
            autoreleasepool {
                let pose = TigerPose(angle:Double(i)/20,speed:1,phase:CGFloat(i%24)/24,time:Double(i)/120)
                let now = CACurrentMediaTime()
                let scale: CGFloat = i < 30 ? 2 : 1
                let ready = !live.hasFrame || live.next?.texture.width == Int(frame.width * scale)
                let ok = live.display(pose:pose, in:parent, bounds: frame, scale: scale)
                precondition(ok && live.hasFrame && live.surface.superlayer === parent)
                if ready {
                    delivered += 1
                    if i > 2 { durations.append((CACurrentMediaTime()-now)*1000) }
                }
                CATransaction.flush()
                RunLoop.main.run(until: Date(timeIntervalSinceNow:1.0/120))
            }
        }
        precondition(delivered > 30 && !live.failed && live.samples?.width == 210)
        durations.sort()
        print("Unattached CAMetalLayer frames submitted",delivered, "median CPU submit", durations[durations.count/2],
              "p95",durations[durations.count*95/100],"ms")
        precondition(live.surface.frame == frame && live.surface.drawableSize.width == 105)
        precondition(!live.display(pose:TigerPose(), in:parent, bounds:.zero, scale:1))
        precondition(live.surface.superlayer == nil)
    }
}
