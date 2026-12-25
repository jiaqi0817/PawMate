import Foundation
import CoreGraphics
import Metal
import QuartzCore
import simd

/// A choice in the picker. 0…5 are the six new models. The two classic
/// palettes follow at 6…9 and 10…13. Keep rig and material indices separate.
struct PartnerLook: Equatable {
    static let names = ["三花猫","比熊犬","小熊猫","垂耳兔","雪狐","大熊猫",
                        "墨黑猫","橘子猫","蓝灰猫","奶茶猫","焦糖犬","可可犬","芝麻犬","奶油犬"]
    let id: Int
    init(_ id: Int) { self.id = Self.names.indices.contains(id) ? id : 6 }
    var name: String { Self.names[id] }
    var usesNewModel: Bool { id < 6 }
    var dogRig: Bool { id == 1 || id >= 10 }
    var tone: Int { usesNewModel ? id : (id - 6) % 4 }
    var canMeow: Bool { id == 0 || (6...9).contains(id) }

    // Legacy proof tools set isDog and tigerTone directly. Never put a new
    // model index into the 4-entry classic palette used by the 2D fallback.
    private static var special: PartnerLook?
    static var desktop: PartnerLook {
        get { special ?? PartnerLook((isDog ? 10 : 6) + min(3, max(0, tigerTone))) }
        set {
            special = newValue.usesNewModel ? newValue : nil
            isDog = newValue.dogRig
            tigerTone = newValue.usesNewModel ? 0 : newValue.tone
        }
    }
    var canRender: Bool { PetRenderer.shared?.canRender(self) == true }
}

/// A small shared render target keeps the cursor independent of the screen size.
/// Only the RGBA snapshot is handed to Quartz. The GPU can reuse its texture
/// immediately, even when the destination context is recording deferred draws.
private final class PetRenderer {
    static let shared: PetRenderer? = PetRenderer()
    let device: MTLDevice
    let queue: MTLCommandQueue
    private let pipeline: MTLComputePipelineState
    private let companions: MTLComputePipelineState?
    func canRender(_ look: PartnerLook) -> Bool { !look.usesNewModel || companions != nil }
    let space: CGColorSpace
    private let lock = NSLock()
    private var textures: [Int: MTLTexture] = [:]

    private init?() {
        let cwd = URL(fileURLWithPath: FileManager.default.currentDirectoryPath, isDirectory: true)
        guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue(),
              let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        func compile(_ name: String) -> MTLComputePipelineState? {
            var url = Bundle.main.url(forResource: name, withExtension: "metal")
            // CLI render tests run from a clean working directory with a frozen shader.
            if url == nil && Bundle.main.bundleURL.pathExtension != "app" {
                url = ["Sources", "Assets"].map { cwd.appendingPathComponent($0 + "/" + name + ".metal") }
                    .first { FileManager.default.isReadableFile(atPath: $0.path) }
            }
            guard let file = url else { return nil }
            do {
                let text = try String(contentsOf:file, encoding:.utf8)
                let library = try device.makeLibrary(source:text, options:nil)
                guard let function = library.makeFunction(name:"petMain") else { return nil }
                return try device.makeComputePipelineState(function:function)
            } catch {
                NSLog("%@.metal: %@", name, error.localizedDescription)
                return nil
            }
        }
        guard let classic=compile("Pets") else { return nil }
        pipeline=classic
        companions=compile("Companions")
        self.device = device
        self.queue = queue
        self.space = space
    }

