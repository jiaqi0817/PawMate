import Cocoa
@main struct TurnProof {
    struct Frame: Decodable {
        let scene:String
        let center, mouse:CGPoint
        let angle,speed,phase,time,tailPace,tailYaw,cycleLength:CGFloat
        let headLead,steer,pivot:CGFloat?
    }
    static func main() throws {
        func read(_ label:String) throws -> [Frame] {
            try JSONDecoder().decode([Frame].self,from:Data(contentsOf:URL(fileURLWithPath:".build/turn/"+label+".json")))
        }
        let runs = try [read("oldtrace"),read("newtrace")]
        let w=1152, h=664
        let c=CGContext(data:nil,width:w,height:h,bitsPerComponent:8,bytesPerRow:w*4,space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue)!
        c.translateBy(x:0,y:CGFloat(h));c.scaleBy(x:1,y:-1)
        func cursor(_ x:CGFloat,_ y:CGFloat) {
            c.saveGState()
            c.translateBy(x:x,y:y)
            c.scaleBy(x:1.18,y:1.18)
            c.move(to:.zero)
            for v:(Int,Int) in [(1,26),(8,20),(13,30),(18,28),(13,18),(23,17)] {c.addLine(to:CGPoint(x:v.0,y:v.1))}
            c.closePath();c.setFillColor(CGColor(gray:0.12,alpha:1));c.setStrokeColor(CGColor(gray:1,alpha:1));c.setLineWidth(2);c.drawPath(using:.fillStroke)
            c.restoreGState()
        }
        for i in 0..<720 {
            autoreleasepool {
                for j in 0...1 {
                    let f=runs[j][i]
                    let z:CGFloat=f.scene=="fast" ? 1.3:(f.scene=="corner" ? 0.97:1.88)
                    let y:CGFloat=f.scene=="corner" ? 105:190
                    let x:CGFloat=f.scene=="fast" ? 864:630
                    let bx=x+(f.center.x-960)*z, by=y+CGFloat(j)*332-(f.center.y-540)*z
                    let mx=x+(f.mouse.x-960)*z, my=y+CGFloat(j)*332-(f.mouse.y-540)*z
                    let r=52.5*z
                    c.saveGState()
                    let rect=CGRect(x:0,y:j*332,width:w,height:332)
                    c.clip(to:rect)
                    c.setFillColor(j==0 ? CGColor(srgbRed:0.943,green:0.94,blue:0.941,alpha:1) : CGColor(srgbRed:0.991,green:0.963,blue:0.918,alpha:1))
                    c.fill(rect)
                    let p=TigerPose(angle:f.angle,speed:f.speed,phase:f.phase,time:f.time,tailPace:f.tailPace,tailYaw:f.tailYaw,cycleLength:f.cycleLength,headLead:f.headLead ?? 0,steer:f.steer ?? 0,pivot:f.pivot ?? 0)
                    precondition(drawPet3D(c,in:CGRect(x:bx-r,y:by-r,width:2*r,height:2*r),pose:p))
                    cursor(mx,my)
                    c.restoreGState()
                }
                c.flush()
                FileHandle.standardOutput.write(Data(bytesNoCopy:c.data!,count:w*h*4,deallocator:.none))
            }
        }
    }
}
