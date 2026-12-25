import Cocoa

/// The app's sleep and wake envelopes, with only the waiting period shortened.
@main
struct SleepProof {
    static func main() {
        let width=1080, height=510
        let context=CGContext(data:nil, width:width, height:height, bitsPerComponent:8, bytesPerRow:width*4,
                              space:CGColorSpace(name:CGColorSpace.sRGB)!,
                              bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue)!
        context.translateBy(x:0,y:CGFloat(height))
        context.scaleBy(x:1,y:-1)
        let backdrop=[CGColor(srgbRed:0.94,green:0.956,blue:0.985,alpha:1),
                      CGColor(srgbRed:0.995,green:0.968,blue:0.932,alpha:1)]
        let dt=CGFloat(1)/60
        var wake=WakeMotion()
        var nap:CGFloat=0
        let start:CGFloat=0.55
        let end:CGFloat=7.05
        for frame in 0..<480 {
            autoreleasepool {
                let t=CGFloat(frame)*dt
                let f=min(1,max(0,(t-start)/0.8))
                let goal=t<end ? f*f*(3-2*f) : 0
                nap=wake.sample(now:Double(t),current:nap,goal:goal,dt:dt)
                if t>start+1 && t<end { precondition(nap==1) }
                if t>end+0.2 { precondition(nap==0) }
                for i in 0...1 {
                    let x=i*540
                    context.setFillColor(backdrop[i])
                    context.fill(CGRect(x:x,y:0,width:540,height:height))
                    isDog=i==1
                    tigerTone=isDog ? 0:1
                    let yaw:CGFloat=isDog ? 2.42:0.79
                    let pose=TigerPose(angle:yaw,time:t+0.33,sleep:nap,rollOrigin:yaw,sleepTime:max(0,t-start))
                    precondition(drawPet3D(context,in:CGRect(x:x+16,y:2,width:508,height:508),pose:pose))
                }
                context.flush()
                FileHandle.standardOutput.write(Data(bytesNoCopy:context.data!,count:width*height*4,deallocator:.none))
            }
        }
    }
}
