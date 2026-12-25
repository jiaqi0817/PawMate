// Offscreen RGBA comparisons. The two reference programs use the original
// Swift source, Metal, and index conventions, isolated from the new renderer.
import Cocoa

private struct Sample {
    let name: String
    let side: Int
    let pose: TigerPose
    init(_ name: String, _ side: Int, _ pose: TigerPose) {
        self.name=name; self.side=side; self.pose=pose
    }
}

private let samples = [
    Sample("desktop",105,TigerPose(angle:0.91,phase:0.12,time:0.88)),
    Sample("retina",210,TigerPose(angle:0.91,phase:0.12,time:0.88)),
    Sample("front",210,TigerPose(angle:.pi/2,phase:0.12,time:0.88)),
    Sample("gallery",356,TigerPose(angle:0.91,phase:0.12,time:0.88)),
    Sample("walk",128,TigerPose(angle:2.2,speed:0.28,phase:0.25,time:0.18,cycleLength:0.72)),
    Sample("run",210,TigerPose(angle:0.17,speed:1,phase:0.945,time:0.5,cycleLength:0.44)),
    Sample("turn",144,TigerPose(angle:4.8,speed:0.76,phase:0.43,time:1.18,tailPace:1,tailYaw:0.8,headLead:0.32,steer:0.9,pivot:0.52,followThrough:0.8)),
    Sample("tap",105,TigerPose(angle:2.47,time:0.115,hit:1,paw:0)),
    Sample("drag",210,TigerPose(angle:0.12,speed:0.56,phase:0.5,time:0.5,hit:1,dragging:true,paw:1,assist:1)),
    Sample("pounce_lift",210,TigerPose(angle:2.84,time:0.104,paw:2,pounce:0.20)),
    Sample("pounce_land",210,TigerPose(angle:0.3,time:0.1664,paw:2,pounce:0.32)),
    Sample("roll",128,TigerPose(angle:2.84,time:0.45,roll:0.5,rollOrigin:2.84)),
    Sample("sleep_entry",128,TigerPose(angle:0.9,time:0.6,sleep:0.6,sleepTime:0.6)),
    Sample("sleep",210,TigerPose(angle:0.9,time:1.2,sleep:1,sleepTime:1.2))
]

private func render(_ sample: Sample, explicit id: Int? = nil) -> Data {
    let n=sample.side
    let box=CGRect(x:0,y:0,width:n,height:n)
    let c=CGContext(data:nil,width:n,height:n,bitsPerComponent:8,bytesPerRow:n*4,
                    space:CGColorSpace(name:CGColorSpace.sRGB)!,
                    bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue)!
    c.translateBy(x:0,y:CGFloat(n)); c.scaleBy(x:1,y:-1)
    c.clear(box)
    let ok: Bool
    #if REFERENCE
    ok=drawPet3D(c,in:box,pose:sample.pose)
    #else
    if let id=id {
        ok=drawPet3D(c,in:box,pose:sample.pose,look:PartnerLook(id))
    } else {
        ok=drawPet3D(c,in:box,pose:sample.pose)
    }
    #endif
    guard ok else { fatalError("drawPet3D failed for \(sample.name)") }
    c.flush()
    let data=Data(bytes:c.data!,count:n*n*4)
    guard stride(from:3,to:data.count,by:4).contains(where:{ data[$0] == 255 }), data[3]==0
          else { fatalError("Empty image or no transparent background") }
    return data
}

@main private enum PartnerRender {
    static func main() throws {
        let folder=URL(fileURLWithPath:CommandLine.arguments[1],isDirectory:true)
        func location(_ id:Int, _ sample:Sample) -> URL {
            folder.appendingPathComponent("\(id)-\(sample.name).rgba")
        }
        #if REFERENCE
        let research=CommandLine.arguments[2]=="research"
        let ids=research ? 0..<6 : 6..<14
        for id in ids {
            isDog=research ? id==1 : id>=10
            tigerTone=research ? id : (id-6)%4
            for sample in samples {
                try render(sample).write(to:location(id,sample),options:.atomic)
            }
        }
        print("Reference \(CommandLine.arguments[2]) · \(ids.count*samples.count) frames")
        #else
        let first=PartnerLook.desktop
        defer { PartnerLook.desktop=first }
        let ids=0..<14
        var failures=0
        var report="desktop\tpreview\tpose\tpath\tdifferentBytes\tmaxError\n"
        func check(_ image:Data, _ expected:Data, _ id:Int, _ preview:Int,
                   _ sample:Sample, _ path:String) {
            guard image.count==expected.count else { fatalError("Unexpected reference size") }
            var bytes=0, worst=0
            if image != expected {
                for i in image.indices where image[i] != expected[i] {
                    bytes+=1
                    worst=max(worst,abs(Int(image[i])-Int(expected[i])))
                }
                print("Mismatch \(id) / \(preview) \(sample.name) \(path): \(bytes) channels, max error \(worst)")
                failures+=1
            }
            report+="\(id)\t\(preview)\t\(sample.name)\t\(path)\t\(bytes)\t\(worst)\n"
            if PartnerLook.desktop != PartnerLook(id) {
                print("Desktop \(id) changed while previewing \(preview) in \(path)")
                failures+=1
                PartnerLook.desktop=PartnerLook(id)
            }
        }
        let icons=try ids.map { try Data(contentsOf:location($0,samples[0])) }
        guard Set(icons).count==ids.count else { fatalError("Reference icons must be distinct") }
        for id in ids {
            let before=failures
            let look=PartnerLook(id)
            precondition(look.id==id)
            PartnerLook.desktop=look
            for sample in samples {
                let expected=try Data(contentsOf:location(id,sample))
                let desktop=render(sample)
                let preview=render(sample,explicit:id)
                check(desktop,expected,id,id,sample,"desktop:source")
                check(preview,expected,id,id,sample,"explicit:source")
                check(desktop,preview,id,id,sample,"desktop:explicit")
            }
            // A complete 14x14 cross-product, alternating classic and new models.
            // Repaint the desktop after every tile to catch cached shader leakage.
            for other in [0,13,1,12,2,11,3,10,4,9,5,8,6,7] {
                check(render(samples[0],explicit:other),icons[other],id,other,samples[0],"preview:source")
                check(render(samples[0]),icons[id],id,other,samples[0],"restored:source")
            }
            print("\(id) \(look.name) · \(samples.count) poses · \(ids.count) switches · errors \(failures-before)")
        }
        try report.write(toFile:"comparisons.tsv",atomically:true,encoding:.utf8)
        if failures != 0 { print("\(failures) mismatches"); exit(1) }
        print("PASS · \(ids.count*samples.count) distinct pose references · \(ids.count*ids.count) preview switches with immediate desktop redraw · zero channel differences")
        #endif
    }
}
