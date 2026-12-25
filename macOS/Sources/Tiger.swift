import Cocoa

/// Keep the contact gesture continuous when the mouse crosses its drag threshold.
/// This envelope runs independently from the tracking spring, preserving alignment.
struct PawContact {
    private var progress: CGFloat = 0
    mutating func advance(_ dragging: Bool, dt: CGFloat) -> CGFloat {
        progress = min(1, max(0,progress + (dragging ? dt/0.083 : -dt/0.145)))
        return progress*progress*(3-2*progress)
    }
}
struct TigerPose {
    var angle: CGFloat = 2.42, speed: CGFloat = 0, phase: CGFloat = 0, time: CGFloat = 0
    var hit: CGFloat = 0, dragging = false, roll: CGFloat = 0, sleep: CGFloat = 0
    var paw: Int = 0
    var tailPace: CGFloat? = nil, tailYaw: CGFloat? = nil, tuck: CGFloat? = nil, assist: CGFloat? = nil, rollOrigin: CGFloat? = nil, cycleLength: CGFloat = 0.5
    var headLead: CGFloat = 0, steer: CGFloat = 0, pivot: CGFloat = 0
    // Rendering offsets in the model's hundred-point canvas and inertial signals.
    var offsetX: CGFloat = 0, offsetY: CGFloat = 0
    var settle: CGFloat = 0, followThrough: CGFloat = 0
    var sleepTime: CGFloat? = nil
    var pounce: CGFloat = 0
    var pounceWeight: CGFloat = 1
    var anticipation: CGFloat = 0
    var gather: CGFloat = 0
}
var isDog = false
var tigerTone=0
private typealias Pt=CGPoint
private typealias F=CGFloat
private typealias Ink=CGColor
private func color(_ n:Int, _ a:F=1)->Ink { Ink(srgbRed:F(n>>16&255)/255,green:F(n>>8&255)/255,blue:F(n&255)/255,alpha:a) }
private let cream=color(0xfff2d9), milk=color(0xfff8ec), coral=color(0xf88885)
private let brown=color(0x382326),pink=color(0xf4a09c),dark=color(0x221c2a)
private let catPalette = [[0x413f55,0x2d2a3b,0x201e2b],[0xfab455,0xe88c3d,0xb85931],
                          [0xb0bcd4,0x909cb8,0x647491],[0xddbda6,0xc09882,0xa1735d]]
private let dogPalette = [[0xf2ac56,0xd4843b,0xb35929],[0x94604a,0x6c4437,0x512f29],
                          [0x656982,0x45455b,0x2f3143],[0xeed3a5,0xdfb581,0xb57748]]
