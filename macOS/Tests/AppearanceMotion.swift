// This extension is compiled alongside the stills renderer for an optional
// matched-pose movie. No input monitor or application windows are created.
import Cocoa

extension AppearanceProof {
    static func replay(reference: Bool) {
        let w: CGFloat = 320, h: CGFloat = 480
        let c = canvas(w,h,background:paper)
        let header = reference ? "旧版  0.15.0" : "新版  0.16.0"
        label(c,header,w/2,24,size:18,weight:.semibold,color:reference ? muted : accent)
        c.setFillColor(rgb(rule))
        c.fill(CGRect(x:16,y:47,width:w-32,height:0.5))
        if reference { c.fill(CGRect(x:w-0.5,y:16,width:0.5,height:h-32)) }
        let background = c.makeImage()!
        let stream = FileHandle.standardOutput
        func ramp(_ t: CGFloat,_ a: CGFloat,_ b: CGFloat) -> CGFloat {
            let x = min(1,max(0,(t-a)/(b-a)))
            return x*x*(3-2*x)
        }
        var phase: CGFloat = 0.12
        for i in 0..<480 {
            autoreleasepool {
                let t = CGFloat(i)/60
                let travel = ramp(t,0.65,1.2)*(1-ramp(t,4.4,5.04))
                let fast = ramp(t,2.05,2.67)*(1-ramp(t,4.04,4.79))
                let speed = (0.32 + 0.67*fast)*travel
                let angle = threeQuarter + 2*CGFloat.pi*ramp(t,0.46,4.93)
                let cycle = 0.72-0.28*fast
                phase += travel/60/cycle
                let hit = min(1,max(0,(t-5.31)/0.52))
                let sleep = ramp(t,6.04,7.38)
                let pose=TigerPose(angle:atan2(sin(angle),cos(angle)),speed:speed,
                                   phase:phase.truncatingRemainder(dividingBy:1),time:0.88+t,
                                   sleep:sleep,paw:2,cycleLength:cycle,
                                   sleepTime:max(0,t-6.04),pounce:hit)
                c.saveGState()
                c.translateBy(x:0,y:h)
                c.scaleBy(x:1,y:-1)
                c.draw(background,in:CGRect(x:0,y:0,width:w,height:h))
                c.restoreGState()
                for row in 0...1 {
                    isDog = row==1
                    tigerTone = 1
                    let side: CGFloat=245
                    let ground: CGFloat = row==0 ? 228 : 426
                    let box=CGRect(x:(w-side)/2,y:ground-0.72*side,width:side,height:side)
                    precondition(drawPet3D(c,in:box,pose:pose))
                }
                c.flush()
                precondition(c.bytesPerRow == c.width*4)
                stream.write(Data(bytesNoCopy:c.data!,count:c.height*c.bytesPerRow,deallocator:.none))
            }
        }
    }
}
