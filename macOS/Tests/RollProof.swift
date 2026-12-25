import Cocoa
import ImageIO
import UniformTypeIdentifiers
@main struct RollProof {
    static func main(){
        let video=CommandLine.arguments.contains("--video")
        let dogOnly=CommandLine.arguments.contains("--dog")
        let directory=URL(fileURLWithPath:".build/roll")
        let w=video ? 1152:1440,h=video ? 536:864
        let c=CGContext(data:nil,width:w,height:h,bitsPerComponent:8,bytesPerRow:w*4,space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue)!
        c.translateBy(x:0,y:CGFloat(h));c.scaleBy(x:1,y:-1)
        func ease(_ x:Double)->Double {let x=min(1,max(0,x));return x*x*(3-2*x)}
        func actor(_ r:CGFloat,at rect:CGRect,dog:Bool,time:CGFloat) {
            isDog=dog;tigerTone=dog ? 0:1
            let start:Double = CommandLine.arguments.contains("--left") ? 2.93 : (CommandLine.arguments.contains("--front") ? 1.57:0.36)
            let a=TigerPose(angle:start,time:time,roll:r,tuck:ease(min(r,1-r)/0.20))
            precondition(drawPet3D(c,in:rect,pose:a))
        }
        for f in 0..<(video ? 330:1) {
            autoreleasepool {
                c.setFillColor(CGColor(srgbRed:0.977,green:0.965,blue:0.947,alpha:1));c.fill(CGRect(x:0,y:0,width:w,height:h))
                if video {
                    let t=Double(f)/60.0, dur=0.9
                    let p=t<1.7 ? (t-0.35)/dur:(t-2)/(dur*3)
                    let r=min(1,max(0,p))
                    for j in 0..<2 {
                        actor(r,at:CGRect(x:12+572*j,y:-18,width:556,height:556),dog:j==0,time:t<1.7 ? t:2+(t-2)/3)
                    }
                    c.flush()
                    FileHandle.standardOutput.write(Data(bytesNoCopy:c.data!,count:w*h*4,deallocator:.none))
                } else {
                    for j in 0..<20 {
                        let r=Double(j)/19
                        actor(r,at:CGRect(x:(j%5)*288,y:(j/5)*212-40,width:288,height:288),dog:dogOnly,time:0.35+r*0.9)
                    }
                    let url=directory.appendingPathComponent(dogOnly ? "dog.png":"cat.png")
                    let dst=CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString,1,nil)!
                    CGImageDestinationAddImage(dst,c.makeImage()!,nil);precondition(CGImageDestinationFinalize(dst))
                }
            }
        }
    }
}
