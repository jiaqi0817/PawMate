// Build this file beside PawMate's actual Swift renderer. All poses are inputs
// to the original 3-D rig. No screenshot, desktop hooks, or image substitution.
import Cocoa

@main
private struct Atlas {
    static let n=160, columns=16, rows=16
    static let order=[7,0,1,2,3,4,5,6,10,8,9,11,12,13]

    static func ease(_ t:CGFloat)->CGFloat {
        let x=max(0,min(1,t))
        return x*x*(3-2*x)
    }

    static func pose(_ row:Int,_ col:Int,_ look:PartnerLook)->TigerPose {
        let u=CGFloat(col)/15  // one-shot samples include the fully recovered pose
        let f=CGFloat(col)/16  // cyclic samples have no duplicate end
        switch row {
        case 0:
            // One precise blink at the apex, no time discontinuity on looping.
            let wave=0.5-0.5*cos(2 * .pi*f)
            return TigerPose(angle:0.85,phase:0.12,time:0.20+1.33*wave)
        case 1,2:
            let sprint=row==2
            return TigerPose(angle:0,speed:sprint ? 1:0.29,phase:f,
                             time:0.38+(sprint ? 0.44:0.72)*f,
                             tailPace:sprint ? 1:0,cycleLength:0.50)
        case 3,9:
            return TigerPose(angle:0,time:.init(0.64),hit:u,paw:row==3 ? 0:1)
        case 4:
            return TigerPose(angle:0,time:0.4+u*0.52,paw:2,pounce:u)
        case 5:
            return TigerPose(angle:0,time:0.3+u*0.9,roll:u,rollOrigin:0)
        case 10:
            return TigerPose(angle:0,speed:0.31,phase:f,time:f*0.72,hit:1,dragging:true,assist:1)
        case 11,12,13,14:
            let yaw:CGFloat = row % 2 == 1 ? .pi/2 : -.pi/2
            let run=row>12
            return TigerPose(angle:yaw,speed:run ? 1:0.29,phase:f,time:0.38+(run ? 0.44:0.72)*f,tailPace:run ? 1:0)
        case 15:
            return TigerPose(angle:0,hit:1,dragging:true,assist:u)
        case 6:
            // Frames 0–11 are the 0.8 s settle. Frames 12–15 are asleep.
            let t=CGFloat(col)/11*0.8
            return TigerPose(angle:0.85,time:0.2+t,sleep:ease(CGFloat(col)/11),sleepTime:t)
        default:
            // Walk into the new heading, put all four feet down and center
            // the tail at the head-on/back views where horizontal parity flips.
            let sign:CGFloat=row==7 ? 1:-1
            let yaw=sign*(.pi/2)*u
            let end:CGFloat=1
            let t:CGFloat=28.087+0.72*u
            let lag=1.13*sin(t)+(look.dogRig ? 3.4:2.4)*sin(t*1.46)
            let balance=cos(yaw)+end*lag*sign/6
            return TigerPose(angle:yaw,speed:0.29*(1-end),phase:0.76*u,time:t,
                             tailPace:0,tailYaw:balance,rollOrigin:0,cycleLength:0.45)
        }
    }

    static func main() {
        guard let subject=Int(CommandLine.arguments[1]),order.contains(subject) else {exit(64)}
        let look=PartnerLook(subject)
        let width=n*columns, height=n*rows
        let c=CGContext(data:nil,width:width,height:height,bitsPerComponent:8,bytesPerRow:width*4,
              space:CGColorSpace(name:CGColorSpace.sRGB)!,
              bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue)!
        c.translateBy(x:0,y:CGFloat(height))
        c.scaleBy(x:1,y:-1)
        c.clear(CGRect(x:0,y:0,width:width,height:height))
        for row in 0..<rows {
            for column in 0..<columns {
                autoreleasepool {
                    let frame=CGRect(x:column*n,y:row*n,width:n,height:n)
                    c.saveGState()
                    c.clip(to:frame)
                    precondition(drawPet3D(c,in:frame,pose:pose(row,column,look),look:look))
                    c.restoreGState()
                }
            }
        }
        c.flush()
        // FFmpeg's WebP encoder takes straight RGBA, CoreGraphics holds
        // premultiplied RGBA. Preserve the semitransparent rim and shadow.
        let bytes=c.data!.assumingMemoryBound(to:UInt8.self)
        for offset in stride(from:0,to:width*height*4,by:4) {
            let alpha=Int(bytes[offset+3])
            if alpha==0 || alpha==255 {continue}
            // 65 alpha levels keep the maximum error to two 8-bit steps.
            bytes[offset+3]=UInt8(min(255,(alpha+2)/4*4))
            for channel in 0..<3 {
                bytes[offset+channel]=UInt8(min(255,(Int(bytes[offset+channel])*255+alpha/2)/alpha))
            }
        }
        FileHandle.standardOutput.write(Data(bytes:bytes,count:width*height*4))
    }
}