    private func target(_ side: Int) -> MTLTexture? {
        if let hit = textures[side] { return hit }
        let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm,
                                                           width: side, height: side, mipmapped: false)
        desc.storageMode = .shared
        desc.usage = .shaderWrite
        guard let texture = device.makeTexture(descriptor: desc) else { return nil }
        if textures.count >= 4, let old = textures.keys.first { textures[old] = nil }
        textures[side] = texture
        return texture
    }

    // Live surfaces and offscreen previews must share one exact pose encoding.
    func encode(_ p: TigerPose, into texture: MTLTexture, on command: MTLCommandBuffer,
                look: PartnerLook = .desktop) -> Bool {
        guard let pipeline = look.usesNewModel ? companions : self.pipeline,
              let encoder = command.makeComputeCommandEncoder() else { return false }
        let side = texture.width

        // Four consecutive float4s in the same order as the shader's constant buffer.
        let fold = min(1,max(0,min(p.roll,1-p.roll)/0.20))
        let tuck = p.tuck ?? fold*fold*(3-2*fold)
        let blend=min(1,max(0,(p.speed-0.36)/0.60))
        let tail = p.tailPace ?? blend*blend*(3-2*blend)
        var uniforms = simd_float4x4(columns: (
            SIMD4(Float(p.angle), Float(p.speed), Float(p.phase), Float(p.time.truncatingRemainder(dividingBy: 4096))),
            SIMD4(Float(p.assist == nil && p.dragging ? 1:p.hit), Float(p.assist ?? (p.dragging ? 1 : 0)), Float(p.roll), Float(p.sleep)),
            SIMD4(Float(tail), Float(p.tailYaw ?? cos(p.angle)), Float(tuck), Float(p.paw)),
            SIMD4(look.dogRig ? 1 : 0, Float(look.tone), Float(p.rollOrigin ?? p.angle), Float(p.cycleLength))
        ))
        encoder.setComputePipelineState(pipeline)
        encoder.setTexture(texture, index: 0)
        var steering=SIMD4<Float>(Float(p.headLead),Float(p.steer),Float(p.pivot),Float(p.sleepTime ?? p.time))
        encoder.setBytes(&steering,length:MemoryLayout<SIMD4<Float>>.stride,index:1)
        var motion = SIMD4<Float>(Float(p.offsetX), Float(p.offsetY), Float(p.settle), Float(p.followThrough))
        encoder.setBytes(&motion, length: MemoryLayout<SIMD4<Float>>.stride, index: 2)
        var pounce = SIMD4<Float>(Float(p.pounce), Float(p.pounceWeight), Float(p.anticipation), Float(p.gather))
        encoder.setBytes(&pounce, length: MemoryLayout<SIMD4<Float>>.stride, index: 3)
        encoder.setBytes(&uniforms, length: MemoryLayout<simd_float4x4>.stride, index: 0)
        let width = pipeline.threadExecutionWidth
        let height = max(1, min(8, pipeline.maxTotalThreadsPerThreadgroup / width))
        encoder.dispatchThreads(MTLSize(width: side, height: side, depth: 1),
                                threadsPerThreadgroup: MTLSize(width: width, height: height, depth: 1))
        encoder.endEncoding()
        return true
    }

    func image(side: Int, pose p: TigerPose, look: PartnerLook = .desktop) -> CGImage? {
        lock.lock()
        defer { lock.unlock() }
        guard let texture = target(side), let command = queue.makeCommandBuffer(),
              encode(p, into: texture, on: command, look: look) else { return nil }
        command.commit()
        command.waitUntilCompleted()
        guard command.status == .completed else { return nil }

        let row = side * 4
        let pixels = UnsafeMutableRawPointer.allocate(byteCount: row * side, alignment: 64)
        texture.getBytes(pixels, bytesPerRow: row, from: MTLRegionMake2D(0, 0, side, side), mipmapLevel: 0)
        guard let provider = CGDataProvider(dataInfo: nil, data: pixels, size: row * side, releaseData: {
            _, ptr, _ in UnsafeMutableRawPointer(mutating: ptr).deallocate()
        }) else {
            pixels.deallocate()
            return nil
        }
        let bitmap = CGBitmapInfo.byteOrder32Big.union(CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue))
        return CGImage(width: side, height: side, bitsPerComponent: 8, bitsPerPixel: 32,
                       bytesPerRow: row, space: space, bitmapInfo: bitmap, provider: provider,
                       decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }
}

/// The caller uses top-left-origin AppKit/Quartz coordinates. CGImage's draw
/// convention needs one local vertical reflection to keep Metal row zero on top.
@discardableResult
func drawPet3D(_ ctx: CGContext, in bounds: CGRect, pose p: TigerPose, look: PartnerLook = .desktop) -> Bool {
    guard !bounds.isEmpty, !bounds.isInfinite, let renderer = PetRenderer.shared else { return false }
    let transform = ctx.ctm
    let edge = max(bounds.width * hypot(transform.a, transform.b),
                   bounds.height * hypot(transform.c, transform.d))
    guard edge.isFinite, edge > 0 else { return false }
    let side = Int(min(1024, max(120, ceil(edge*2))))
    guard let image = autoreleasepool(invoking: { renderer.image(side: side, pose: p, look: look) }) else { return false }
    ctx.saveGState()
    ctx.translateBy(x: bounds.minX, y: bounds.maxY)
    ctx.scaleBy(x: 1, y: -1)
    ctx.interpolationQuality = .high
    ctx.draw(image, in: CGRect(origin: .zero, size: bounds.size))
    ctx.restoreGState()
    return true
}

/// Main-thread compositor for the transparent panel. The model already outputs
/// premultiplied, display-encoded sRGB, so the texture must not gamma-encode it
/// a second time. A 2×2 box filter resolves coverage and colour together.
final class LivePetRenderer {
    private let renderer: PetRenderer
    private let resolve: MTLComputePipelineState
    private let surface = CAMetalLayer()
    private var samples: MTLTexture?
    private var next: CAMetalDrawable?
    private var fetching = false
    private var failed = false
    private var hasFrame = false