private let colorSpace=CGColorSpace(name:CGColorSpace.sRGB)!
private func sat(_ x:F)->F {max(0,min(1,x))}
private func mix(_ x:F,_ y:F,_ t:F)->F{x+(y-x)*t}
private func fade(_ a:F,_ b:F,_ x:F)->F{let t=sat((x-a)/(b-a));return t*t*(3-2*t)}
private func point(_ x:F,_ y:F)->Pt {Pt(x:x,y:y)}
private extension CGMutablePath {
    func m(_ x:F,_ y:F){move(to:point(x,y))}
    func b(_ a:F,_ b:F,_ e:F,_ f:F,_ x:F,_ y:F){addCurve(to:point(x,y),control1:point(a,b),control2:point(e,f))}
    func q(_ a:F,_ b:F,_ x:F,_ y:F){addQuadCurve(to:point(x,y),control:point(a,b))}
}
private struct TigerBrush {
    let c:CGContext
    let dog = isDog
    let coat: Ink, rim: Ink, shade: Ink
    init(c:CGContext) {
        self.c=c
        let swatch = (isDog ? dogPalette : catPalette)[tigerTone]
        coat=color(swatch[0]);rim=color(swatch[1]);shade=color(swatch[2])
    }
    func local(_ x:F,_ y:F,_ a:F=0,_ job:()->Void){
        c.saveGState();c.translateBy(x:x,y:y)
        if a != 0 {c.rotate(by:a)}
        job();c.restoreGState()
    }
    func oval(_ x:F,_ y:F,_ rx:F,_ ry:F,_ ink:Ink) {
        guard rx>0,ry>0 else{return}
        c.setFillColor(ink);c.fillEllipse(in:CGRect(x:x-rx,y:y-ry,width:2*rx,height:2*ry))
    }
    func dot(_ x:F,_ y:F,_ r:F,_ ink:Ink){oval(x,y,r,r,ink)}
    func path(_ paint:Ink,_ fn:(CGMutablePath)->Void){
        let p=CGMutablePath();fn(p);p.closeSubpath()
        c.addPath(p);c.setFillColor(paint);c.fillPath()
    }
    func stroke(_ ink:Ink,_ w:F,_ fn:(CGMutablePath)->Void){
        let p=CGMutablePath();fn(p);c.addPath(p);c.setLineWidth(w);c.setLineCap(.round);c.setLineJoin(.round);c.setStrokeColor(ink);c.strokePath()
    }
    func mask(_ p:CGPath,_ job:()->Void){c.saveGState();c.addPath(p);c.clip();job();c.restoreGState()}
    func gradient(_ top:Ink,_ bottom:Ink,_ a:F,_ b:F){
        let g=CGGradient(colorsSpace:colorSpace,colors:[top,bottom] as CFArray,locations:nil)!
        c.drawLinearGradient(g,start:point(0,a),end:point(0,b),options:[.drawsBeforeStartLocation,.drawsAfterEndLocation])
    }
    func layer(_ alpha:F,_ draw:()->Void){
        guard alpha>0.001 else {return}
        if alpha>0.999 {draw();return}
        c.saveGState();c.setAlpha(alpha);c.beginTransparencyLayer(auxiliaryInfo:nil)
        draw()
        c.endTransparencyLayer();c.restoreGState()
    }
    func ear(_ d:F,_ yaw:F,_ back:F,_ phase:F,_ pace:F,_ time:F,_ sleep:F) {
        let twitch=exp(-pow((time+0.24*d).truncatingRemainder(dividingBy:4.7)-2.3,2)*100)
        let waver=0.14*sin(phase-1.0+d*0.35)*pace
        let base=dog ? 16.0 : 16.4
        let a = d*(0.07+0.15*twitch+0.32*sleep) + waver - yaw*pace*0.21
        local(d*base-2.8*yaw,-10.3+1.45*d*yaw,a) {
            c.scaleBy(x:d*(1-0.08*d*yaw),y:1)
            if dog {
                if d>0 {c.scaleBy(x:1,y:0.61)}
                path(rim){p in
                    p.m(-8,0);p.b(-6,-10,4,-23,10,-21)
                    p.b(16,-18,14,3,6,9);p.q(0,11,-8,0)
                }
                path(color(0xffc38c)){p in
                    p.m(-4,-1);p.b(-2,-7,4,-17,8,-16)
                    p.b(10,-15,11,-4,5,4)
                }
            } else {
                path(coat){p in
                    p.m(-10,-1);p.q(-5,-11,4,-17.3)
                    p.b(8,-20,10,-17,10.4,-12);p.q(12,0,9,8)
                }
                layer(1-back) {
                    path(pink){p in
                        p.m(-4,-3);p.q(1,-11,5.7,-12.7)
                        p.q(8,-11,6.3,1.6)
                    }
                }
            }
        }
    }
    func head(_ x:F,_ y:F,_ yaw:F,_ back:F,_ tilt:F,_ shut:F,_ time:F,
              _ phase:F,_ pace:F,_ sleep:F=0) {
        local(x,y,tilt) {
            let turn=abs(yaw)
            c.scaleBy(x:1-0.075*turn,y:1-0.11*sleep)
            for d:F in [-1,1] {ear(d,yaw,back,phase,pace,time,sleep)}
            // Rounded cheeks and a slightly flattened chin keep the head readable at 36 pt.
            let face=CGMutablePath()
            face.m(0,-18.8)
            face.b(17,-18.8,24,-11.1,27.8,1.5)
            face.b(31.3,15,15.8,19.3,0,19.3)
            face.b(-15.8,19.3,-31.3,15,-27.8,1.5)
            face.b(-24,-11.1,-17,-18.8,0,-18.8)
            face.closeSubpath()
            local(0,1.3) {
                c.addPath(face);c.setFillColor(color(0x261529,0.14));c.fillPath()
            }
            mask(face) {
                gradient(coat,rim,-4,21)
                if back < 1 {
                    layer(1-back*back) {
                        let drift = yaw*(11.8+2.5*pace+back*17)
                        local(drift,0.8+sleep*1.7) {
                            c.scaleBy(x:1-0.18*turn,y:1)
                            if dog {
                                path(cream){p in
                                    p.m(-3.5,-23);p.b(-4.1,-10,-2.3,0,-9.3,3.8)
                                    p.b(-24,10,-19,21,1,21);p.b(21,21,24,10,9,4)
                                    p.b(2.4,1,4,-13,5,-22)
                                }
                            } else {
                                path(milk){p in
                                    p.m(-18,17.3);p.b(-14,7.2,-7.2,8,-4.1,3.7)
                                    p.q(0,-1,4.3,3.5);p.b(11,8.6,12,5.6,18.4,17.8)
                                    p.q(0,24,-18,17.3)
                                }
                            }
                            for d:F in [-1,1] {
                                let ex=d*(dog ? 11:11.5)
                                let ey:F = 0.75 + 0.38*d*yaw
                                let op = 1-shut
                                if dog {
                                    local(ex-d*1.2,ey-8.2,0.23*d) {oval(0,0,2.9,1.7,cream)}
                                }
                                if op>0.12 {
                                    let k:F = dog ? 5.1:5.55
                                    oval(ex,ey,k,k*op,dog ? cream:color(0xffdc8b))
                                    let cx=ex+0.98*yaw-0.66*d
                                    let r:F=dog ? 3.6:4.05
                                    oval(cx,ey+0.2*op,r,(r+0.18)*op,dog ? brown:dark)
                                    oval(cx-1.02,ey-1.4*op,1.14,1.14*op,milk)
                                } else {
                                    stroke(!dog && tigerTone==0 ? cream:brown,1.6){p in
                                        p.m(ex-3.2,ey);p.b(ex-1.9,ey+2.7,ex+2,ey+2.7,ex+3.2,ey)
                                    }
                                }
                                if !dog {
                                    oval(ex+d*4.3,ey+5.9,2.55,1.38,color(0xff9e9a,0.82))
                                }
                            }
                            local(yaw*1.5,5.4) {
                                if dog {
                                    let tongue=fade(0.18,0.78,pace)*(1-sleep)
                                    oval(0,4.35,3.45,1.4+2.4*tongue,brown)
                                    oval(0,5+2.25*tongue,2.32,3.25*tongue,coral)
                                    oval(-3.0,2.0,4.3,3.65,cream)
                                    oval(3.0,2.0,4.3,3.65,cream)
                                    path(brown){p in
                                        p.m(-3.3,-1.7);p.b(-3.4,-4.7,3.5,-4.6,3.4,-1.7)
                                        p.b(3.5,2.4,-3.4,2.3,-3.3,-1.7)
                                    }
                                } else {
                                    path(color(0xd86470)){p in
                                        p.m(-2.0,-1);p.b(-2.6,-3.0,2.8,-3.1,2,-1)
                                        p.q(0,1.7,-2,-1)
                                    }
                                }
                                stroke(brown,1.05){p in
                                    p.m(0,0);p.b(0,2.1,-1.6,3.3,-3.1,2.25)
                                    p.m(0,0);p.b(0,2.1,1.6,3.3,3.1,2.25)
                                }
                            }
                        }
                    }
                }
            }
            if dog {
                // A single soft folded ear bounces a beat after the paws land.
                local(18.4-yaw*2.6,-16.2,0.2+0.23*pace*sin(phase-0.65)-yaw*pace*0.15) {
                    func flap(_ ink:Ink) {
                        path(ink){p in
                            p.m(-6.7,-0.8);p.b(-5,-9,4,-9.7,12,-4)
                            p.b(16,-0.3,11,7.1,5,8)
                            p.b(1,9,-4.4,3,-6.7,-0.8)
                        }
                    }
                    local(0,1.35){flap(shade)};flap(rim)
                }
            } else {
                layer(1-back){
                    for d:F in [-1,1] {
                        local(d*21.1+yaw*2.6,6.1) {
                            c.scaleBy(x:d*(1-0.34*yaw*d),y:1)
                            stroke(tigerTone==0 ? color(0x756a7d):shade,1.0){p in
                                p.m(0,0);p.q(4,-0.6,9.6,-1.8);p.m(0.2,2.9);p.q(4,3,8,4.4)
                            }
                        }
                    }
                }
            }
        }
    }
    // The tail is projected along a continuous curve, even when the body turns around.
    func tail(_ root: Pt,_ yaw: F,_ z:F,_ time:F,_ phase:F,_ run:F,_ pace:F) {
        let s = -tanh(2.45*yaw-0.48)
        let bend = sin(time*2.65)*2.9+sin(phase-0.72)*pace*1.7
        let wag = sin(time*10+sin(phase)*pace)*4
        func bound(_ x:F) -> F { max(8.8,min(91.2,x)) }
        let a=root
        let b=point(bound(root.x+s*15),root.y-2)
        let tipY:F = dog ? root.y-14+wag*0.6:23+bend+z*4
        let d=point(bound(root.x+s*(dog ? 20:30)),mix(tipY-(dog ? 3:13),root.y-12+bend,run))
        let e=point(bound(root.x+s*(dog ? 16:8)+(dog ? wag:-bend)),
                    mix(tipY,root.y-9+bend,run))
        let end=point(bound(mix(e.x,root.x+s*(dog ? 22:28),run)),e.y+4*fade(0.72,1,z))
        func loc(_ t:F)->Pt {
            let u=1-t
            let v=u*u*u, w=3*t*u*u, y=3*t*t*u, q=t*t*t
            return point(v*a.x+w*b.x+y*d.x+q*end.x,v*a.y+w*b.y+y*d.y+q*end.y)
        }
        let w:F = dog ? 12.1 : 8.45
        stroke(rim,w){p in p.move(to:a);p.addCurve(to:end,control1:b,control2:d)}
        let mid=loc(dog ? 0.68 : 0.80)
        stroke(cream,w+0.04){p in
            p.move(to:mid)
            for i in 1...8 {p.addLine(to:loc(mix(dog ? 0.68:0.80,1,F(i)/8)))}
        }
    }
    func leg(_ start:Pt,_ foot:Pt,_ depth:F,_ lift:F,_ pad:F=0){
        let angle=atan2(start.x-foot.x,foot.y-start.y)
        let l=max(0.1,hypot(foot.x-start.x,foot.y-start.y))
        local(start.x,start.y,angle) {
            let outline=CGMutablePath()
            outline.m(-5.95,-2)
            outline.b(-7.6,l*0.35,-7,l+5.4,-0.3,l+5.4)
            outline.b(7.4,l+5.4,6.5,l*0.52,6.15,-1)
            outline.q(0,-8,-5.95,-2)
            mask(outline) {
                gradient(rim,coat,l*0.28,l)
                oval(0,l+2.7-1.6*lift,6.05,5.9+lift,cream)
                if pad>0.1 {
                    layer(pad) {
                        oval(0,l+1.7,2.06,1.56,pink)
                        for i:F in [-1,0,1]{dot(2.5*i,l-1.2+abs(i)*0.85,0.84,pink)}
                    }
                }
                if depth>0.01 {
                    c.setFillColor(color(0x301525,0.22*depth))
                    c.fill(CGRect(x:-9,y:-9,width:18,height:l+18))
                }
            }
        }
    }
    func torso(_ x:F,_ y:F,_ w:F,_ h:F,_ tilt:F,_ yaw:F,_ back:F) {
        local(x,y,tilt) {
            let p=CGMutablePath()
            p.m(0,-h)
            p.b(w*0.63,-h,w,-h*0.49,w,0.09*h)
            p.b(w,h*0.83,w*0.57,h,0,h)
            p.b(-w*0.66,h,-w,h*0.58,-w,0.04*h)
            p.b(-w,-0.66*h,-w*0.56,-h,0,-h)
            mask(p){
                gradient(coat,rim,-h*0.24,h*1.1)
                layer(1-back) {
                    oval(w*0.68*yaw,h*0.83,w*0.59,h*0.62,cream)
                }
                if dog {oval(-w*yaw*0.43,h+6,10,9.2,cream)}
            }
        }
    }
    func rest(_ p:TigerPose) {
        let spin=p.roll*2*F.pi
        let jump=sin(p.roll*F.pi)
        let breath=sin(2.2*p.time)
        local(50,57-10*jump,spin) {
            c.scaleBy(x:1.0-0.14*jump,y:0.92+0.11*jump+breath*0.016)
            torso(3,-0.3,33.5,24.6,-0.1,0.8,1)
            local(-11,0.2+0.5*breath,-0.24) {
                c.scaleBy(x:0.87,y:0.87)
                head(0,0,0.14,0,0,1,p.time,0,0,1)
            }
            for d:F in [-1,1]{leg(point(-9+d*6.7,13.2),point(-10+6.7*d,17.8),0,1,jump)}
            if dog {
                stroke(rim,12.3){p in p.m(26,-6);p.b(38,2,25,20,12,18)}
                stroke(cream,11.85){p in p.m(16,17.8);p.q(13,19,9.3,18.4)}
            } else {
                stroke(shade,10.5){p in p.m(29,-1);p.b(38,21,6,24,-11,21.1)}
                stroke(rim,9.4){p in p.m(29,-1);p.b(38,20,6,23,-11,20.5)}
                stroke(cream,9.25){p in p.m(-11,20.5);p.q(-8,21,-5,21.1)}
            }
        }
    }
    func alive(_ p:TigerPose) {
        let yaw=cos(p.angle),z=sin(p.angle),s=abs(yaw)
        // Keep the rear feet planted while the shoulders rise, then let the
        // wrists arrive before the head and tail settle.
        let t=p.pounce, weight=sat(p.pounceWeight)
        func pulse(_ begin:F,_ peak:F,_ hold:F,_ end:F)->F {
            weight*fade(begin,peak,t)*(1-fade(hold,end,t))
        }
        let dip=pulse(0,0.055,0.055,0.126)*(1-0.88*max(p.hit,p.anticipation,p.gather))
        let rise=pulse(0.054,0.205,0.224,0.348)
        let paws=pulse(0.066,0.21,0.51,0.94)
        let swing=fade(0.24,0.32,t)
        let liftPaws=paws*(1-swing)
        let load=pulse(0.267,0.354,0.398,0.886)
        let bounce=pulse(0.385,0.455,0.455,0.58)
        let flash=pulse(0.313,0.344,0.402,0.56)
        let pace=p.speed*(1-pulse(0,0.105,0.50,1))
        let stride=2*F.pi*p.phase
        let press=p.hit
        let b=fade(0.26,0.96,pace)
        let assist=p.assist ?? (p.dragging ? 1:0)
        let h=max(press,assist)
        let ready=(1-h)*(1-fade(0.045,0.14,t)*weight)
        let crouch=p.anticipation*ready, gather=p.gather*ready
        let sprint=b*(1-h)
        let breath=cos(2.4*p.time)
        let back=fade(-0.04,-0.73,z)
        let bob=sin(2*stride-0.3)*pace*(dog ? 1.72:1.08)
        let air=sprint*pow(0.5+0.5*cos(stride+0.22),2)*(dog ? 4.2:6.5)
        let headX=50+16.55*yaw+h*yaw*0.7+yaw*(1.6*load-12*rise-1.8*dip+2.3*crouch-2.4*gather)
        let neutralY=44.8+z*5.2+bob+breath*0.58-air+4.7*h+2.7*sprint
        let headY=neutralY-min(9,max(0,neutralY-37.5))*rise+4*dip+10.2*load-2.3*bounce+4.1*crouch-2.3*gather
        let shift=yaw*(3*load-5*rise)
        let bodyX=50-6.9*yaw+shift
        let bodyY=56.6-z*2.85+bob*0.65-air+0.37*breath-1.4*h+2.7*dip-6.6*rise+4*load+2.5*crouch-1.8*gather
        let tilt=0.08*sin(0.95+p.time*1.7)*(1-pace)+0.06*yaw+0.055*pace*sin(stride+0.45)+h*0.075*yaw+yaw*(0.15*load-0.17*rise)
        let eye=1-fade(0.016,0.093,abs((p.time+0.2).truncatingRemainder(dividingBy:3.7)-2))
        let curl=min(1,(p.tailPace ?? b)*1.12)*(1-0.55*h)
        let base=point(bodyX-17*yaw,bodyY-3.8+back*6+5.3*rise-5*load)
        func sweep() {tail(base,p.tailYaw ?? yaw,z,p.time,stride,curl,pace)}
        func face() {
            head(headX,headY,yaw*(0.86-0.24*rise),back,tilt,eye,p.time,stride,pace)
        }
        func foot(_ fore:Bool,_ d:F,_ front:F) {
            let v:F=fore ? 1:-1
            let a=stride + (fore ? 0:F.pi) + d*mix(1.57,dog ? 0.62:0.46,b)
            let lift=max(0,-sin(a))*pace
            let width:F=(6.4+(dog ? 5.7:7.7)*b)*pace
            let reach=width*cos(a)
            var startX=bodyX+12.3*yaw*v+d*10*z
            var startY=bodyY+5.9+v*z*5.2-d*yaw*3.9+v*(4*load-4.8*rise)
            var x=startX + reach*yaw + yaw*v*(2.9+b*1.65)-shift
            var y=75.2+z*v*4.6-d*yaw*3.2+z*reach*0.28
            y -= lift*(6.7+0.6*b)+air
            var pad=lift*back
            if fore {
                x+=yaw*(2.8*crouch+6.8*gather)
                y-=5.9*gather
                let choose=(p.paw==0 && d<0)||(p.paw==1 && d>0)
                let strike=choose || p.paw==2 ? h:assist
                let targetX=50+yaw*(41.25-(1-front)*3)+d*7*z
                x=mix(x,targetX,strike)
                y=mix(y,74.3-(1-front)*1.35,strike)
                pad=max(pad,sin(strike*F.pi))
                // Interpolate between two moving targets. Blending back via
                // the walking pose would briefly retract the paws mid-swing.
                let raisedX=50+yaw*(37-10*front)+d*23*z
                let reachX=50+yaw*(39-6*front)+d*8*z
                x=mix(x,mix(raisedX,reachX,swing),paws)
                y=mix(y,mix(44+11*front+0.9*z,72.6+4.7*front+4*z,swing),paws)
                // Keep the shoulders below the nose, even when facing the viewer.
                startX+=5*d*z*liftPaws
                startY+=max(0,headY+18-startY)*paws
                pad=max(pad,liftPaws)
            }
            x=min(93.35,max(6.65,x))
            y=min(86,max(43,y))
            leg(point(startX,startY),point(x,y),1-front,max(lift,h),pad)
        }
        let behind=fade(-0.14,-0.52,z)
        let tailOver=fade(-0.30,-0.83,z)
        sweep()
        if behind>0 {face()}
        func depth(_ v:F,_ d:F)->F {fade(-0.57,0.51,v*z-d*yaw)}
        for d:F in [-1,1] {
            foot(false,d,depth(-1,d))
            foot(true,d,depth(1,d))
        }
        torso(bodyX,bodyY,21.1+s*(dog ? 4.2:5.5)+sprint*cos(stride)*2,17.6+0.48*breath+2*back,
              0.045*yaw+0.055*sin(stride)*pace+yaw*(0.29*load-0.57*rise),yaw,back)
        for d:F in [-1,1] {
            let fore=depth(1,d),hind=depth(-1,d)
            layer(hind){foot(false,d,hind)}
            layer(fore){foot(true,d,fore)}
        }
        layer(tailOver){sweep()}
        layer(1-behind){face()}
        if t>0 && t<1 && weight>0 {
            for d:F in [-1,1] {
                let f=depth(1,d)
                layer(paws*f) {foot(true,d,f)}
            }
            layer(flash) {
                let spread=fade(0.313,0.56,t)
                local(50+35*yaw,75+4*z,atan2(z*0.7,yaw)) {
                    for slope:F in [-0.8,0,0.8] {
                        local(0,0,slope) {
                            let start=8.2+spread*1.6
                            for (ink,w) in [(milk,2.7),(brown,1.3)] {
                                stroke(ink,w){path in
                                    path.m(start,0);path.addLine(to:point(11.35,0))
                                }
                            }
                        }
                    }
                }
            }
        }
        // Bring the paw forward only as it passes the chin, keeping eyes unobscured.
        if h>0.05 && paws<1 {
            for d:F in [-1,1] {
                let chosen = p.paw==2 || (p.paw==0 && d<0) || (p.paw==1 && d>0)
                let extensionAmount=chosen ? h:assist
                if extensionAmount>0.001 {
                    layer(fade(0.21,0.82,extensionAmount)*(1-paws)) {
                        let front=depth(1,d)
                        let dest=point(50+yaw*(41.25-(1-front)*3)+d*7*z,74.3-(1-front)*1.35)
                        let root=point(50+yaw*18+d*8*z,72-d*yaw * 0.1)
                        let f=point(mix(root.x,dest.x,extensionAmount),mix(76,dest.y,extensionAmount))
                        leg(root,f,(1-front)*0.46,extensionAmount,sin(extensionAmount*F.pi))
                    }
                }
            }
        }
    }
    func render(_ p:TigerPose) {
        let nap=fade(0,1,p.sleep)
        let tuck=p.tuck ?? min(1,min(p.roll,1-p.roll)*8)
        let ball=max(tuck,nap)
        let stretch=abs(cos(p.angle))
        let height=(1+cos(p.phase*2*F.pi))*p.speed*0.5
        oval(50,82,23+stretch*7-3*height,3.4,color(0x452f38,0.16-0.05*height))
        if ball<0.001 {alive(p);return}
        layer(1-ball){
            local(0,15*ball){c.scaleBy(x:1,y:1-0.18*ball);alive(p)}
        }
        layer(ball){rest(p)}
    }
}
func drawTiger(_ ctx:CGContext,in bounds:CGRect,pose:TigerPose) {
    if drawPet3D(ctx,in:bounds,pose:pose) {return}
    ctx.saveGState()
    ctx.translateBy(x:bounds.minX,y:bounds.minY)
    ctx.scaleBy(x:bounds.width/100,y:bounds.height/100)
    ctx.setAllowsAntialiasing(true);ctx.setShouldAntialias(true)
    TigerBrush(c:ctx).render(pose)
    ctx.restoreGState()
}
func tigerImage(_ size: CGFloat) -> NSImage {
    let animal=isDog,tone=tigerTone
    return NSImage(size:NSSize(width:size,height:size),flipped:true) { box in
        guard let g=NSGraphicsContext.current?.cgContext else {return false}
        let a=isDog,t=tigerTone
        isDog=animal;tigerTone=tone
        drawTiger(g,in:box,pose:TigerPose(angle:2.32,speed:0.38,phase:0.13,time:0.4))
        isDog=a;tigerTone=t
        return true
    }
}
