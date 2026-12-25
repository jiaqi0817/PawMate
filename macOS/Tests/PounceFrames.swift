// Exercise the same Metal encoder as the pointer panel, without a desktop capture.
import AppKit
@main struct PounceFrames {
    static func main() {
        
        func expect(_ ok:Bool, _ msg:String) {
            if !ok { print(msg); fflush(stdout); exit(1) }
        }
        let side = 148
        let context = CGContext(data:nil,width:side,height:side,bitsPerComponent:8,bytesPerRow:side*4,
                                space:CGColorSpace(name:CGColorSpace.sRGB)!,
                                bitmapInfo:CGBitmapInfo.byteOrder32Big.rawValue|CGImageAlphaInfo.premultipliedLast.rawValue)!
        let bounds = CGRect(x:0,y:0,width:side,height:side)
        func draw(_ p:TigerPose) -> [UInt8] {
            context.clear(bounds)
            precondition(drawPet3D(context, in:bounds,pose:p))
            return Array(UnsafeBufferPointer(start:context.data!.assumingMemoryBound(to:UInt8.self),count:side*side*4))
        }
        var touched = 0, maxEdge = 0, peak = "", count = 0
        for dog in [false,true] {
            isDog = dog
            for j in 0..<16 {
                let angle = CGFloat.pi * CGFloat(j)/8
                tigerTone = j % 4
                var pose = TigerPose(angle:angle, time:0.43, paw:2)
                pose.offsetX = j.isMultiple(of:2) ? -0.36 : 0.36
                pose.offsetY = -0.36
                let idle = draw(pose)
                var lift = 0, land = 0
                for frame in 0...50 {
                    autoreleasepool {
                        pose.pounce = CGFloat(frame)/50
                        let pix = draw(pose)
                        var edge = 0
                        for k in 0..<side {
                            let corner = side*(side-1)
                            for x in [k,corner+k,k*side,k*side+side-1] { edge = max(edge,Int(pix[x*4+3])) }
                        }
                        if edge > maxEdge { maxEdge = edge; peak = "dog=\(dog) heading=\(j) frame=\(frame)" }
                        if edge>32 {
                            touched+=1
                            if ProcessInfo.processInfo.environment["SHOW_EDGES"] != nil {
                                let limits=[0,1,2,3].map { i in
                                    (0..<side).map { k in
                                        Int(pix[[k,side*(side-1)+k,k*side,k*side+side-1][i]*4+3])
                                    }.max()!
                                }
                                print(dog,j,frame,limits)
                            }
                        }
                        if frame==0 || frame==50 { expect(idle==pix,"Residual motion") }
                        if frame==10 || frame==16 {
                            var delta = 0
                            for idx in stride(from:3,to:pix.count,by:4) {
                                if (pix[idx]>120) != (idle[idx]>120) { delta+=1 }
                            }
                            if frame==10 {lift=delta} else {land=delta}
                        }
                        count += 1
                    }
                }
                // Facing directly away, the torso hides much of the lift.
                // At side views both extended hands must change the silhouette.
                let minimum = abs(cos(angle)) > 0.6 ? 1000 : 140
                expect(lift > minimum && land > 700, "Missing lift or landing at heading \(j)")
                pose.pounce=0.32; pose.pounceWeight=0
                expect(draw(pose)==idle,"Zero weight failed")
                pose.pounceWeight=1
            }
        }
        print("Metal frames",count,"edge alpha >32", touched, "maximum",maxEdge,peak)
        fflush(stdout)
        expect(touched==0, "Clipped frame")
    }
}
