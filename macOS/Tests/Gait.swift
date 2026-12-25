import Cocoa

/// Orthographic close-up. Pose clock runs at 1/4 speed and follows the
/// subjects so ankle flexion and paw contact stay in frame.
@main struct Gait {
    static func main() {
        let w=1248,h=552
        let c=CGContext(data:nil,width:w,height:h,bitsPerComponent:8,bytesPerRow:w*4,space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue)!
        c.translateBy(x:0,y:CGFloat(h));c.scaleBy(x:1,y:-1)
        let bg=CGColor(srgbRed:0.991,green:0.966,blue:0.926,alpha:1)
        for i in 0..<288 {
            autoreleasepool {
                let f=Double(i)/288
                let time=f*1.2
                let phase=(time*2.5).truncatingRemainder(dividingBy:1)
                let yaw=0.29+0.23*cos(2*Double.pi*f)
                c.setFillColor(bg);c.fill(CGRect(x:0,y:0,width:w,height:h))
                for j in 0...1 {
                    isDog = j==1
                    let p=TigerPose(angle:yaw,speed:1,phase:phase,time:time)
                    precondition(drawPet3D(c,in:CGRect(x:16+624*j,y:-28,width:592,height:592),pose:p))
                }
                c.flush()
                FileHandle.standardOutput.write(Data(bytesNoCopy:c.data!,count:w*h*4,deallocator:.none))
            }
        }
    }
}
