import AppKit

// Companion artwork for the native Windows installer.
let width = 164, height = 314
let out = ".build/"
let petDir="../../独立站/public/assets/pets/"
let fm=FileManager.default
let ink=0x36251F, copper=0xB04816, orange=0xFC6827, secondary=0x755D4E
func color(_ x:Int, _ a:CGFloat=1) -> NSColor {
    NSColor(srgbRed: CGFloat((x>>16)&255)/255, green: CGFloat((x>>8)&255)/255, blue: CGFloat(x&255)/255, alpha:a)
}
func label(_ title:String,_ x:CGFloat,_ y:CGFloat,_ size:CGFloat,_ weight:NSFont.Weight,_ hex:Int,_ center:Bool=false,_ round:Bool=false) {
    let base=NSFont.systemFont(ofSize:size,weight:weight)
    var font=base
    if round, let fd=base.fontDescriptor.withDesign(.rounded) {font=NSFont(descriptor:fd,size:size) ?? base}
    let s=NSAttributedString(string:title,attributes:[.font:font,.foregroundColor:color(hex)])
    let d=s.size()
    s.draw(at:NSPoint(x:x-(center ? d.width/2 : 0),y:y-d.height/2))
}
func capsule(_ x:CGFloat,_ y:CGFloat,_ w:CGFloat,_ h:CGFloat,_ radius:CGFloat,_ hex:Int, _ a:CGFloat=1) {
    let path=NSBezierPath(roundedRect:NSRect(x:x,y:y,width:w,height:h),xRadius:radius,yRadius:radius)
    color(hex,a).setFill(); path.fill()
}
func put(_ img:NSImage,_ x:CGFloat,_ y:CGFloat,_ length:CGFloat,mirrored:Bool=false) {
    NSGraphicsContext.saveGraphicsState()
    let ctx=NSGraphicsContext.current!.cgContext
    if mirrored {ctx.translateBy(x:2*x+length,y:0);ctx.scaleBy(x:-1,y:1)}
    img.draw(in:NSRect(x:x,y:y,width:length,height:length), from:.zero, operation:.sourceOver, fraction:1,respectFlipped:true,hints:[.interpolation:NSImageInterpolation.high])
    NSGraphicsContext.restoreGraphicsState()
}
func sparkle(_ x:CGFloat,_ y:CGFloat,_ r:CGFloat,_ hex:Int) {
    let p=NSBezierPath()
    p.move(to:.init(x:x,y:y-r))
    p.curve(to:.init(x:x+r*0.8,y:y),controlPoint1:.init(x:x+r*0.13,y:y-r*0.36),controlPoint2:.init(x:x+r*0.17,y:y-r*0.21))
    p.curve(to:.init(x:x,y:y+r),controlPoint1:.init(x:x+r*0.17,y:y+r*0.21),controlPoint2:.init(x:x+r*0.13,y:y+r*0.36))
    p.curve(to:.init(x:x-r*0.8,y:y),controlPoint1:.init(x:x-r*0.13,y:y+r*0.36),controlPoint2:.init(x:x-r*0.17,y:y+r*0.21))
    p.curve(to:.init(x:x,y:y-r),controlPoint1:.init(x:x-r*0.17,y:y-r*0.21),controlPoint2:.init(x:x-r*0.13,y:y-r*0.36))
    color(hex).setFill();p.fill()
}
func paw(_ x:CGFloat,_ y:CGFloat,_ scale:CGFloat, _ hex:Int) {
    NSGraphicsContext.saveGraphicsState()
    let c=NSGraphicsContext.current!.cgContext
    c.translateBy(x:x,y:y);c.scaleBy(x:scale,y:scale);c.rotate(by:-0.21)
    color(hex).setFill()
    for (a,b,angle) in [(-11.0,-1.8,-0.45),(-4.1,-8.7,-0.22),(4.1,-8.7,0.22),(11.0,-1.8,0.45)] {
        c.saveGState();c.translateBy(x:a,y:b);c.rotate(by:angle)
        NSBezierPath(ovalIn:NSRect(x:-3.15,y:-4.5,width:6.3,height:9)).fill(); c.restoreGState()
    }
    let p=NSBezierPath()
    p.move(to:.init(x:0,y:-2.4))
    p.curve(to:.init(x:10,y:8),controlPoint1:.init(x:4.5,y:-2.4),controlPoint2:.init(x:10,y:5))
    p.curve(to:.init(x:0,y:11),controlPoint1:.init(x:10,y:15.4),controlPoint2:.init(x:5,y:11))
    p.curve(to:.init(x:-10,y:8),controlPoint1:.init(x:-5,y:11),controlPoint2:.init(x:-10,y:15.4))
    p.curve(to:.init(x:0,y:-2.4),controlPoint1:.init(x:-10,y:5),controlPoint2:.init(x:-4.5,y:-2.4))
    p.fill()
    NSGraphicsContext.restoreGraphicsState()
}
func make()throws{
    let bitmap=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:width*3,pixelsHigh:height*3,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
    let cg=NSGraphicsContext(bitmapImageRep:bitmap)!.cgContext
    cg.translateBy(x:0,y:CGFloat(height*3));cg.scaleBy(x:3,y:-3)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current=NSGraphicsContext(cgContext:cg,flipped:true)
    let canvas=NSRect(x:0,y:0,width:width,height:height)
    NSGradient(starting:color(0xfff9f1),ending:color(0xFFDBAF))!.draw(in:canvas,angle:90)
    paw(33,29,.init(0.82),orange)
    label("PawMate",50,29,20,.heavy,ink,false,true)
    sparkle(136,61,9,0xFFB427);sparkle(148,72,4.5,0xffcb56)
    put(NSImage(contentsOfFile:petDir+"7-leap.webp")!,8,48,140)
    sparkle(22,164,8,0xffffff);sparkle(32,175,4,0xFFBB49)
    put(NSImage(contentsOfFile:petDir+"10.webp")!,31,157,125,mirrored:true)
    sparkle(141,258,8,0xffffff)
    capsule(49,284,66,19,9.5,0xfffbf5,0.8)
    label("v0.18.0",82,293,11,.semibold,0x9c4c22,true,true)
    NSGraphicsContext.restoreGraphicsState()
    try bitmap.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:out+"art.png"))
}
try make()
