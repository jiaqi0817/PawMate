import Cocoa
import ImageIO
import UniformTypeIdentifiers
func runProof(){
    let base=URL(fileURLWithPath:CommandLine.arguments.last!,isDirectory:true)
    func frame(_ w:Int,_ h:Int,_ body:(CGContext)->Void)->CGImage {
        let c=CGContext(data:nil,width:w,height:h,bitsPerComponent:8,bytesPerRow:0,space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
        c.translateBy(x:0,y:CGFloat(h)); c.scaleBy(x:1,y:-1);body(c)
        return c.makeImage()!
    }
    func png(_ name:String,_ image:CGImage){
        let d=CGImageDestinationCreateWithURL(base.appendingPathComponent(name+".png") as CFURL, UTType.png.identifier as CFString,1,nil)!
        CGImageDestinationAddImage(d,image,nil);precondition(CGImageDestinationFinalize(d))
    }
    let garden=CGColor(srgbRed:1,green:0.965,blue:0.902,alpha:1)
    png("icon",frame(1024,1024){c in
        let rect=CGRect(x:61,y:61,width:902,height:902)
        c.setFillColor(garden);c.addPath(CGPath(roundedRect:rect,cornerWidth:205,cornerHeight:205,transform:nil));c.fillPath()
        isDog=true
        drawTiger(c,in:CGRect(x:341,y:10,width:698,height:698),pose:TigerPose(angle:2.10,speed:0.27,phase:0.08,time:0.4))
        isDog=false
        drawTiger(c,in:CGRect(x:-58,y:219,width:775,height:775),pose:TigerPose(angle:2.12,speed:0.34,phase:0.09,time:0.4))
    })
    png("duo",frame(1260,528){c in
        c.setFillColor(garden);c.fill(CGRect(x:0,y:0,width:1260,height:528))
        for row in 0...1 {
            isDog = row==1
            for j in 0...4 {
                var p=TigerPose(angle:2.25,speed:0.36,phase:0.15,time:0.5)
                switch j {
                case 1:p.angle=0.17;p.speed=1;p.phase=0.945
                case 2:p.angle = .pi;p.hit=1
                case 3:p.angle = -2.22;p.speed=0.81;p.phase=0.65
                case 4:p.sleep=1
                default:break
                }
                drawTiger(c,in:CGRect(x:15+j*248,y:9+row*241,width:238,height:238),pose:p)
            }
        }
    })
    for dog in [false,true] {
    isDog=dog
    png(isDog ? "dog":"poses",frame(1200,720){c in
        c.setFillColor(garden);c.fill(CGRect(x:0,y:0,width:1200,height:720))
        for j in 0..<15 {
            var p=TigerPose(angle:CGFloat(j)*(.pi/4),speed:0.4,phase:0.09,time:0.55)
            switch j {
            case 8: p.angle=0;p.hit=1
            case 9: p.angle = .pi;p.dragging=true;p.hit=1
            case 10: p.sleep=1
            case 11: p.roll=0.34
            case 12,13,14: p.speed=1;p.phase=CGFloat(j-12)*0.3;p.angle=0
            default:break
            }
            drawTiger(c,in:CGRect(x:(j%5)*240,y:(j/5)*240,width:240,height:240),pose:p)
        }
    })
    }
}

func saveFrame(_ pose:TigerPose, point:CGPoint, cursor:CGPoint, at directory:String, index:Int, active:Bool) {
    let c=CGContext(data:nil,width:1440,height:416,bitsPerComponent:8,bytesPerRow:0,space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
    c.translateBy(x:0,y:416);c.scaleBy(x:1,y:-1)
    c.setFillColor(CGColor(srgbRed:1,green:0.969,blue:0.92,alpha:1));c.fill(CGRect(x:0,y:0,width:1440,height:416))
    let zoom:CGFloat=1.86
    let actor=CGPoint(x:720+(point.x-480)*zoom,y:212+(point.y-216)*zoom)
    let radius=58*zoom
    drawTiger(c,in:CGRect(x:actor.x-radius,y:actor.y-radius,width:2*radius,height:2*radius),pose:pose)
    c.translateBy(x:720+(cursor.x-480)*zoom,y:212+(cursor.y-216)*zoom)
    c.scaleBy(x:1.18,y:1.18)
    if active {
        c.setFillColor(CGColor(srgbRed:1,green:0.61,blue:0.14,alpha:0.3));c.fillEllipse(in:CGRect(x:-19,y:-19,width:38,height:38))
    }
    c.move(to:.zero)
    for v:(Int,Int) in [(1,26),(8,20),(13,30),(18,28),(13,18),(23,17)] {c.addLine(to:CGPoint(x:v.0,y:v.1))}
    c.closePath();c.setFillColor(CGColor(gray:0.12,alpha:1));c.setStrokeColor(CGColor(gray:1,alpha:1));c.setLineWidth(2);c.drawPath(using:.fillStroke)
    let f=URL(fileURLWithPath:directory).appendingPathComponent(String(format:"%04d.png",index))
    let dest=CGImageDestinationCreateWithURL(f as CFURL,UTType.png.identifier as CFString,1,nil)!
    CGImageDestinationAddImage(dest,c.makeImage()!,nil);precondition(CGImageDestinationFinalize(dest))
}
