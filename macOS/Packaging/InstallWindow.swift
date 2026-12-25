import AppKit

// Draw a Finder background only. The two draggable items are native Finder icons.
let width = 676, height = 424
let out = ".build/share/"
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
func picture(_ scale:Int, _ name:String, _ proof:Bool=false) throws {
    let bitmap=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:width*scale,pixelsHigh:height*scale,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
    let cg=NSGraphicsContext(bitmapImageRep:bitmap)!.cgContext
    cg.translateBy(x:0,y:CGFloat(height*scale));cg.scaleBy(x:CGFloat(scale),y:-CGFloat(scale))
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current=NSGraphicsContext(cgContext:cg,flipped:true)
    let canvas=NSRect(x:0,y:0,width:width,height:height)
    NSGradient(starting: color(0xFFF8ED),ending:color(0xFFFBF7))!.draw(in:canvas,angle:90)
    NSGradient(starting:color(0xFFD89D,0.78),ending:color(0xFFE7BA,0))!.draw(fromCenter:NSPoint(x:549,y:58),radius:1,toCenter:NSPoint(x:549,y:58),radius:235,options:[])
    capsule(0,0,676,132,0,0xFFDBA0,0.13)
    paw(53,31,0.82,orange)
    label("PawMate",72,31,20,.heavy,ink,false,true)
    capsule(175,18.5,102,25,12.5,0xFFE4CB)
    label("内测版 0.18.0",226,31,12,.semibold,copper,true)
    label("把爪印伙伴带回桌面",39,72,28,.bold,ink)
    label("将左侧的爪印伙伴拖到右侧的「应用程序」",40,108,15.5,.medium,secondary)
    sparkle(378,69,10,0xFFAA24); sparkle(394,53,5.5,0xFFC34A)
    sparkle(627,31,11.5,0xFFFFFF); sparkle(645,50,6,0xFFB23E)
    put(NSImage(contentsOfFile:petDir+"10.webp")!,509,7,124,mirrored:true)
    put(NSImage(contentsOfFile:petDir+"7-leap.webp")!,393,0,146)
    for x:CGFloat in [173,503] {
        NSGradient(starting:color(0xFFECD6),ending:color(0xFFFAF3))!.draw(in:NSBezierPath(ovalIn:NSRect(x:x-73,y:150,width:146,height:146)),angle:90)
    }
    let p=NSBezierPath()
    p.lineCapStyle = .round;p.lineJoinStyle = .round;p.lineWidth=6
    p.move(to:.init(x:304,y:220));p.line(to:.init(x:368,y:220))
    p.move(to:.init(x:351,y:203));p.line(to:.init(x:368,y:220));p.line(to:.init(x:351,y:237))
    color(orange).setStroke();p.stroke()
    capsule(281,217,11,6,3,0xFFB073);capsule(265,217,6,6,3,0xFFD3AC)
    capsule(34,332,608,1,0.5,0xF0E4D6)
    label("装好后，从「应用程序」打开，点菜单栏里的爪印选择伙伴。",338,359,14.5,.medium,ink,true)
    label("Apple 芯片  ·  macOS 14 及以上  ·  内测版尚未提交 Apple 公证",338,388,12.5,.regular,secondary,true)
    if proof {
        put(NSImage(contentsOfFile:".build/icon.png")!,117,164,112)
        put(NSWorkspace.shared.icon(forFile:"/Applications"),447,164,112)
        label("爪印伙伴",173,288,14,.medium,0x1A1A1A,true)
        label("应用程序",503,288,14,.medium,0x1A1A1A,true)
    }
    NSGraphicsContext.restoreGraphicsState()
    bitmap.size=NSSize(width:width,height:height)
    try bitmap.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:name))
}
try picture(1,out+"window.png")
try picture(2,out+"window@2x.png")
try picture(2,out+"preview.png",true)

