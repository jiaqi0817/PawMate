import Cocoa

private let n = 128
private let rect = CGRect(x:0,y:0,width:n,height:n)
private let context: CGContext = {
    let c = CGContext(data:nil,width:n,height:n,bitsPerComponent:8,bytesPerRow:n*4,
                      space:CGColorSpace(name:CGColorSpace.sRGB)!,
                      bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue)!
    c.translateBy(x:0,y:CGFloat(n)); c.scaleBy(x:1,y:-1)
    return c
}()

private struct Frame {
    var x0=n, y0=n, x1 = -1, y1 = -1
    var edge = [Int](repeating:0,count:4)
    var margin:Int { min(x0,y0,n-1-x1,n-1-y1) }
    var peak:Int { edge.max()! }
    init(_ pose:TigerPose) {
        context.clear(rect)
        precondition(drawPet3D(context,in:rect,pose:pose),"Offscreen Metal renderer unavailable")
        context.flush()
        let pixels=context.data!.assumingMemoryBound(to:UInt8.self)
        for y in 0..<n {
            for x in 0..<n {
                let a=Int(pixels[4*(y*n+x)+3])
                if x==0 { edge[0]=max(edge[0],a) }
                if y==0 { edge[1]=max(edge[1],a) }
                if x==n-1 { edge[2]=max(edge[2],a) }
                if y==n-1 { edge[3]=max(edge[3],a) }
                // Ground shadow is capped at 0.43 (110/255). Count the white
                // outline and visible effects too, but not the soft floor shadow.
                if a<128 { continue }
                x0=min(x0,x); x1=max(x1,x); y0=min(y0,y); y1=max(y1,y)
            }
        }
        precondition(x1>=x0 && y1>=y0, "Empty pet frame")
    }
}

@main struct AppearanceBounds {
    static func main() throws {
        var report="pet\taction\tdegrees\tphase\tleft\ttop\tright\tbottom\talphaL\talphaT\talphaR\talphaB\toutsidePx\n"
        var failed=false
        for dog in [false,true] {
            let name=dog ? "dog":"cat"
            isDog=dog; tigerTone=0
            var frames=0, touches=0, outside=0, maxAlpha=0, tight=n, worst="", peak=""
            for degrees in stride(from:0,to:360,by:22.5) {
                let angle=CGFloat(degrees)*CGFloat.pi/180
                func test(_ action:String,_ u:CGFloat,_ pose:TigerPose) {
                    let f=Frame(pose)
                    let key="\(name)\t\(action)\t\(degrees)\t\(u)"
                    frames+=1
                    if f.margin<tight { tight=f.margin; worst=key }
                    if f.peak>maxAlpha { maxAlpha=f.peak; peak=key }
                    var overflow=0
                    if f.margin==0 {
                        touches+=1
                        // Translate inward by an exact 8 raster pixels. A clipped
                        // silhouette reappears on the other side of its old edge.
                        for side in 0..<4 where f.edge[side]>=128 {
                            var p=pose
                            let d=CGFloat(8*100)/CGFloat(n)
                            p.offsetX += [d,0,-d,0][side]
                            p.offsetY += [0,d,0,-d][side]
                            let shifted=Frame(p)
                            let inset=[shifted.x0,shifted.y0,n-1-shifted.x1,n-1-shifted.y1][side]
                            overflow=max(overflow,8-inset)
                        }
                        if overflow>0 { outside+=1 }
                        if touches<=6 { print("EDGE \(key) alphaLTRB=\(f.edge) outside=\(overflow)px") }
                    }
                    let data=[f.x0,f.y0,f.x1,f.y1]+f.edge+[overflow]
                    report+=key+"\t"+data.map(String.init).joined(separator:"\t")+"\n"
                }
                for i in 0..<12 {
                    let t=CGFloat(i)/12
                    if i%3==0 { test("idle",t,TigerPose(angle:angle,time:t*4)) }
                    test("walk",t,TigerPose(angle:angle,speed:0.28,phase:t,time:0.72*t,cycleLength:0.72))
                    test("run",t,TigerPose(angle:angle,speed:1,phase:t,time:0.44*t,cycleLength:0.44))
                    let turn=sin(2*CGFloat.pi*t)
                    test("tail-turn",t,TigerPose(angle:angle,speed:0.76,phase:t,time:0.44*t,tailPace:1,tailYaw:turn,headLead:0.35*turn,steer:turn,pivot:0.7*turn,followThrough:turn))
                    test("drag",t,TigerPose(angle:angle,speed:0.56,phase:t,time:t,hit:1,dragging:true,assist:1))
                }
                for t:CGFloat in [0.15,0.5,0.8,1] {
                    for paw in 0...1 { test("tap\(paw)",t,TigerPose(angle:angle,time:t*0.115,hit:t,paw:paw)) }
                }
                for t:CGFloat in [0.025,0.055,0.12,0.16,0.205,0.224,0.27,0.31,0.32,0.35,0.4,0.46,0.5,0.56,0.65,0.8,0.94] {
                    test("pounce",t,TigerPose(angle:angle,time:t*0.52,paw:2,pounce:t))
                }
                for i in 1..<24 {
                    let t=CGFloat(i)/24
                    test("roll",t,TigerPose(angle:angle,time:t*0.9,roll:t,rollOrigin:angle))
                }
                for t:CGFloat in [0.1,0.3,0.5,0.7,0.9,1,1.6,2.5,3.1,4.8] {
                    test("sleep",t,TigerPose(angle:angle,time:t,sleep:min(t,1),sleepTime:t))
                }
            }
            print("\(name) frames=\(frames) minInset=\(tight)px [\(worst)] peakAlpha=\(maxAlpha)/255 [\(peak)] touches=\(touches) outside=\(outside)")
            if touches>0 { failed=true }
        }
        try report.write(toFile:"bounds.tsv",atomically:true,encoding:.utf8)
        if failed { exit(1) }
    }
}
