import Cocoa
@main struct PaceProof {
    static func main() {
        let width=1280,height=544
        let c=CGContext(data:nil,width:width,height:height,bitsPerComponent:8,bytesPerRow:width*4,space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue)!
        c.translateBy(x:0,y:CGFloat(height));c.scaleBy(x:1,y:-1)
        var stride=StrideClock()
        let dt=CGFloat(1)/60
        let warm=CGColor(srgbRed:0.995,green:0.972,blue:0.945,alpha:1)
        for f in 0..<480 {
            autoreleasepool {
                let t=CGFloat(f)*dt
                func ramp(_ t0:CGFloat,_ t1:CGFloat)->CGFloat {
                    let k=min(1,max(0,(t-t0)/(t1-t0)))
                    return k*k*(3-2*k)
                }
                let rate=0.27*ramp(0.16,0.56)+0.43*ramp(1.24,1.94)+2.35*ramp(2.76,3.31)-2.49*ramp(4.97,5.63)-0.56*ramp(6.91,7.46)
                stride.advance(dx:105*dt*rate,dy:0,size:105,dt:dt)
                let yaw:CGFloat=0.20+0.29*ramp(5.62,6.8)
                let p=TigerPose(angle:yaw,speed:stride.intensity,phase:stride.phase,time:t,tailPace:stride.tail,cycleLength:stride.cycleLength)
                c.setFillColor(warm);c.fill(CGRect(x:0,y:0,width:width,height:height))
                for i in 0..<2 {
                    isDog=i==1
                    tigerTone=0
                    precondition(drawPet3D(c,in:CGRect(x:i*640+12,y:-13,width:616,height:616),pose:p))
                }
                c.flush()
                FileHandle.standardOutput.write(Data(bytesNoCopy:c.data!,count:width*height*4,deallocator:.none))
            }
        }
    }
}
