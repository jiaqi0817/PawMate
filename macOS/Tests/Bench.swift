import Cocoa
@main struct Bench {
    static func main(){
        for side in [116,210] {
            for dog in [false,true] {
                isDog=dog
                let c=CGContext(data:nil,width:side,height:side,bitsPerComponent:8,bytesPerRow:side*4,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
                let b=CGRect(x:0,y:0,width:side,height:side)
                var stats=[Double]()
                for i in -3..<180 {
                    let p=TigerPose(angle:CGFloat(i)/27,speed:1,phase:CGFloat(i%24)/24,time:CGFloat(i)/60)
                    let start=CFAbsoluteTimeGetCurrent()
                    precondition(drawPet3D(c,in:b,pose:p))
                    c.flush()
                    if i>=0 {stats.append((CFAbsoluteTimeGetCurrent()-start)*1000)}
                }
                stats.sort()
                print(dog ? "dog":"cat",side, "median",stats[90],"95%",stats[171],"worst",stats.last!)
            }
        }
    }
}