    init?() {
        guard let renderer = PetRenderer.shared else { return nil }
        let source = """
        #include <metal_stdlib>
        using namespace metal;
        kernel void resolvePet(texture2d<float, access::sample> src [[texture(0)]],
                               texture2d<float, access::write> dst [[texture(1)]],
                               uint2 pos [[thread_position_in_grid]]) {
            if (pos.x >= dst.get_width() || pos.y >= dst.get_height()) return;
            constexpr sampler s(coord::normalized, address::clamp_to_edge, filter::linear);
            float2 uv = (float2(pos) + 0.5f) / float2(dst.get_width(), dst.get_height());
            dst.write(src.sample(s, uv), pos);
        }
        """
        guard let library = try? renderer.device.makeLibrary(source: source, options: nil),
              let fn = library.makeFunction(name: "resolvePet"),
              let pipeline = try? renderer.device.makeComputePipelineState(function: fn) else { return nil }
        self.renderer = renderer
        resolve = pipeline
        surface.device = renderer.device
        surface.pixelFormat = .bgra8Unorm
        surface.colorspace = renderer.space
        surface.framebufferOnly = false
        surface.isOpaque = false
        surface.backgroundColor = nil
        surface.presentsWithTransaction = true
    }

    // Keep exactly one drawable ready. If WindowServer has not released one
    // yet, continue presenting the last good frame without blocking AppKit.
    private func prefetch() {
        guard !fetching, next == nil, !failed else { return }
        fetching = true
        DispatchQueue.global(qos: .userInteractive).async { [weak self, surface] in
            let drawable = surface.nextDrawable()
            DispatchQueue.main.async {
                self?.fetching = false
                self?.next = drawable
                if drawable == nil { self?.failed = true }
            }
        }
    }

    private func encode(_ pose: TigerPose, to dst: MTLTexture) -> MTLCommandBuffer? {
        let side = min(1024, max(120, 2 * max(dst.width, dst.height)))
        if samples?.width != side {
            let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm,
                                                               width: side, height: side, mipmapped: false)
            desc.storageMode = .private
            desc.usage = [.shaderRead, .shaderWrite]
            samples = renderer.device.makeTexture(descriptor: desc)
        }
        guard let samples, let command = renderer.queue.makeCommandBuffer(),
              renderer.encode(pose, into: samples, on: command),
              let encoder = command.makeComputeCommandEncoder() else { return nil }
        encoder.setComputePipelineState(resolve)
        encoder.setTexture(samples, index: 0)
        encoder.setTexture(dst, index: 1)
        let width = resolve.threadExecutionWidth
        let height = min(8, resolve.maxTotalThreadsPerThreadgroup / width)
        encoder.dispatchThreads(MTLSize(width: dst.width, height: dst.height, depth: 1),
                                threadsPerThreadgroup: MTLSize(width: width, height: height, depth: 1))
        encoder.endEncoding()
        return command
    }

    @discardableResult
    func display(pose: TigerPose, in parent: CALayer, bounds: CGRect, scale: CGFloat) -> Bool {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        guard !failed, !bounds.isEmpty, !bounds.isInfinite, scale.isFinite, scale > 0 else {
            surface.removeFromSuperlayer()
            return false
        }
        if surface.superlayer !== parent { parent.addSublayer(surface) }
        if surface.frame != bounds { surface.frame = bounds }
        if surface.contentsScale != scale { surface.contentsScale = scale }
        let size = CGSize(width: ceil(bounds.width * scale), height: ceil(bounds.height * scale))
        if surface.drawableSize != size { surface.drawableSize = size }
        // The very first drawable comes from a new, unused pool. Subsequent
        // requests always run off the main thread, including during resize.
        if !hasFrame { next = surface.nextDrawable() }
        guard let drawable = next else {
            if hasFrame { prefetch(); return true }
            failed = true
            surface.removeFromSuperlayer()
            return false
        }
        next = nil
        if drawable.texture.width != Int(size.width) || drawable.texture.height != Int(size.height) {
            prefetch()
            return true
        }
        guard let command = encode(pose, to: drawable.texture) else {
            failed = true
            surface.removeFromSuperlayer()
            return false
        }
        command.addCompletedHandler { [weak self] result in
            if result.status == .error { DispatchQueue.main.async { self?.failed = true } }
        }
        command.commit()
        // Schedule presentation in the window-movement transaction. Wait for
        // submission only, not GPU completion. No CPU readback on this path.
        command.waitUntilScheduled()
        drawable.present()
        hasFrame = true
        prefetch()
        return true
    }
}
